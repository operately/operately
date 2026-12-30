defmodule Operately.CompanyTransfers.Import.PostImportNotifier do
  @moduledoc """
  Reserves invitations and queues delivery in the import transaction.
  """

  import Ecto.Query, only: [from: 2]

  require Logger

  alias Operately.InviteLinks.InvitationDelivery
  alias Operately.People.{Account, Person}
  alias Operately.Repo

  # Queue the invitations in the import transaction. Oban only sees committed jobs.
  def prepare(author) do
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
end
