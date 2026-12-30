defmodule Operately.Operations.CompanyMemberRestoring do
  alias Ecto.Multi
  alias Operately.Activities
  alias Operately.Billing
  alias Operately.Billing.Usage
  alias Operately.InviteLinks.{InvitationDelivery, PersonalInvitation}
  alias Operately.People.Person
  alias Operately.Repo
  alias Operately.Search.IndexUpdates

  def run(author, company, person) do
    with :ok <- Usage.check_member_limit(company) do
      previous_member_count = Billing.active_member_count(company)

      changeset = Person.changeset(person, %{
        suspended: false,
        suspended_at: nil
      })

      Multi.new()
      |> Multi.update(:person, changeset)
      |> invite_if_unlinked(author, person)
      |> IndexUpdates.enqueue(:search_person, "person", fn changes -> changes.person.id end)
      |> Activities.insert_sync(author.id, :company_member_restoring, fn _changes ->
        %{
          company_id: person.company_id,
          person_id: person.id
        }
      end)
      |> Repo.transaction()
      |> Repo.extract_result(:person)
      |> case do
        {:ok, _restored_person} = result ->
          Billing.maybe_enqueue_near_limit_warning_email(company, :member_count, previous_member_count)
          Billing.maybe_enqueue_limit_reached_email(company, :member_count, previous_member_count)
          result

        {:error, :invitation, reason, _} ->
          {:error, reason}

        error ->
          error
      end
    end
  end

  defp invite_if_unlinked(multi, author, %Person{account_id: nil} = person) do
    if PersonalInvitation.enabled?() and not Person.active?(person) do
      Multi.run(multi, :invitation, fn _, %{person: restored} ->
        with {:ok, delivery} <- InvitationDelivery.mode() do
          InvitationDelivery.create(author, restored, delivery, preserve_person: true)
        end
      end)
    else
      multi
    end
  end

  defp invite_if_unlinked(multi, _, _), do: multi
end
