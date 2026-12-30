defmodule Operately.CompanyTransfers.Import.PostImportNotifier do
  @moduledoc """
  Sends onboarding emails to imported people after the relational import commits.
  """

  import Ecto.Query, only: [from: 2]

  require Logger

  alias Operately.Activities.Activity
  alias Operately.Companies
  alias Operately.Companies.Company
  alias Operately.CompanyTransfers.Import.AccountResolver
  alias Operately.InviteLinks
  alias Operately.InviteLinks.InvitationDelivery
  alias Operately.People
  alias Operately.People.{Account, Person}
  alias Operately.Repo
  alias OperatelyEmail.Emails.{CompanyMemberAddedEmail, GuestInvitedEmail}

  # Queue the invitations in the import transaction. Oban only sees committed jobs.
  def prepare(%{pending: true}, author) do
    people =
      from(p in Person,
        where: p.company_id == ^author.company_id and is_nil(p.account_id) and p.type in [:human, :guest],
        preload: [:invite_link]
      )
      |> Person.scope_active()
      |> Repo.all()

    # Never choose a role arbitrarily when an export contains conflicting records.
    counts = Enum.frequencies_by([author | people], &Account.normalize_email(&1.email))

    {invitable, unresolved} =
      Enum.split_with(people, fn person ->
        email = Account.normalize_email(person.email)
        email not in [nil, ""] and counts[email] == 1
      end)

    suspend_unresolved(unresolved)
    prepare_invitations(invitable, author)
  end

  def prepare(_, _), do: :ok

  defp suspend_unresolved([]), do: :ok

  defp suspend_unresolved(people) do
    ids = Enum.map(people, & &1.id)
    Logger.warning("Suspending imported people with missing or duplicate addresses: #{inspect(ids)}")
    from(p in Person, where: p.id in ^ids) |> Repo.update_all(set: [suspended: true, suspended_at: DateTime.utc_now(:second)])
  end

  defp prepare_invitations([], _), do: :ok

  defp prepare_invitations(people, author) do
    with {:ok, delivery} <- InvitationDelivery.mode() do
      Enum.reduce_while(people, :ok, fn person, :ok ->
        case prepare_invitation(person, author, delivery) do
          {:ok, _} -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
    end
  end

  defp prepare_invitation(%Person{invite_link: nil} = person, author, delivery), do: InvitationDelivery.create(author, person, delivery, preserve_person: true)
  defp prepare_invitation(%Person{invite_link: link}, _, _), do: InvitationDelivery.resend(link)

  def notify(_, _, %{pending: true}, _), do: :ok

  def notify(company_id, requested_by_id, account_resolution, importer_person_id)
      when is_binary(company_id) and is_binary(requested_by_id) and is_binary(importer_person_id) do
    company = Companies.get_company!(company_id)
    destination_account_ids = AccountResolver.destination_account_ids(account_resolution)

    people = people_to_notify(company_id, requested_by_id, destination_account_ids)

    if people == [] do
      :ok
    else
      author = Repo.get_by!(Person, id: importer_person_id, company_id: company_id)

      Enum.each(people, fn person ->
        notify_person(person, company, author)
      end)

      :ok
    end
  end

  defp people_to_notify(_company_id, _requested_by_id, []), do: []

  defp people_to_notify(company_id, requested_by_id, destination_account_ids) do
    from(p in Person,
      where: p.company_id == ^company_id,
      where: p.account_id in ^destination_account_ids,
      where: p.account_id != ^requested_by_id,
      where: p.type in [:human, :guest],
      order_by: [asc: p.inserted_at]
    )
    |> Repo.all()
  end

  defp notify_person(%Person{} = person, company, %Person{} = author) do
    case invite_link_for(person, company, author) do
      {:ok, invite_link} ->
        activity = email_activity(person, company, author, invite_link)
        deliver_email(email_module(person), person, activity)

      {:error, reason} ->
        Logger.error("Failed to prepare post-import notification for person #{person.id}: #{inspect(reason)}")
    end
  end

  defp invite_link_for(person, company, author) do
    if People.account_used?(person.email) do
      {:ok, nil}
    else
      case InviteLinks.get_personal_invite_link_for_person(person.id) do
        {:ok, invite_link} ->
          InviteLinks.refresh_personal_invite_link(invite_link)

        {:error, :not_found} ->
          InviteLinks.create_personal_invite_link(%{
            company_id: company.id,
            author_id: author.id,
            person_id: person.id
          })
      end
    end
  end

  defp email_activity(%Person{} = person, %Company{} = company, %Person{} = author, invite_link) do
    action = activity_action(person)

    %Activity{
      action: action,
      author_id: author.id,
      content: %{
        "company_id" => company.id,
        "person_id" => person.id,
        "invite_link_id" => invite_link && invite_link.id
      }
    }
  end

  defp deliver_email(module, %Person{} = person, %Activity{} = activity) do
    case apply(module, :send, [person, activity]) do
      {:error, reason} ->
        Logger.error("Failed to send post-import notification to person #{person.id}: #{inspect(reason)}")

      _result ->
        :ok
    end
  end

  defp email_module(%Person{type: :guest}), do: GuestInvitedEmail
  defp email_module(%Person{}), do: CompanyMemberAddedEmail

  defp activity_action(%Person{type: :guest}), do: "guest_invited"
  defp activity_action(%Person{}), do: "company_member_added"
end
