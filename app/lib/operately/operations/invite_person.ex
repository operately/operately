defmodule Operately.Operations.InvitePerson do
  @moduledoc "Reserve a member or guest seat without provisioning or linking an account."
  alias Ecto.Multi
  alias Operately.{Billing, Repo}
  alias Operately.InviteLinks.InvitationDelivery
  alias Operately.Operations.{CompanyMemberAdding, GuestInviting}
  alias Operately.People.Account

  def run(admin, company, attrs, type) when admin.company_id == company.id do
    attrs = Map.update!(attrs, :email, &Account.normalize_email/1)

    with {:ok, delivery} <- InvitationDelivery.mode() do
      Multi.new()
      |> Multi.run(:seat, fn _, _ -> reserve_seat(company) end)
      |> Multi.run(:validation, fn _, _ ->
        Account.invitation_changeset(attrs)
        |> Ecto.Changeset.apply_action(:validate)
      end)
      |> Multi.put(:account, nil)
      |> insert_person(admin, attrs, type)
      |> Multi.run(:invite_link, fn _, %{person: person} -> InvitationDelivery.create(admin, person, delivery) end)
      |> insert_activity(admin, type)
      |> Repo.transaction()
      |> result(company)
    end
  end

  defp reserve_seat(company) do
    with {:ok, company} <- Repo.Locking.lock_for_update(Repo, company),
         :ok <- Billing.Usage.check_member_limit(company) do
      {:ok, Billing.active_member_count(company)}
    end
  end

  defp insert_person(multi, admin, attrs, :human), do: CompanyMemberAdding.insert_member(multi, admin, attrs)
  defp insert_person(multi, admin, attrs, :guest), do: GuestInviting.insert_guest(multi, admin, attrs)

  defp insert_activity(multi, admin, :human), do: CompanyMemberAdding.insert_activity(multi, admin, include_notification: false)
  defp insert_activity(multi, admin, :guest), do: GuestInviting.insert_activity(multi, admin, include_notification: false)

  defp result({:ok, changes}, company) do
    Billing.maybe_enqueue_near_limit_warning_email(company, :member_count, changes.seat)
    Billing.maybe_enqueue_limit_reached_email(company, :member_count, changes.seat)
    {:ok, changes}
  end

  defp result({:error, _, %Ecto.Changeset{} = changeset, _}, _) do
    errors = for {field, {message, opts}} <- changeset.errors, do: %{field: field, message: message, opts: opts}
    {:error, errors}
  end

  defp result({:error, _, reason, _}, _), do: {:error, reason}
end
