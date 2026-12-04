defmodule OperatelyWeb.DesktopSessionController do
  use OperatelyWeb, :controller

  alias Operately.People.{DesktopSessions, DesktopSignIn}
  alias OperatelyWeb.AccountAuth

  plug :private_response

  def start(%{assigns: %{current_account: account}} = conn, _) when not is_nil(account), do: redirect(conn, to: "/")

  def start(conn, _), do: render_launcher(conn, :start)

  def accounts(conn, _), do: render_launcher(conn, :accounts)

  def add(%{cookies: %{"_operately_desktop" => "1"}, assigns: %{current_account: account}} = conn, _) when not is_nil(account),
    do: render_launcher(conn, :add)

  def add(conn, _), do: redirect(conn, to: "/desktop")

  def switch(conn, params) do
    case DesktopSessions.lookup(AccountAuth.desktop_device_hash(conn), params["account_id"]) do
      {account, token} -> AccountAuth.switch_desktop_account(conn, account, token)
      nil -> conn |> put_status(:forbidden) |> render_launcher(:unavailable)
    end
  end

  defp render_launcher(conn, step) do
    verifier = DesktopSignIn.new_verifier()
    accounts = DesktopSessions.accounts(AccountAuth.desktop_device_hash(conn))

    conn
    |> put_session(:desktop_verifier, verifier)
    |> render(:session, step: step, challenge: DesktopSignIn.challenge(verifier), accounts: accounts)
  end

  def authorize(conn, params) do
    with {:ok, port, challenge} <- callback_params(params) do
      cond do
        is_nil(conn.assigns.current_account) ->
          auth_redirect(conn, port, challenge)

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

  def change_browser_account(conn, params) do
    case callback_params(params) do
      {:ok, port, challenge} -> conn |> AccountAuth.end_account_session() |> auth_redirect(port, challenge)
      :error -> conn |> put_status(400) |> render(:session, step: :error)
    end
  end

  defp auth_redirect(conn, port, challenge) do
    return_to = "/desktop/authorize?" <> URI.encode_query(%{port: port, challenge: challenge})
    redirect(conn, to: "/log_in?" <> URI.encode_query(%{redirect_to: return_to}))
  end

  def finish(conn, params) do
    case DesktopSignIn.redeem(get_session(conn, :desktop_verifier), params["code"]) do
      nil -> conn |> put_status(403) |> render(:session, step: :error)
      account -> AccountAuth.log_in_desktop_account(conn, account)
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
