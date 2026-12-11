defmodule OperatelyWeb.Api.Types.ProfileContacts do
  use TurboConnect.Types

  enum :profile_contact_method_type, values: Operately.People.ContactMethod.types()
  enum :profile_contact_visibility, values: Operately.People.ContactMethod.visibilities()

  object :profile_contact_method, for: Operately.People.ContactMethod do
    field :id, :string, null: false
    field :type, :profile_contact_method_type, null: false
    field :label, :string, null: false
    field :value, :string, null: false
    field :preferred, :boolean, null: false
    field? :visibility, :profile_contact_visibility, null: false
    field? :viewer_ids, list_of(:string), null: false
  end

  object :profile_contact_method_input do
    field? :id, :string, null: false
    field :type, :profile_contact_method_type, null: false
    field :label, :string, null: false
    field :value, :string, null: false
    field? :preferred, :boolean, null: false
    field? :visibility, :profile_contact_visibility, null: false
    field? :viewer_ids, list_of(:id), null: false
  end
end
