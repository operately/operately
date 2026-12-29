defmodule Operately.CompanyTransfers.Export.Relational.SchemaSnapshotTest do
  use Operately.DataCase

  alias Operately.CompanyTransfers.Export.Relational.SchemaSnapshot
  alias Operately.Support.QueryCounter

  test "loads columns and both directions of the foreign keys in three reads across all tables" do
    {schema, reads} = QueryCounter.count_selects(&SchemaSnapshot.load/0)

    assert Enum.sum(Map.values(reads)) == 3
    assert MapSet.new(Map.keys(schema.columns)) == MapSet.new(schema.tables)
    assert MapSet.new(Map.keys(schema.foreign_keys)) == MapSet.new(schema.tables)
    assert schema.foreign_keys["schema_migrations"] == []
    assert [%{name: "version"}, %{name: "inserted_at"}] = schema.columns["schema_migrations"]

    assert %{column: "author_id", references_table: "people", references_column: "id", on_delete: "SET NULL"} in schema.foreign_keys["messages"]
    assert %{table: "messages", column: "author_id", references_column: "id"} in schema.reverse_foreign_keys["people"]
  end
end
