defmodule OperatelyWeb.Api.Queries.GetInvitation do
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers
  alias Operately.InviteLinks
  alias OperatelyWeb.AccountAuth

  inputs do
    field :token, :string, null: false
  end

  outputs do
    field :invite_link, :invite_link, null: false
    field :member, :person, null: false
    field? :action, :string, null: true
  end

  def call(conn, inputs) do
    with {:ok, invite_link} <- InviteLinks.get_personal_invite_link_by_token(inputs[:token], preload: [:author, :company, person: [:account]]),
         {:ok, invite_link} <- InviteLinks.validate_personal_invite_link(invite_link),
         %{} = person <- invite_link.person do
      person = %{person | pending_invitation: is_nil(person.account_id) and not is_nil(invite_link.invited_email)}

      {:ok,
       %{
         action: action(conn, invite_link),
         invite_link: Serializer.serialize(invite_link, level: :full),
         member: Serializer.serialize(person, level: :full)
       }}
    else
      _ -> {:error, :not_found}
    end
  end

  defp action(_, %{invited_email: nil}), do: nil

  defp action(conn, link) do
    account = Operately.People.get_account_by_email(link.invited_email)

    case AccountAuth.PersonalInvitation.proof(conn, link) do
      {:signed_in, session} when session.id == account.id -> "join"
      {:signed_in, _} -> "switch_account"
      {:verified_google, _, _} -> "join"
      nil when is_nil(account) and is_nil(link.intended_account_id) -> "create_account"
      nil -> "sign_in"
    end
  end
end
