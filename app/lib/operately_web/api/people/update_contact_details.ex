defmodule OperatelyWeb.Api.People.UpdateContactDetails do
  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.People.ContactDetails

  inputs do
    field :revision, :integer, null: false
    field :methods, list_of(:profile_contact_method_input), null: false
  end

  outputs do
    field :revision, :integer, null: false
    field :methods, list_of(:profile_contact_method), null: false
  end

  def call(conn, inputs) do
    with {:ok, owner} <- find_me(conn),
         :ok <- require_writable_company(conn),
         {:ok, owner} <- ContactDetails.replace(owner, inputs.revision, inputs.methods) do
      {:ok, %{revision: owner.contact_details_revision, methods: Serializer.serialize(owner.contact_methods, level: :full)}}
    else
      {:error, :stale_revision} ->
        {:error, :bad_request, gettext("Contact details changed. Refresh and try again."), %{reason: "stale_revision"}}

      {:error, reason} when reason in [:invalid_contact_method, :invalid_company_member] ->
        {:error, :bad_request, gettext("Check the contact method and its visibility settings.")}

      {:error, %Ecto.Changeset{}} ->
        {:error, :bad_request, gettext("Check the contact method and its visibility settings.")}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp require_writable_company(conn) do
    if company_read_only(conn), do: {:error, :forbidden}, else: :ok
  end
end
