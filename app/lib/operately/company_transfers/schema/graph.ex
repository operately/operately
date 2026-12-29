defmodule Operately.CompanyTransfers.Schema.Graph do
  @moduledoc """
  PostgreSQL schema introspection for company transfers.

  Queries the database to discover:
  - All tables in the `public` schema
  - Column definitions with types and nullability
  - Foreign key relationships with delete rules

  ## Key Functions

  - `get_tables/0` - List all tables
  - `get_columns/1` - Get columns for a table
  - `get_foreign_keys/1` - Get FK relationships for a table
  - `build_dependency_graph/0` - Build table dependency graph from FKs

  Reading PostgreSQL metadata instead of Ecto reflection provides:
  - **Completeness**: Captures all tables, even without Ecto schemas
  - **Accuracy**: Reflects actual DB state, not code definitions
  - **Flexibility**: Works with future schema changes automatically
  - **Type info**: Provides column types needed for serialization
  """

  alias Operately.Repo

  def load_schema do
    tables = get_tables()

    %{
      tables: tables,
      columns: columns_by_table(tables),
      foreign_keys: foreign_keys_by_table(tables)
    }
  end

  def get_tables do
    query = """
    SELECT table_name
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_type = 'BASE TABLE'
    ORDER BY table_name
    """

    Enum.map(Repo.query!(query).rows, &hd/1)
  end

  def get_columns(table_name) when is_binary(table_name) do
    [table_name] |> columns_by_table() |> Map.fetch!(table_name)
  end

  def get_all_columns, do: columns_by_table(get_tables())

  defp columns_by_table(tables) do
    query = """
    SELECT
      table_name,
      column_name,
      CASE WHEN udt_name = '_uuid' THEN 'uuid[]' ELSE data_type END,
      is_nullable,
      column_default
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = ANY($1::text[])
    ORDER BY table_name, ordinal_position
    """

    columns =
      Repo.query!(query, [tables]).rows
      |> Enum.group_by(&hd/1, fn [_, name, type, nullable, default] ->
        %{name: name, type: type, nullable: nullable == "YES", default: default}
      end)

    Map.new(tables, &{&1, Map.get(columns, &1, [])})
  end

  def get_foreign_keys(table_name) when is_binary(table_name) do
    [table_name] |> foreign_keys_by_table() |> Map.get(table_name, [])
  end

  def get_all_foreign_keys, do: foreign_keys_by_table(get_tables())

  # Match columns by position within each constraint, even when tables reuse a
  # constraint name. Keep the visibility rules of the information_schema views.
  defp foreign_keys_by_table(tables) do
    query = """
    SELECT child.relname, source.attname, parent.relname, target.attname,
      CASE fk.confdeltype
        WHEN 'a' THEN 'NO ACTION'
        WHEN 'r' THEN 'RESTRICT'
        WHEN 'c' THEN 'CASCADE'
        WHEN 'n' THEN 'SET NULL'
        WHEN 'd' THEN 'SET DEFAULT'
      END
    FROM pg_constraint fk
    JOIN pg_class child ON child.oid = fk.conrelid
    JOIN pg_class parent ON parent.oid = fk.confrelid
    CROSS JOIN LATERAL unnest(fk.conkey, fk.confkey) WITH ORDINALITY AS pair(src, dst, position)
    JOIN pg_attribute source ON source.attrelid = child.oid AND source.attnum = pair.src
    JOIN pg_attribute target ON target.attrelid = parent.oid AND target.attnum = pair.dst
    WHERE fk.contype = 'f'
      AND child.relnamespace = 'public'::regnamespace
      AND parent.relnamespace = 'public'::regnamespace
      AND child.relname = ANY($1::text[])
      AND pg_has_role(parent.relowner, 'USAGE')
      AND (
        pg_has_role(child.relowner, 'USAGE')
        OR (
          has_column_privilege(child.oid, source.attnum, 'SELECT, INSERT, UPDATE, REFERENCES')
          AND (has_table_privilege(child.oid, 'INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
            OR has_any_column_privilege(child.oid, 'INSERT, UPDATE, REFERENCES'))
        )
      )
    ORDER BY child.relname, fk.conname, pair.position
    """

    Repo.query!(query, [tables]).rows
    |> Enum.group_by(&hd/1, fn [_, column, table, target, rule] ->
      %{column: column, references_table: table, references_column: target, on_delete: rule}
    end)
  end

  def build_dependency_graph do
    foreign_keys = get_all_foreign_keys()

    Enum.reduce(foreign_keys, %{}, fn {table, fks}, acc ->
      dependencies =
        fks
        |> Enum.map(& &1.references_table)
        |> Enum.reject(&(&1 == table))
        |> Enum.uniq()

      if dependencies == [] do
        acc
      else
        Map.put(acc, table, dependencies)
      end
    end)
  end
end
