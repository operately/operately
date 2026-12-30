defmodule OperatelyWeb.Api.Helpers.CompanyInvitation do
  use OperatelyWeb.Api.EndpointHelpers
  require Logger

  alias Operately.Billing.EnforceLimits
  alias Operately.Billing.EnforceLimits.LimitError
  alias Operately.Companies.{Company, Permissions}
  alias Operately.Operations.InvitePerson

  def call(conn, inputs, type) do
    case invite(conn, inputs, type) do
      {:ok, %{person: person, invite_link: link}} ->
        # Older clients use new_account to choose the invitation screen. Never disclose account existence.
        {:ok, %{invite_link: Serializer.serialize(link, level: :full), new_account: true, person_id: person.id}}

      {:error, :forbidden} ->
        {:error, :forbidden}

      {:error, [%{field: :email, message: message, opts: opts} | _]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.member(:email, message, opts), %{field: "email"}}

      {:error, [%{field: :full_name, message: message, opts: opts} | _]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.member(:full_name, message, opts), %{field: "full_name"}}

      {:error, [%{message: "Email has already been taken"} | _]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.translate({"Email has already been taken", []}), %{field: "email"}}

      {:error, [%{message: message, opts: opts} | _]} ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.translate({message, opts})}

      {:error, reason} when reason in [:already_invited, :already_member] ->
        {:error, :bad_request, Operately.I18n.ValidationErrors.translate({"Email has already been taken", []}), %{field: "email"}}

      {:error, %LimitError{} = error} ->
        EnforceLimits.to_api_error(error)

      {:error, reason} ->
        category = if is_atom(reason), do: reason, else: :unexpected_error
        Logger.error("Company invitation failed: #{category}")
        {:error, :internal_server_error}
    end
  end

  defp invite(conn, inputs, type) do
    with {:ok, company} <- authorized_company(conn) do
      InvitePerson.run(me(conn), company, inputs, type)
    end
  end

  def authorized_company(conn) do
    admin = me(conn)

    with {:ok, company} <- Company.get(admin, id: admin.company_id),
         {:ok, :allowed} <- Permissions.check(company.request_info.access_level, :can_invite_members, company_read_only: company_read_only(conn)) do
      {:ok, company}
    end
  end
end
