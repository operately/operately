defmodule Operately.CompanyTransfers.Import.Validator do
  @moduledoc """
  Validates whether a package can be imported by the current Operately instance.
  """

  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Import.Validator.{Accounts, ActivityReferences, Authors, Files, PackageStructure}

  def validate(%Package{} = package) do
    []
    |> PackageStructure.validate(package)
    |> Accounts.validate(package)
    |> ActivityReferences.validate(package)
    |> Authors.validate(package)
    |> Files.validate(package)
    |> Enum.reverse()
    |> case do
      [] -> :ok
      errors -> {:error, errors}
    end
  end
end
