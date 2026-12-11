defmodule OperatelyWeb.Api.Types.ProfileContacts do
  use TurboConnect.Types

  enum :profile_contact_method_type, values: Operately.People.ContactMethod.types()
  enum :profile_contact_visibility, values: Operately.People.ContactMethod.visibilities()
  enum :profile_policy_requirement, values: [:manager, :profile_picture]

  object :profile_policy_member_status do
    field :id, :string, null: false
    field :full_name, :string, null: false
    field :avatar_url, :string, null: true
    field :top_level, :boolean, null: false
    field :missing_requirements, list_of(:profile_policy_requirement), null: false
  end

  object :contact_policy_member_status do
    field :id, :string, null: false
    field :full_name, :string, null: false
    field :avatar_url, :string, null: true
    field :missing_types, list_of(:profile_contact_method_type), null: false
  end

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
