defmodule Operately.CompanyTransfers.Import.AccountResolver do
  @moduledoc """
  Resolves exported account rows to destination account IDs using email matching.
  """

  import Ecto.Query, only: [from: 2]
  require Logger

  alias Operately.CompanyTransfers.Import.Package
  alias Operately.People
  alias Operately.People.Account
  alias Operately.Repo

  # Only the account that requested the import can be linked immediately.
  # Keep source account emails for invitations, without creating destination accounts.
  def prepare(%Package{} = package, requester_id) do
    if Operately.InviteLinks.PersonalInvitation.enabled?() do
      with {:ok, importer} <- Operately.AccountRestrictions.lock_access(requester_id) do
        emails = Map.new(Package.account_rows(package), fn row -> {row["id"], Account.normalize_email(row["email"])} end)
        mapping = for {id, email} <- emails, email == Account.normalize_email(importer.email), into: %{}, do: {id, importer.id}

        tables =
          Enum.map(package.tables, fn
            %{"name" => name} = table when name in ["people", "blobs"] ->
              Map.update!(table, "rows", fn rows -> Enum.map(rows, &detach_account(&1, name, mapping, emails)) end)

            table ->
              table
          end)

        resolution = %{mapping: mapping, reused_count: map_size(mapping), created_count: 0, pending: true}
        {:ok, %{package | tables: tables, table_map: Map.new(tables, &{&1["name"], &1})}, resolution}
      end
    else
      with {:ok, resolution} <- resolve(package), do: {:ok, package, resolution}
    end
  end

  defp detach_account(%{"account_id" => id} = row, table, mapping, emails) when is_binary(id) and is_map_key(emails, id) do
    cond do
      is_map_key(mapping, id) and table == "people" -> Map.merge(row, %{"email" => emails[id], "suspended" => false, "suspended_at" => nil, "type" => "human"})
      is_map_key(mapping, id) -> row
      table == "people" and row["suspended"] != true -> Map.merge(row, %{"account_id" => nil, "email" => emails[id]})
      true -> Map.put(row, "account_id", nil)
    end
  end

  defp detach_account(row, _, _, _), do: row

  def resolve(%Package{} = package) do
    Enum.reduce_while(Package.account_rows(package), {:ok, empty_resolution()}, fn account_row, {:ok, resolution} ->
      case resolve_account(account_row, resolution) do
        {:ok, resolution} -> {:cont, {:ok, resolution}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  def destination_account_ids(%{mapping: mapping}) when is_map(mapping) do
    mapping
    |> Map.values()
    |> Enum.uniq()
  end

  defp resolve_account(%{"id" => source_id, "email" => email} = account_row, resolution) when is_binary(source_id) and is_binary(email) do
    normalized_email = email |> String.trim() |> String.downcase()

    case find_destination_account(normalized_email) do
      %Account{} = account ->
        maybe_log_reused_deleted_account(account, normalized_email)

        {:ok,
         %{
           resolution
           | mapping: Map.put(resolution.mapping, source_id, account.id),
             reused_count: resolution.reused_count + 1
         }}

      nil ->
        attrs = %{
          email: normalized_email,
          full_name: account_row["full_name"] || normalized_email,
          password: random_password()
        }

        case People.register_account(attrs) do
          {:ok, account} ->
            {:ok,
             %{
               resolution
               | mapping: Map.put(resolution.mapping, source_id, account.id),
                 created_count: resolution.created_count + 1
             }}

          {:error, changeset} ->
            {:error, {:account_creation_failed, email, changeset}}
        end
    end
  end

  defp resolve_account(account_row, _resolution) do
    {:error, {:invalid_account_row, account_row}}
  end

  defp empty_resolution do
    %{
      mapping: %{},
      reused_count: 0,
      created_count: 0
    }
  end

  defp find_destination_account(normalized_email) do
    from(a in Account, where: a.email == ^normalized_email)
    |> Repo.one(with_deleted: deleted_placeholder_email?(normalized_email))
  end

  defp maybe_log_reused_deleted_account(%Account{deleted_at: deleted_at, id: account_id}, email) when not is_nil(deleted_at) do
    Logger.info("Reusing soft-deleted destination account #{account_id} for imported deleted placeholder email #{email}")
  end

  defp maybe_log_reused_deleted_account(_account, _email), do: :ok

  defp deleted_placeholder_email?(email) do
    String.starts_with?(email, "deleted+account-") and String.ends_with?(email, "@operately.invalid")
  end

  defp random_password do
    Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false)
  end
end
