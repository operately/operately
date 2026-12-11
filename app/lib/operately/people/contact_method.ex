defmodule Operately.People.ContactMethod do
  use Ecto.Schema
  import Ecto.Changeset

  @types [:phone, :email, :slack, :whatsapp, :telegram, :signal, :discord, :microsoft_teams, :github, :linkedin, :x, :other]
  @visibilities [:selected_people, :company]
  @github_username ~r/\A[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*\z/
  @linkedin_host ~r/\A(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*linkedin\.com\z/i
  @x_host ~r/\A(?:www\.)?(?:x|twitter)\.com\z/i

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
    |> validate_profile_url()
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

  defp validate_profile_url(changeset) do
    case {get_field(changeset, :type), get_field(changeset, :value)} do
      {type, value} when type in [:linkedin, :x] and is_binary(value) ->
        if valid_profile_url?(type, value) do
          changeset
        else
          add_error(changeset, :value, "has invalid format", validation: :format)
        end

      _ ->
        changeset
    end
  end

  defp valid_profile_url?(type, value) do
    with {:ok, %URI{scheme: scheme, host: host, port: port, userinfo: nil}} when scheme in ["http", "https"] and is_binary(host) and port in 0..65535 <- URI.new(value),
         true <- profile_url_host?(type, host),
         # Normalization checks percent escapes and resolves dot segments without changing the saved URL.
         %{path: "/" <> path} <- :uri_string.normalize(value, [:return_map]) do
      path != ""
    else
      _ -> false
    end
  end

  defp profile_url_host?(:linkedin, host), do: Regex.match?(@linkedin_host, host)
  defp profile_url_host?(:x, host), do: Regex.match?(@x_host, host)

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
