defmodule Operately.CompanyTransfers.Export.Relational.SqlTest do
  use Operately.DataCase

  alias Operately.CompanyTransfers.Package.Paths
  alias Operately.CompanyTransfers.Export.Relational.Sql

  setup do
    on_exit(fn -> File.rm_rf!(Paths.root()) end)
    {:ok, Factory.setup(%{})}
  end

  describe "ownership_query/2" do
    test "includes a row once when either or both foreign keys lead to the company", ctx do
      other = Factory.setup(%{})
      Repo.query!("CREATE TEMP TABLE export_links (id integer, author_id uuid, reviewer_id uuid) ON COMMIT DROP")

      Repo.query!(
        "INSERT INTO export_links VALUES (1, $1, NULL), (2, NULL, $1), (3, $1, $1), (4, $2, $2)",
        [Ecto.UUID.dump!(ctx.creator.id), Ecto.UUID.dump!(other.creator.id)]
      )

      paths =
        for column <- ["author_id", "reviewer_id"] do
          [
            %{to_table: "people", column: column, references_column: "id"},
            %{to_table: "companies", column: "company_id", references_column: "id"}
          ]
        end

      query = Sql.ownership_query("export_links", paths)
      rows = Repo.query!(query, [Ecto.UUID.dump!(ctx.company.id)]).rows

      assert Enum.sort(Enum.map(rows, &hd/1)) == [1, 2, 3]

      # A single join to the shared parent must not duplicate its children.
      Repo.query!("CREATE TEMP TABLE export_children (id int, link_id int) ON COMMIT DROP")
      Repo.query!("INSERT INTO export_children VALUES (1, 3)")
      link = %{to_table: "export_links", column: "link_id", references_column: "id"}
      children = Sql.ownership_query("export_children", Enum.map(paths, &[link | &1]))
      assert Repo.query!(children, [Ecto.UUID.dump!(ctx.company.id)]).rows == [[1, 3]]
    end

    test "only follows the space's default hub when the path has not already visited hubs", ctx do
      company_id = Ecto.UUID.dump!(ctx.company.id)
      Repo.query!("CREATE TEMP TABLE export_spaces (id int, company_id uuid, default_hub_id int) ON COMMIT DROP")
      Repo.query!("CREATE TEMP TABLE export_hubs (id int, company_id uuid, space_id int) ON COMMIT DROP")
      Repo.query!("CREATE TEMP TABLE export_links (id int, space_id int, hub_id int) ON COMMIT DROP")
      Repo.query!("INSERT INTO export_spaces VALUES (1, NULL, 1)")
      Repo.query!("INSERT INTO export_hubs VALUES (1, $1, NULL), (2, NULL, 1)", [company_id])
      Repo.query!("INSERT INTO export_links VALUES (1, 1, NULL), (2, NULL, 2)")

      space = %{to_table: "export_spaces", column: "space_id", references_column: "id"}
      hub = %{to_table: "export_hubs", column: "hub_id", references_column: "id"}
      company = %{to_table: "companies", column: "company_id", references_column: "id"}

      # Only the direct space path can visit its default hub. Going through
      # hub 2 first would repeat the hubs table, which OwnershipPaths excludes.
      paths = [[space, company], [space, %{hub | column: "default_hub_id"}, company], [hub, company], [hub, space, company]]
      query = Sql.ownership_query("export_links", paths)

      assert Repo.query!(query, [company_id]).rows == [[1, 1, nil]]
    end

    test "raises when the table identifier is unsafe" do
      assert_raise ArgumentError, ~r/Unsafe SQL table/, fn ->
        Sql.ownership_query("tasks; DROP TABLE companies; --", [[]])
      end
    end

    test "raises when a path edge contains an unsafe table identifier" do
      path = [
        %{from_table: "tasks", to_table: "projects; DROP TABLE companies; --", column: "project_id", references_column: "id"}
      ]

      assert_raise ArgumentError, ~r/Unsafe SQL path.to_table/, fn ->
        Sql.ownership_query("tasks", [path])
      end
    end

    test "raises when a path edge does not have the expected shape" do
      assert_raise ArgumentError, ~r/Invalid ownership path edge/, fn ->
        Sql.ownership_query("tasks", [[%{to_table: "projects"}]])
      end
    end
  end

  describe "fetch_rows_by_column!/4" do
    test "returns rows sorted by primary key rather than input order", ctx do
      other_ctx = Factory.setup(%{})
      input_ids = Enum.sort([ctx.company.id, other_ctx.company.id], :desc)

      rows =
        Sql.fetch_rows_by_column!(
          "companies",
          "id",
          input_ids,
          [%{name: "id", type: "uuid"}]
        )

      ids = Enum.map(rows, & &1["id"])

      assert ids == Enum.sort(ids)
      assert ids != input_ids
      assert Enum.sort(ids) == Enum.sort([ctx.company.id, other_ctx.company.id])
    end

    test "treats values as bound parameters instead of executable SQL", ctx do
      malicious_name = ctx.company.name <> "' OR 1=1 --"

      rows =
        Sql.fetch_rows_by_column!(
          "companies",
          "name",
          [malicious_name],
          [%{name: "id"}]
        )

      assert rows == []
    end

    test "raises when the table identifier is unsafe" do
      assert_raise ArgumentError, ~r/Unsafe SQL identifier/, fn ->
        Sql.fetch_rows_by_column!("companies; DROP TABLE people; --", "id", ["1"], [%{name: "id"}])
      end
    end

    test "raises when the column identifier is unsafe" do
      assert_raise ArgumentError, ~r/Unsafe SQL identifier/, fn ->
        Sql.fetch_rows_by_column!("companies", "id; DROP TABLE people; --", ["1"], [%{name: "id"}])
      end
    end

    test "returns an empty list when no values are provided" do
      assert Sql.fetch_rows_by_column!("companies", "id", [], [%{name: "id"}]) == []
    end
  end

  describe "result_rows/1" do
    test "converts SQL results into column-keyed maps" do
      result = %{
        columns: ["id", "name", "active"],
        rows: [
          ["1", "Acme", true],
          ["2", "Globex", false]
        ]
      }

      assert Sql.result_rows(result) == [
               %{"id" => "1", "name" => "Acme", "active" => true},
               %{"id" => "2", "name" => "Globex", "active" => false}
             ]
    end
  end
end
