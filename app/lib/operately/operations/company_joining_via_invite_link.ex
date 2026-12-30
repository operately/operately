defmodule Operately.Operations.CompanyJoiningViaInviteLink do
  alias Ecto.Multi
  alias Operately.Activities.Activity
  alias Operately.Billing.EnforceLimits.LimitError
  alias Operately.Billing.Usage
  alias Operately.Companies.Company
  alias Operately.Repo
  alias Operately.InviteLinks
  alias Operately.People

  require Logger

  def run(account, token) do
    case InviteLinks.get_invite_link_by_token(token) do
      {:ok, invite_link} ->  handle_operation(account, invite_link)

      {:error, :not_found} -> {:error, :invite_link, :not_found, nil}
    end
    |> case do
      {:ok, %{person: person, invite_link: invite_link}} ->
        Logger.info("Successfully created person #{person.id} for company #{invite_link.company_id} via invite link")
        {:ok, person}

      {:error, :invite_link, :not_found, _changes} ->
        Logger.info("Invite token not found during account creation")
        {:error, :invite_token_not_found}

      {:error, :validate_invite_link, :invite_link_inactive, _changes} ->
        Logger.info("Inactive invite token during account creation")
        {:error, :invite_token_inactive}

      {:error, :validate_invite_link, :invite_link_expired, _changes} ->
        Logger.info("Expired invite token during account creation")
        {:error, :invite_token_invalid}

      {:error, :validate_invite_link, :invite_link_domain_not_allowed, _changes} ->
        Logger.info("Invite link blocked due to email domain restriction")
        {:error, :invite_token_domain_not_allowed}

      {:error, :validate_invite_link, _reason, _changes} ->
        Logger.info("Invalid invite token during account creation")
        {:error, :invite_token_invalid}

      {:error, :validate_person, :invite_link_not_for_person, _changes} ->
        Logger.info("Invite link does not belong to the logged-in account")
        {:error, :invite_token_invalid}

      {:error, :check_member_limit, %LimitError{} = error, _changes} ->
        Logger.info("Company-wide invite blocked because the company is at its member limit")
        {:error, error}

      {:error, step, _reason, _changes} when step in [:account, :company] ->
        {:error, :invite_token_invalid}

      {:error, :account_first_login, reason, _changes} ->
        Logger.error("Failed to mark account first login: #{inspect(reason)}")
        {:error, :person_creation_failed}

      {:error, :person, changeset, _changes} ->
        Logger.error("Failed to create person via invite link: #{inspect(changeset)}")
        {:error, :person_creation_failed}

      {:error, :invite_link_update, reason, _changes} ->
        Logger.error("Failed to increment invite link use count: #{inspect(reason)}")
        {:error, :invite_link_update_failed}
    end
  end

  defp handle_operation(account, invite_link = %{type: :company_wide}) do
    Multi.new()
    |> Multi.run(:account, fn _, _ -> Operately.AccountRestrictions.lock_access(account) end)
    |> Multi.run(:company, fn repo, _ -> Repo.Locking.lock_for_update(repo, invite_link.company) end)
    |> Multi.run(:validate_invite_link, fn repo, %{account: account} ->
      with {:ok, current} <- Repo.Locking.lock_for_update(repo, invite_link),
           true <- current.token == invite_link.token and current.company_id == invite_link.company_id,
           {:ok, _} <- InviteLinks.validate_invite_link(current, account),
           false <- InviteLinks.PersonalInvitation.reserved?(current.company_id, account) do
        {:ok, current}
      else
        {:error, reason} -> {:error, reason}
        _ -> {:error, :invite_link_invalid}
      end
    end)
    |> Multi.run(:invite_link, fn _, %{validate_invite_link: current} -> {:ok, current} end)
    |> Multi.merge(fn %{company: company, account: account, invite_link: invite_link} ->
      case People.get_person(account, company) do
        nil -> add_company_member(account, company, invite_link)
        person -> Multi.put(Multi.new(), :person, person)
      end
    end)
    |> Repo.transaction()
  end

  # Login, public signup and company-wide links are not personal Join actions.
  defp handle_operation(_, %{type: :personal, invited_email: email}) when is_binary(email) do
    {:error, :validate_invite_link, :invite_link_invalid, %{}}
  end

  defp handle_operation(account, invite_link = %{type: :personal}) do
    Multi.new()
    |> Multi.run(:account, fn repo, _ ->
      Operately.Repo.Locking.lock_for_update(repo, account)
    end)
    |> Multi.run(:validate_invite_link, fn _, _ ->
      InviteLinks.get_personal_invite_link_for_update(invite_link.id, invite_link.token)
    end)
    |> Multi.run(:invite_link, fn _, %{validate_invite_link: current} -> {:ok, current} end)
    |> Multi.run(:person, fn _, %{invite_link: invite_link} ->
      {:ok, People.get_person!(invite_link.person_id)}
    end)
    |> Multi.run(:validate_person, fn _, %{person: person, account: account} ->
      cond do
        person.account_id != account.id ->
          {:error, :invite_link_not_for_person}
        person.email != account.email ->
          {:error, :invite_link_not_for_person}
        true ->
          {:ok, person}
      end
    end)
    |> Multi.run(:account_first_login, fn _, %{account: account} ->
      People.mark_account_first_login(account)
    end)
    |> insert_activity()
    |> Multi.run(:invite_link_update, fn _repo, %{invite_link: invite_link} ->
      InviteLinks.revoke_invite_link(invite_link)
    end)
    |> Repo.transaction()
  end

  defp add_company_member(account, company, invite_link) do
    Multi.new()
    |> Multi.run(:check_member_limit, fn _, _ ->
      case Usage.check_member_limit(company) do
        :ok -> {:ok, :within_limit}
        {:error, _reason} = error -> error
      end
    end)
    |> Multi.run(:person, fn _, _ ->
      People.create_person(%{
        full_name: account.full_name,
        email: account.email,
        company_id: invite_link.company_id,
        title_setup_pending: true,
        account_id: account.id
      })
    end)
    |> insert_activity()
    |> Multi.run(:invite_link_update, fn _repo, _ ->
      InviteLinks.increment_use_count(invite_link)
    end)
  end

  defp insert_activity(multi) do
    Multi.insert(multi, :joined_activity, fn %{person: person} ->
      company = Repo.get!(Company, person.company_id) |> Repo.preload(:access_context)
      {:ok, content} = Operately.Activities.build_content("company_member_joined", %{company_id: company.id, person_id: person.id})

      Activity.changeset(%{
        author_id: person.id,
        action: "company_member_joined",
        content: content,
        access_context_id: company.access_context.id,
      })
    end)
  end
end
