defmodule Operately.People.ContactMethod do
  use Ecto.Schema
  import Ecto.Changeset

  @types [:phone, :email, :slack, :whatsapp, :telegram, :signal, :discord, :microsoft_teams, :github, :other]
  @visibilities [:selected_people, :company]
  @github_username ~r/\A[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*\z/

  @primary_key {:id, :binary_id, autogenerate: true}
  embedded_schema do
    field :type, Ecto.Enum, values: @types
    field :label, :string, redact: true
    field :value, :string, redact: true
    field :preferred, :boolean, default: false
    field :visibility, Ecto.Enum, values: @visibilities, default: :selected_people
    field :viewer_ids, {:array, :binary_id}, default: []
  end

  def types, do: @types
  def visibilities, do: @visibilities

  def changeset(method, attrs) do
    method
    |> cast(attrs, [:type, :label, :value, :preferred, :visibility, :viewer_ids])
    |> update_change(:label, &trim/1)
    |> update_change(:value, &trim/1)
    |> normalize_github_username()
    |> validate_required([:type, :value, :preferred, :visibility])
    |> validate_length(:label, max: 100)
    |> validate_length(:value, max: 2048)
    |> normalize_audience()
    |> validate_audience()
  end

  defp trim(nil), do: nil
  defp trim(value), do: String.trim(value)

  defp normalize_github_username(changeset) do
    case {get_field(changeset, :type), get_field(changeset, :value)} do
      {:github, value} when is_binary(value) ->
        username = String.replace_prefix(value, "@", "")

        if byte_size(username) <= 39 and Regex.match?(@github_username, username) do
          put_change(changeset, :value, username)
        else
          add_error(changeset, :value, "has invalid format", validation: :format)
        end

      _ ->
        changeset
    end
  end

  defp normalize_audience(changeset) do
    viewer_ids =
      case get_field(changeset, :visibility) do
        :company -> []
        _ -> changeset |> get_field(:viewer_ids) |> List.wrap() |> Enum.reject(&is_nil/1) |> Enum.uniq()
      end

    put_change(changeset, :viewer_ids, viewer_ids)
  end

  # Preserve existing unshared methods when their audience is unchanged.
  defp validate_audience(%{data: %{id: id}} = changeset) when not is_nil(id) do
    if changed?(changeset, :visibility) or changed?(changeset, :viewer_ids), do: require_audience(changeset), else: changeset
  end

  defp validate_audience(changeset), do: require_audience(changeset)

  defp require_audience(changeset) do
    if get_field(changeset, :visibility) == :selected_people and get_field(changeset, :viewer_ids) == [] do
      add_error(changeset, :viewer_ids, "can't be blank")
    else
      changeset
    end
  end
end
