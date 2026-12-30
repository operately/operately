defmodule Operately.CompanyTransfers.Import.AccountResolverTest do
  use Operately.DataCase

  alias Operately.CompanyTransfers.Import.{AccountResolver, Package}

  test "prepare/2 rejects invalid account rows", ctx do
    ctx = Factory.add_account(ctx, :importer)
    invalid_row = %{"id" => Ecto.UUID.generate()}
    valid_row = %{"id" => Ecto.UUID.generate(), "email" => "valid@example.com"}

    assert {:error, {:invalid_account_row, ^invalid_row}} =
             package_with_account_rows([invalid_row, valid_row])
             |> AccountResolver.prepare(ctx.importer.id)
  end

  test "only the importer is mapped, even for known destination addresses", ctx do
    ctx = ctx |> Factory.add_account(:importer) |> Factory.add_account(:other)
    id = Ecto.UUID.generate()

    package =
      package_with_account_rows([
        %{"id" => id, "email" => String.upcase(ctx.importer.email)},
        %{"id" => Ecto.UUID.generate(), "email" => ctx.other.email}
      ])

    assert {:ok, _, resolution} = AccountResolver.prepare(package, ctx.importer.id)
    assert resolution.mapping == %{id => ctx.importer.id}
  end

  defp package_with_account_rows(rows) do
    accounts_table = %{"name" => "accounts", "rows" => rows}

    %Package{
      manifest: %{},
      tables: [accounts_table],
      table_map: %{"accounts" => accounts_table},
      files: []
    }
  end
end
