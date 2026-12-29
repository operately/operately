defmodule OperatelyWeb.ApiSocket do
  use Phoenix.Socket

  @token_name "api-socket-token"
  def gen_token(conn) do
    if conn.assigns[:current_account] do
      account = conn.assigns.current_account
      Phoenix.Token.sign(OperatelyWeb.Endpoint, @token_name, {account.id, account.credential_version})
    else
      ""
    end
  end

  # A Socket handler
  #
  # It's possible to control the websocket connection and
  # assign values that can be accessed by your channel topics.

  ## Channels

  channel "api:*", __MODULE__.Channel

  # Socket params are passed from the client and can
  # be used to verify and authenticate a user. After
  # verification, you can put default assigns into
  # the socket that will be set for all channels, ie
  #
  #     {:ok, assign(socket, :user_id, verified_user_id)}
  #
  # To deny connection, return `:error` or `{:error, term}`. To control the
  # response the client receives in that case, [define an error handler in the
  # websocket
  # configuration](https://hexdocs.pm/phoenix/Phoenix.Endpoint.html#socket/3-websocket-configuration).
  #
  # See `Phoenix.Token` documentation for examples in
  # performing token verification on connect.
  @impl true
  def connect(params, socket, _connect_info) do
    with(
      {:ok, socket} <- authenticate(params, socket),
      {:ok, socket} <- set_support_session_token(params, socket)
    ) do
      {:ok, socket}
    else
      e -> e
    end
  end

  # Socket IDs are topics that allow you to identify all sockets for a given user:
  #
  #     def id(socket), do: "user_socket:#{socket.assigns.user_id}"
  #
  # Would allow you to broadcast a "disconnect" event and terminate
  # all active sockets and channels for a given user:
  #
  #     Elixir.OperatelyWeb.Endpoint.broadcast("user_socket:#{user.id}", "disconnect", %{})
  #
  # Returning `nil` makes this socket anonymous.
  @impl true
  def id(socket), do: topic(socket.assigns.account)

  def disconnect(account), do: OperatelyWeb.Endpoint.broadcast(topic(account), "disconnect", %{})
  defp topic(account), do: "api_socket:#{account.id}"

  defp authenticate(%{"token" => token}, socket) when is_binary(token) do
    case Phoenix.Token.verify(OperatelyWeb.Endpoint, @token_name, token) do
      {:ok, {id, version}} -> assign_current_account(id, version, socket)
      {:ok, id} when is_binary(id) -> assign_current_account(id, nil, socket)
      {:error, _} -> {:error, :unauthorized}
    end
  end

  defp authenticate(_params, _socket) do
    {:error, :unauthorized}
  end

  defp assign_current_account(account_id, version, socket) do
    with %{credential_version: ^version} = account <- Operately.Repo.get(Operately.People.Account, account_id),
         :ok <- Operately.AccountRestrictions.check_access(account) do
      {:ok, assign(socket, :account, account)}
    else
      _ -> {:error, :unauthorized}
    end
  end

  defp set_support_session_token(params, socket) do
    token = Map.get(params, "support_session_token")

    if token do
      socket = assign(socket, :support_session_token, token)
      {:ok, socket}
    else
      {:ok, socket}
    end
  end

  defmodule Channel do
    use OperatelyWeb, :channel

    @impl true
    def join("api:" <> topic, payload, socket) do
      subscriptions = OperatelyWeb.Api.Internal.__subscriptions__()

      case Map.get(subscriptions, topic) do
        nil ->
          {:error, :unauthorized}

        sub ->
          with {:ok, socket} <- assign_company_and_person(socket, payload),
               {:ok, socket, topics} <- apply(sub.handler, :join, [topic, payload, socket]) do
            topics = Enum.map(topics, fn t -> "api:#{topic}:#{t}" end)
            {:ok, put_new_topics(socket, topics)}
          else
            _ -> {:error, %{reason: "unauthorized"}}
          end
      end
    end

    @impl true
    def handle_in(_, _payload, socket) do
      # don't allow incoming messages
      {:noreply, socket}
    end

    defp put_new_topics(socket, topics) do
      socket = assign(socket, :topics, [])

      Enum.reduce(topics, socket, fn topic, acc ->
        topics = acc.assigns.topics

        if topic in topics do
          acc
        else
          :ok = OperatelyWeb.Endpoint.subscribe(topic)
          assign(acc, :topics, [topic | topics])
        end
      end)
    end

    alias Phoenix.Socket.Broadcast

    @impl true
    def handle_info(%Broadcast{topic: _, event: event, payload: payload}, socket) do
      push(socket, event, payload)
      {:noreply, socket}
    end

    defp assign_company_and_person(socket, payload) do
      with id when is_binary(id) <- payload["x-company-id"],
           {:ok, short_id} <- OperatelyWeb.Api.Types.CompanyId.decode(id),
           company when not is_nil(company) <- Operately.Repo.get_by(Operately.Companies.Company, short_id: short_id),
           account when not is_nil(account) <- socket.assigns[:account],
           person when not is_nil(person) <- get_person(socket, company) do
        {:ok, socket |> assign(:company, company) |> assign(:person, person)}
      else
        _ -> {:error, :unauthorized}
      end
    end

    defp get_person(socket, company) do
      if socket.assigns[:support_session_token] do
        case OperatelyEE.SupportSession.get_as_person(socket.assigns[:support_session_token], socket.assigns.account, company) do
          {:ok, person} -> person
          {:error, _} -> nil
        end
      else
        Operately.People.get_person(socket.assigns.account, company)
      end
    end
  end

  def broadcast!(topic) do
    if Operately.Repo.in_transaction?() do
      Operately.PubSub.PostgresPubSub.broadcast_on_commit(topic, "event", %{})
    else
      OperatelyWeb.Endpoint.broadcast!(topic, "event", %{})
    end
  end
end
