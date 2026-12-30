defmodule OperatelyWeb.AccountAuth.PersonalInvitation do
  import Plug.Conn
  import Phoenix.Controller, only: [redirect: 2]

  alias OperatelyWeb.Paths

  @proof_ttl_seconds 10 * 60

  def remember_google(conn, link, proof, context) do
    conn
    |> put_session(:invitation_analytics, context)
    |> put_session(:invitation_google, {link.token, proof, System.system_time(:second) + @proof_ttl_seconds})
    |> redirect(to: Paths.join_path(link.token))
  end

  def proof(conn, link) do
    case {conn.assigns[:current_account], get_session(conn, :invitation_google)} do
      {%Operately.People.Account{} = account, _} ->
        {:signed_in, account}

      {nil, {token, proof, expires}} when token == link.token ->
        if expires > System.system_time(:second), do: proof

      _ ->
        nil
    end
  end

  def clear(conn) do
    conn
    |> delete_session(:invitation_google)
    |> delete_session(:invitation_analytics)
  end

  def retry(conn, token) do
    conn
    |> clear()
    |> redirect(to: Paths.join_path(URI.encode_www_form(token)) <> "&retry=1")
  end

  def analytics_context(conn) do
    current = OperatelyWeb.Analytics.context(conn)
    saved = get_session(conn, :invitation_analytics) || current
    if current.preference == "denied", do: Map.put(saved, :preference, "denied"), else: saved
  end
end
