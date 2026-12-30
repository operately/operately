defmodule OperatelyWeb.Api.Companies.InviteGuest do
  @moduledoc """
  Invites a guest to a company.
  """

  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  require Logger
  import Operately.Access.Filters, only: [filter_by_edit_access: 2]
  alias Operately.Billing.EnforceLimits
  alias Operately.Billing.EnforceLimits.LimitError

  inputs do
    field :full_name, :string, null: false
    field :email, :string, null: false
    field :title, :string, null: false
  end

  outputs do
    field? :invite_link, :invite_link, null: true
    field :new_account, :boolean, null: false
    field? :person_id, :string, null: true
  end

  def call(conn, inputs) do
    admin = me(conn)
    current_company = company(conn)

    if admin_has_edit_access?(admin) do
      process_guest_invitation(admin, current_company, inputs)
    else
      {:error, :forbidden}
    end
  end

  defp admin_has_edit_access?(admin) do
    from(c in Operately.Companies.Company, where: c.id == ^admin.company_id)
    |> filter_by_edit_access(admin.id)
    |> Repo.exists?()
  end

  defp process_guest_invitation(admin, company, inputs) do
    case Operately.Operations.GuestInviting.run(admin, company, inputs) do
      {:ok, changes} ->
        invite_link = changes[:invite_link]
        person = changes[:person]
        new_account = !is_nil(invite_link)

        {:ok,
         %{
           invite_link: invite_link && Serializer.serialize(invite_link, level: :full),
           new_account: new_account,
           person_id: person.id
         }}

      {:error, [%{field: :email, message: message, opts: opts}]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.member(:email, message, opts), %{field: "email"}}

      {:error, [%{field: :full_name, message: message, opts: opts}]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.member(:full_name, message, opts), %{field: "full_name"}}

      {:error, [%{message: "Email has already been taken"}]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.translate({"Email has already been taken", []}), %{field: "email"}}

      {:error, [%{message: message, opts: opts}]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.translate({message, opts})}

      {:error, %LimitError{} = error} ->
        EnforceLimits.to_api_error(error)

      {:error, error} ->
        Logger.error("Unexpected error: #{inspect(error)}")
        raise "Unexpected error"
    end
  end
end
