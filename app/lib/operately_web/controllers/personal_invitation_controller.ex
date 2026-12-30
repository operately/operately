defmodule OperatelyWeb.PersonalInvitationController do
  use OperatelyWeb, :controller
  alias Operately.{InviteLinks, Repo}
  alias Operately.Operations.AcceptPersonalInvitation
  alias OperatelyWeb.{AccountAuth, Paths}

  def join(conn, %{"token" => token}) when is_binary(token) do
    context = AccountAuth.PersonalInvitation.analytics_context(conn)

    with {:ok, link} <- InviteLinks.get_personal_invite_link_by_token(token),
         {:ok, %{person: person, account: account}} <- AcceptPersonalInvitation.run(link, AccountAuth.PersonalInvitation.proof(conn, link), context) do
      path = Paths.home_path(Repo.preload(person, :company).company)

      if conn.assigns[:current_account] do
        redirect(conn, to: path)
      else
        AccountAuth.log_in_account(conn, account, %{"redirect_to" => path, "remember_me" => "true"}, context)
      end
    else
      {:error, {:rate_limited, _} = reason} -> OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)
      _ -> AccountAuth.PersonalInvitation.retry(conn, token)
    end
  end

  def join(conn, _), do: send_resp(conn, 400, "")
end
