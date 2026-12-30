defmodule OperatelyWeb.Api.People.GetContactDetails do
  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.People.{ContactDetails, Person}

  inputs do
    field :id, :id, null: false
  end

  outputs do
    field :methods, list_of(:profile_contact_method), null: false
    field :revision, :integer, null: true
  end

  def call(conn, %{id: id}) do
    with {:ok, viewer} <- find_me(conn),
         {:ok, owner} <- load_profile(viewer, id) do
      methods = ContactDetails.visible_methods(owner, viewer)

      if viewer.id == owner.id do
        {:ok, %{methods: Serializer.serialize(methods, level: :full), revision: owner.contact_details_revision}}
      else
        {:ok, %{methods: Serializer.serialize(methods), revision: nil}}
      end
    end
  end

  defp load_profile(_, nil), do: {:error, :not_found}
  defp load_profile(%Person{id: id} = viewer, id), do: {:ok, viewer}
  defp load_profile(viewer, id), do: Person.get(viewer, id: id, company_id: viewer.company_id)
end
