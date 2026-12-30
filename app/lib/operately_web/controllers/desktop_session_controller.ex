defmodule OperatelyWeb.DesktopSessionController do
  use OperatelyWeb, :controller

  alias Operately.People.{DesktopSessions, DesktopSignIn}
  alias OperatelyWeb.{AccountAuth, DesktopLinks}

  plug :private_response

  def start(conn, _) do
    conn = clear_destination(conn)

    if conn.assigns.current_account, do: redirect(conn, to: "/"), else: render_launcher(conn, :start)
  end

  def open_link(conn, params) do
    case DesktopLinks.resolve(params["destination"], params["recipient"]) do
      {:ok, link} ->
        conn
        |> put_session(:desktop_destination, link)
        |> open_destination(link)

      :error ->
        conn |> put_status(:bad_request) |> render(:session, step: :error, retry_path: "/desktop")
    end
  end

  def switch_for_link(conn, _) do
    case get_session(conn, :desktop_destination) do
      %{recipient_id: id, path: path} when is_binary(id) ->
        case DesktopSessions.lookup(AccountAuth.desktop_device_hash(conn), id) do
          {account, token} -> AccountAuth.switch_desktop_account(conn, account, token, path)
          nil -> render_launcher(conn, :add)
        end

      _ ->
        redirect(conn, to: "/desktop")
    end
  end

  defp open_destination(conn, %{recipient_id: nil, path: path}) do
    if conn.assigns.current_account || public_document?(path) do
      conn |> clear_destination() |> redirect(to: path)
    else
      render_launcher(conn, :start)
    end
  end

  defp open_destination(conn, %{recipient_id: id, path: path}) do
    cond do
      match?(%{id: ^id}, conn.assigns.current_account) ->
        conn |> clear_destination() |> redirect(to: path)

      DesktopSessions.lookup(AccountAuth.desktop_device_hash(conn), id) ->
        render(conn, :session, step: :open_link)

      true ->
        render_launcher(conn, :add)
    end
  end

  defp public_document?(path) do
    match?(["public", "documents", _token], String.split(URI.parse(path).path, "/", trim: true))
  end

  def avatar(conn, %{"id" => id}) do
    case DesktopSessions.avatar_blob(AccountAuth.desktop_device_hash(conn), id) do
      nil -> send_resp(conn, 404, "")
      blob ->
        {:ok, url} = Operately.Blobs.get_signed_get_url(blob, "inline")
        redirect(conn, external: url)
    end
  end

  def accounts(conn, params) do
    conn =
      case DesktopLinks.resolve(params["destination"], nil) do
        {:ok, link} -> put_session(conn, :desktop_destination, link)
        :error -> clear_destination(conn)
      end

    render_launcher(conn, :accounts)
  end

  def add(%{cookies: %{"_operately_desktop" => "1"}, assigns: %{current_account: account}} = conn, _) when not is_nil(account),
    do: conn |> clear_destination() |> render_launcher(:add)

  def add(conn, _), do: redirect(conn, to: "/desktop")

  def switch(conn, params) do
    link = get_session(conn, :desktop_destination)
    account_id = params["account_id"]

    with true <- is_nil(link) || is_nil(link.recipient_id) || link.recipient_id == account_id,
         {account, token} <- DesktopSessions.lookup(AccountAuth.desktop_device_hash(conn), account_id) do
      AccountAuth.switch_desktop_account(conn, account, token, link && link.path)
    else
      _ -> conn |> put_status(:forbidden) |> render_launcher(:unavailable)
    end
  end

  defp render_launcher(conn, step) do
    verifier = DesktopSignIn.new_verifier()
    accounts = DesktopSessions.accounts(AccountAuth.desktop_device_hash(conn))

    link = get_session(conn, :desktop_destination)
    challenge = DesktopSignIn.challenge(verifier)

    params =
      if link && link.recipient_id do
        %{"challenge" => challenge, "recipient" => DesktopLinks.sign_in_token(link.recipient_id, challenge)}
      else
        %{"challenge" => challenge}
      end

    conn
    |> put_session(:desktop_verifier, verifier)
    |> render(:session,
      step: step,
      login_path: "/desktop/browser?" <> URI.encode_query(params),
      login_retry_path: if(link && link.recipient_id, do: link_retry_path(link)),
      accounts: accounts,
      signup?: signup_enabled?() && !(link && link.recipient)
    )
  end

  defp signup_enabled?, do: Application.get_env(:operately, :allow_signup_with_email) || Application.get_env(:operately, :allow_signup_with_google)

  def authorize(conn, params) do
    with {:ok, port, challenge} <- callback_params(params),
         {:ok, expected_id} <- DesktopLinks.sign_in_recipient(params["recipient"], challenge) do
      account = conn.assigns.current_account

      cond do
        is_nil(account) ->
          auth_redirect(conn, params, port, challenge)

        conn.method == "GET" ->
          can_approve = is_nil(expected_id) || account.id == expected_id

          render(conn, :session,
            step: :approve,
            port: port,
            challenge: challenge,
            intent: params["intent"],
            recipient: params["recipient"],
            can_approve: can_approve,
            desktop_links_enabled: can_approve && DesktopLinks.enabled_for?(account)
          )

        is_nil(expected_id) || account.id == expected_id ->
          case DesktopSignIn.issue(account, challenge) do
            {:ok, code} -> redirect(conn, external: "http://127.0.0.1:#{port}/operately/#{challenge}?code=#{code}")
            {:error, reason} -> OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)
          end

        true ->
          conn |> put_status(:forbidden) |> render(:session, step: :error, retry_path: authorize_path(params, port, challenge))
      end
    else
      :error -> conn |> put_status(400) |> render(:session, step: :error, retry_path: "/desktop")
    end
  end

  def change_browser_account(conn, params) do
    case callback_params(params) do
      {:ok, port, challenge} -> conn |> AccountAuth.end_account_session() |> auth_redirect(params, port, challenge)
      :error -> conn |> put_status(400) |> render(:session, step: :error, retry_path: "/desktop")
    end
  end

  defp auth_redirect(conn, params, port, challenge) do
    return_to = authorize_path(params, port, challenge)
    path = if params["intent"] == "signup" && signup_enabled?(), do: "/sign_up", else: "/log_in"
    redirect(conn, to: path <> "?" <> URI.encode_query(%{redirect_to: return_to}))
  end

  defp authorize_path(params, port, challenge) do
    query = params |> Map.take(["recipient"]) |> Map.merge(%{"port" => port, "challenge" => challenge})
    "/desktop/authorize?" <> URI.encode_query(query)
  end

  def finish(conn, params) do
    link = get_session(conn, :desktop_destination)

    with %{} = account <- DesktopSignIn.redeem(get_session(conn, :desktop_verifier), params["code"]),
         true <- is_nil(link) || is_nil(link.recipient_id) || link.recipient_id == account.id do
      AccountAuth.log_in_desktop_account(conn, account, link && link.path)
    else
      {:error, {:rate_limited, _} = reason} ->
        OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)

      _ ->
        retry_path = if link, do: link_retry_path(link), else: default_retry_path(conn)
        conn |> put_status(:forbidden) |> render(:session, step: :error, retry_path: retry_path)
    end
  end

  defp link_retry_path(link) do
    query = %{"destination" => link.path}
    query = if link.recipient, do: Map.put(query, "recipient", link.recipient), else: query
    "/desktop/open?" <> URI.encode_query(query)
  end

  defp default_retry_path(conn), do: if(conn.assigns.current_account, do: "/desktop/add", else: "/desktop")
  defp clear_destination(conn), do: delete_session(conn, :desktop_destination)

  def done(conn, _), do: render(conn, :session, step: :done)

  defp callback_params(%{"port" => port, "challenge" => challenge}) when is_binary(port) and is_binary(challenge) do
    with {number, ""} when number in 1024..65535 <- Integer.parse(port),
         true <- Regex.match?(~r/\A[A-Za-z0-9_-]{43}\z/, challenge) do
      {:ok, number, challenge}
    else
      _ -> :error
    end
  end

  defp callback_params(_), do: :error

  defp private_response(conn, _opts) do
    conn |> put_resp_header("cache-control", "no-store") |> put_resp_header("referrer-policy", "no-referrer")
  end
end
