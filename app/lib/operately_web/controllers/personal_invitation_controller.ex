defmodule OperatelyWeb.PersonalInvitationController do
  use OperatelyWeb, :controller
  use Gettext, backend: OperatelyWeb.Gettext
  alias Operately.{InviteLinks, Repo}
  alias Operately.Operations.AcceptPersonalInvitation
  alias OperatelyWeb.{AccountAuth, Paths}

  def remember_google(conn, link, proof) do
    conn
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
    with {:ok, link} <- InviteLinks.get_personal_invite_link_by_token(token),
         {:ok, %{person: person, account: account}} <- AcceptPersonalInvitation.run(link, proof(conn, link)) do
      path = Paths.home_path(Repo.preload(person, :company).company)

      if conn.assigns[:current_account] do
        redirect(conn, to: path)
      else
        AccountAuth.log_in_account(conn, account, %{"redirect_to" => path, "remember_me" => "true"})
      end
    else
      {:error, {:rate_limited, _} = reason} -> OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)
      _ -> conn |> delete_session(:invitation_google) |> put_flash(:error, gettext("This invitation is no longer valid. Ask your company administrator for a new link.")) |> redirect(to: "/")
    end
  end

  def join(conn, _), do: send_resp(conn, 400, "")
end
