defmodule OperatelyWeb.PersonalInvitationController do
  use OperatelyWeb, :controller
  alias Operately.{InviteLinks, Repo}
  alias Operately.Operations.AcceptPersonalInvitation
  alias OperatelyWeb.{AccountAuth, Paths}

  def remember_google(conn, link, proof, context) do
    conn
    |> put_session(:invitation_analytics, context)
    |> put_session(:invitation_google, {link.token, proof, System.system_time(:second) + 600})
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

  def join(conn, %{"token" => token}) when is_binary(token) do
    context = invitation_context(conn)

    with {:ok, link} <- InviteLinks.get_personal_invite_link_by_token(token),
         {:ok, %{person: person, account: account}} <- AcceptPersonalInvitation.run(link, proof(conn, link), context) do
      path = Paths.home_path(Repo.preload(person, :company).company)

      if conn.assigns[:current_account] do
        redirect(conn, to: path)
      else
        AccountAuth.log_in_account(conn, account, %{"redirect_to" => path, "remember_me" => "true"}, context)
      end
    else
      {:error, {:rate_limited, _} = reason} -> OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)
      _ -> retry(conn, token)
    end
  end

  def join(conn, _), do: send_resp(conn, 400, "")

  def retry(conn, token) do
    conn
    |> delete_session(:invitation_google)
    |> delete_session(:invitation_analytics)
    |> redirect(to: Paths.join_path(URI.encode_www_form(token)) <> "&retry=1")
  end

  defp invitation_context(conn) do
    current = OperatelyWeb.Analytics.context(conn)
    saved = get_session(conn, :invitation_analytics) || current
    if current.preference == "denied", do: Map.put(saved, :preference, "denied"), else: saved
  end
end
