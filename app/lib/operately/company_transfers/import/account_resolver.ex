defmodule Operately.CompanyTransfers.Import.AccountResolver do
  @moduledoc "Link only the importer. Keep exported addresses for personal invitations."
  alias Operately.CompanyTransfers.Import.Package
  alias Operately.People.Account

  def prepare(%Package{} = package, requester_id) do
    with {:ok, importer} <- Operately.AccountRestrictions.lock_access(requester_id),
         {:ok, emails} <- account_emails(package) do
      mapping = for {id, email} <- emails, email == Account.normalize_email(importer.email), into: %{}, do: {id, importer.id}

      tables =
        Enum.map(package.tables, fn
          %{"name" => name} = table when name in ["people", "blobs"] ->
            Map.update!(table, "rows", fn rows -> Enum.map(rows, &detach_account(&1, name, mapping, emails)) end)

          table ->
            table
        end)

      resolution = %{mapping: mapping, reused_count: map_size(mapping), created_count: 0}
      {:ok, %{package | tables: tables, table_map: Map.new(tables, &{&1["name"], &1})}, resolution}
    end
  end

  defp account_emails(package) do
    Enum.reduce_while(Package.account_rows(package), {:ok, %{}}, fn
      %{"id" => id, "email" => email}, {:ok, emails} when is_binary(id) and is_binary(email) ->
        {:cont, {:ok, Map.put(emails, id, Account.normalize_email(email))}}

      row, _ ->
        {:halt, {:error, {:invalid_account_row, row}}}
    end)
  end

  defp detach_account(%{"account_id" => id} = row, table, mapping, emails) when is_binary(id) and is_map_key(emails, id) do
    cond do
      is_map_key(mapping, id) and table == "people" -> Map.merge(row, %{"email" => emails[id], "suspended" => false, "suspended_at" => nil, "type" => "human"})
      is_map_key(mapping, id) -> row
      table == "people" -> Map.merge(row, %{"account_id" => nil, "email" => emails[id]})
      true -> Map.put(row, "account_id", nil)
    end
  end

  defp detach_account(row, _, _, _), do: row
end
