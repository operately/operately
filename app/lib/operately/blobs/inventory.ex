defmodule Operately.Blobs.Inventory do
  @moduledoc """
  Counts blob IDs across all companies without reading file contents or creating attachments.
  Each resource row (including each document version) counts once per blob. Missing IDs
  have a reference but no blob row. These counts grant no permissions.
  """

  import Ecto.Query

  alias Operately.Blobs.Blob
  alias Operately.CompanyTransfers.Export.FileDiscovery
  alias Operately.CompanyTransfers.Schema.{AppSchemas, PolicyRegistry}
  alias Operately.Repo

  @doc "Stream the inventory inside the caller's transaction. See Operately.Release.blob_inventory/0."
  def count_references do
    blobs =
      from(b in Blob, select: b.id)
      |> Repo.stream()
      |> Map.new(&{&1, :unreferenced})

    resource_tables()
    |> Enum.reduce(blobs, &count_table/2)
    |> Enum.reduce(%{single: 0, shared: 0, missing: 0, unreferenced: 0}, fn {_, status}, counts ->
      Map.update!(counts, status, &(&1 + 1))
    end)
  end

  defp resource_tables do
    PolicyRegistry.included_tables() ++
      Map.keys(PolicyRegistry.polymorphic_tables()) ++
      ["company_export_runs", "company_import_runs"]
  end

  defp count_table(table, counts) do
    fields = AppSchemas.persisted_fields_for_table(table)
    direct = Enum.map(direct_columns(table), &Map.fetch!(fields, &1))
    rich_text = Enum.map(AppSchemas.map_fields_for_table(table), &Map.fetch!(fields, &1))
    columns = direct ++ rich_text

    if columns == [] do
      counts
    else
      schema = AppSchemas.schema_for_table(table)

      from(row in schema, select: map(row, ^columns))
      |> Repo.stream(with_deleted: true)
      |> Enum.reduce(counts, fn row, acc ->
        Enum.reduce(blob_ids(row, direct, rich_text), acc, &count_parent/2)
      end)
    end
  end

  defp blob_ids(row, direct, rich_text) do
    direct_ids = for field <- direct, id = Map.fetch!(row, field), do: id
    embedded_ids = Enum.flat_map(rich_text, &FileDiscovery.rich_text_blob_ids(Map.fetch!(row, &1)))
    Enum.uniq(direct_ids ++ embedded_ids)
  end

  defp direct_columns(table) when table in ["company_export_runs", "company_import_runs"], do: ["package_blob_id"]
  defp direct_columns(table), do: FileDiscovery.direct_blob_fields(table)

  defp count_parent(id, counts) do
    Map.update(counts, id, :missing, fn
      :unreferenced -> :single
      :single -> :shared
      status -> status
    end)
  end
end
