defmodule Operately.CompanyTransfers.Import.Validator.PackageStructure do
  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Import.Validator.Error
  alias Operately.CompanyTransfers.Package.Limits

  def validate(errors, package) do
    errors
    |> validate_package_limits(package)
    |> validate_company_row(package)
  end

  defp validate_package_limits(errors, %Package{} = package) do
    errors
    |> validate_count_limit(:max_tables_count, length(package.tables))
    |> validate_count_limit(:max_rows_count, rows_count(package))
    |> validate_count_limit(:max_files_count, length(package.files))
  end

  defp validate_count_limit(errors, limit, value) do
    case Limits.validate_value(limit, value) do
      :ok ->
        errors

      {:error, {:package_limit_exceeded, ^limit, max, actual}} ->
        [
          Error.new("package_limit_exceeded", "Package exceeds configured import limit", %{
            "limit" => Atom.to_string(limit),
            "max" => max,
            "actual" => actual
          })
          | errors
        ]
    end
  end

  defp rows_count(%Package{} = package) do
    Enum.reduce(package.tables, 0, fn table, count ->
      count + length(Map.get(table, "rows", []))
    end)
  end

  defp validate_company_row(errors, %Package{} = package) do
    case Package.company_rows(package) do
      [_company_row] ->
        errors

      company_rows ->
        [
          Error.new("invalid_company_count", "Package must contain exactly one company row", %{
            "count" => length(company_rows)
          })
          | errors
        ]
    end
  end
end
