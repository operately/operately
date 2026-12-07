defmodule Operately.Operations.PasswordFirstTimeChanging do
  import Ecto.Query, only: [from: 2]

  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities.Activity
  alias Operately.Companies.Company
  alias Operately.InviteLinks
  alias Operately.People.{Account, Person}

  def run(attrs, invite_link, analytics_context \\ %{}) do
    token = Map.get(attrs, :token, Map.get(attrs, "token", invite_link.token))

    prepared_password = Account.password_changeset(%Account{}, attrs) |> Ecto.Changeset.apply_action(:update)

    Multi.new()
    |> lock_and_validate_provisioning(invite_link, token)
    |> Multi.run(:member_account, fn repo, %{provisioning: %{account: account}} ->
      with {:ok, %{hashed_password: hash}} <- prepared_password do
        account
        |> Ecto.Changeset.change(hashed_password: hash, first_login_at: DateTime.utc_now() |> DateTime.truncate(:second))
        |> repo.update()
      end
    end)
    |> track_invitation_completion(analytics_context)
    |> Multi.run(:invite_links, fn _, %{member_account: account} ->
      {:ok, InviteLinks.revoke_personal_invite_links_for_account(account.id)}
    end)
    |> Multi.merge(fn %{provisioning: %{invite_link: link, member: member}} ->
      Multi.new()
      |> insert_activity(link, link.author, member)
      |> insert_joined_activity(member)
    end)
    |> Repo.transaction()
  end

  defp lock_and_validate_provisioning(multi, invite_link, token) do
    Multi.run(multi, :provisioning, fn repo, _ ->
      # Always lock the account before any invitation: different companies can
      # hold provisioning links for the same account.
      with true <- is_binary(token),
           person_id when is_binary(person_id) <- invite_link.person_id,
           %Person{account_id: account_id} when is_binary(account_id) <- repo.get(Person, person_id),
           %Account{} = account <- repo.one(from a in Account, where: a.id == ^account_id, lock: "FOR UPDATE"),
           {:ok, current_link} <- InviteLinks.get_personal_invite_link_for_update(invite_link.id, token),
           current_link <- repo.preload(current_link, [:author, :person]),
           %Person{} = member <- current_link.person,
           true <- member.account_id == account.id,
           true <- is_nil(account.first_login_at) do
        {:ok, %{account: account, invite_link: current_link, member: member}}
      else
        _ -> {:error, :invalid_invitation}
      end
    end)
  end

  defp track_invitation_completion(multi, analytics_context) do
    Operately.Analytics.enqueue_step(multi, :analytics_signup, fn %{member_account: account} ->
      Operately.Analytics.complete_invitation(account, analytics_context)
    end)
  end

  defp insert_activity(multi, invite_link, admin, member) do
    Operately.Activities.insert_sync(multi, member.id, :password_first_time_changed, fn _changes ->
      %{
        invite_link_id: invite_link.id,
        company_id: admin.company_id,
        admin_name: admin.full_name,
        admin_email: admin.email,
        member_name: member.full_name,
        member_email: member.email,
      }
    end)
  end

  defp insert_joined_activity(multi, member) do
    Multi.insert(multi, :joined_activity, fn _changes ->
      company = Repo.get!(Company, member.company_id) |> Repo.preload(:access_context)
      {:ok, content} = Operately.Activities.build_content("company_member_joined", %{company_id: company.id, person_id: member.id})

      Activity.changeset(%{
        author_id: member.id,
        action: "company_member_joined",
        content: content,
        access_context_id: company.access_context.id,
      })
    end)
  end
end
