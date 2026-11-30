defmodule OperatelyWeb.DesktopSessionController do
  use OperatelyWeb, :controller

  alias Operately.People.DesktopSignIn
  alias OperatelyWeb.AccountAuth

  plug :private_response

  def start(%{assigns: %{current_account: account}} = conn, _) when not is_nil(account), do: redirect(conn, to: "/")

  def start(conn, _) do
    verifier = DesktopSignIn.new_verifier()

    conn
    |> put_session(:desktop_verifier, verifier)
    |> render(:session, step: :start, challenge: DesktopSignIn.challenge(verifier))
  end

  def authorize(conn, params) do
    with {:ok, port, challenge} <- callback_params(params) do
      cond do
        is_nil(conn.assigns.current_account) ->
          path = "/desktop/authorize?" <> URI.encode_query(%{port: port, challenge: challenge})
          redirect(conn, to: "/log_in?" <> URI.encode_query(%{redirect_to: path}))

        conn.method == "GET" ->
          render(conn, :session, step: :approve, port: port, challenge: challenge)

        true ->
          {:ok, code} = DesktopSignIn.issue(conn.assigns.current_account, challenge)
          redirect(conn, external: "http://127.0.0.1:#{port}/operately/#{challenge}?code=#{code}")
      end
    else
      :error -> conn |> put_status(400) |> render(:session, step: :error)
    end
  end

  def finish(conn, params) do
    case DesktopSignIn.redeem(get_session(conn, :desktop_verifier), params["code"]) do
      nil -> conn |> put_status(403) |> render(:session, step: :error)
      account ->
        conn
        |> put_resp_cookie("_operately_desktop", "1", same_site: "Lax")
        |> AccountAuth.log_in_account(account, %{"remember_me" => "true"})
    end
  end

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
