defmodule Operately.SiteMessages.SiteMessage do
  use Operately.Schema

  alias Operately.SiteMessages.SiteMessageCompany

  @fields [:title, :description, :all_companies, :active, :expires_at]

  schema "site_messages" do
    field :title, :string
    field :description, :map
    field :all_companies, :boolean, default: false
    field :active, :boolean, default: true
    field :expires_at, :utc_datetime

    has_many :site_message_companies, SiteMessageCompany
    field :company_ids, {:array, :string}, virtual: true, default: []

    timestamps()
  end

  def changeset(attrs) do
    changeset(%__MODULE__{}, attrs)
  end

  def changeset(site_message, attrs) do
    site_message
    |> cast(attrs, @fields)
    |> validate_required([:title, :description, :all_companies, :active])
    |> validate_length(:title, min: 1, max: 200)
    |> validate_change(:description, fn field, content ->
      if contains_blob?(content), do: [{field, "is invalid"}], else: []
    end)
  end

  defp contains_blob?(%{"type" => "blob"}), do: true
  defp contains_blob?(%{"content" => nodes}) when is_list(nodes), do: Enum.any?(nodes, &contains_blob?/1)
  defp contains_blob?(_), do: false
end
