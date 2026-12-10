defmodule Operately.CompanyTransfers.Import.Validator.Accounts do
  alias Operately.CompanyTransfers.Import.Package
  alias Operately.CompanyTransfers.Import.Validator.Error

  def validate(errors, %Package{} = package) do
    duplicate_emails =
      package
      |> Package.account_rows()
      |> Enum.map(&normalized_email/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.frequencies()
      |> Enum.filter(fn {_email, count} -> count > 1 end)
      |> Enum.map(&elem(&1, 0))

    if duplicate_emails == [] do
      errors
    else
      [
        Error.new("duplicate_account_emails", "Package contains duplicate account emails", %{
          "emails" => duplicate_emails
        })
        | errors
      ]
    end
  end

  defp normalized_email(%{"email" => email}) when is_binary(email) do
    email |> String.trim() |> String.downcase()
  end

  defp normalized_email(_), do: nil
end
