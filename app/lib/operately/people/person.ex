defmodule Operately.People.Person do
  use Operately.Schema
  use Operately.Repo.Getter

  alias Operately.People.{ContactMethod, Preferences}
  alias Operately.People.Preferences.Notifications, as: NotificationPreferences

  schema "people" do
    belongs_to(:account, Operately.People.Account)
    belongs_to(:company, Operately.Companies.Company)

    belongs_to(:manager, Operately.People.Person, foreign_key: :manager_id)
    has_many(:reports, Operately.People.Person, foreign_key: :manager_id)

    has_one(:access_group, Operately.Access.Group, foreign_key: :person_id)
    has_one(:access_context, through: [:company, :access_context])
    has_many(:access_group_memberships, Operately.Access.GroupMembership, foreign_key: :person_id)

    has_one(:invite_link, Operately.InviteLinks.InviteLink, foreign_key: :person_id)

    field :full_name, :string
    field :title, :string
    field :title_setup_pending, :boolean, default: false
    field :avatar_url, :string
    field :email, :string
    field :timezone, :string
    field :language, :string
    field :description, :map

    embeds_many :contact_methods, ContactMethod, on_replace: :delete
    field :contact_details_revision, :integer, default: 0

    embeds_one :preferences, Preferences, on_replace: :update, defaults_to_struct: true

    field :suspended, :boolean, default: false
    field :suspended_at, :utc_datetime

    field :avatar_blob_id, :binary_id
    field :type, Ecto.Enum, values: [:human, :guest], default: :human

    # loaded via hooks
    field :access_level, :any, virtual: true
    field :permissions, :any, virtual: true
    field :pending_invitation, :boolean, virtual: true
    field :peers, :any, virtual: true

    timestamps()
    request_info()
    requester_access_level()
  end

  def changeset(attrs) do
    changeset(%__MODULE__{}, attrs)
  end

  def changeset(person, attrs) do
    person
    |> cast(attrs, [
      :full_name,
      :title,
      :title_setup_pending,
      :avatar_url,
      :timezone,
      :language,
      :email,
      :account_id,
      :company_id,
      :manager_id,
      :description,
      :suspended,
      :suspended_at,
      :avatar_blob_id,
      :type
    ])
    |> cast_embed(:preferences, with: &Preferences.changeset/2)
    |> complete_title_setup_on_title_change()
    |> validate_inclusion(:language, Operately.I18n.Languages.supported())
    |> validate_required([:full_name, :company_id])
    |> foreign_key_constraint(:avatar_blob_id, name: :people_avatar_blob_id_fkey)
    |> unique_constraint([:company_id, :account_id], name: :people_company_id_account_id_index, message: "Email has already been taken")
    |> Operately.Blobs.Attachments.validate_tracking()
  end

  defp complete_title_setup_on_title_change(changeset) do
    if changeset.data.title_setup_pending and changed?(changeset, :title) do
      put_change(changeset, :title_setup_pending, false)
    else
      changeset
    end
  end

  def active?(%__MODULE__{suspended: false, suspended_at: nil}), do: true
  def active?(_), do: false

  def notification_preferences(%__MODULE__{preferences: %Preferences{notifications: %NotificationPreferences{} = notifications}}), do: notifications
  def notification_preferences(_), do: %NotificationPreferences{}

  def email_preference(person), do: notification_preferences(person).email_preference
  def email_window_minutes(person), do: notification_preferences(person).email_window_minutes
  def notify_about_assignments?(person), do: notification_preferences(person).notify_about_assignments
  def notify_on_mention?(person), do: notification_preferences(person).notify_on_mention
  def send_daily_summary?(person), do: notification_preferences(person).send_daily_summary
  def daily_summary_delivery_time(person), do: notification_preferences(person).daily_summary_delivery_time || NotificationPreferences.default_daily_summary_delivery_time()

  def time_format(%__MODULE__{preferences: %Preferences{time_format: time_format}}) when not is_nil(time_format), do: time_format
  def time_format(_), do: Preferences.default_time_format()

  def language(%__MODULE__{language: language}), do: language
  def language(_), do: nil

  def dismissed_product_release_id(%__MODULE__{preferences: %Preferences{dismissed_product_release_id: id}}), do: id
  def dismissed_product_release_id(_), do: nil

  def short_name(person) do
    parts = String.split(person.full_name, " ")

    first_name = Enum.at(parts, 0)
    last_name = Enum.at(parts, -1)

    last_name_initial = String.first(last_name)

    "#{first_name} #{last_name_initial}."
  end

  def first_name(person) do
    [first_name | _] = String.split(person.full_name, " ")
    first_name
  end

  import Ecto.Query, only: [from: 2]

  #
  # Scope
  #
  def scope_company(query, company_id) do
    from p in query, where: p.company_id == ^company_id
  end

  def scope_active(query) do
    from p in query, where: p.suspended == false and is_nil(p.suspended_at)
  end

  #
  # Custom prealoads
  #

  def preload_peers(person) do
    peers = Operately.People.get_peers(person)
    Map.put(person, :peers, peers)
  end

  def get_by!(:system, field_values) do
    Operately.Repo.get_by!(__MODULE__, field_values)
  end

  def load_permissions(person = %__MODULE__{}, company_read_only \\ false) do
    access_level =
      case person.request_info.requester do
        %{id: id} when id == person.id -> Operately.Access.Binding.full_access()
        _ -> person.request_info.access_level
      end

    perms = Operately.People.Permissions.calculate(access_level, company_read_only: company_read_only)
    Map.put(person, :permissions, perms)
  end
end
