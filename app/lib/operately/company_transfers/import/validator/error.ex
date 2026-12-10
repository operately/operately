defmodule Operately.CompanyTransfers.Import.Validator.Error do
  def new(code, message, details) do
    %{
      "code" => code,
      "message" => message,
      "details" => details
    }
  end
end
