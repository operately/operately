defmodule OperatelyEE.SupportSession do
  @moduledoc """
  Handles support session functionality for site administrators.
  """

  require Logger

  @doc """
  Checks if the current request is in a support session and returns the person.
  """
  def get_as_person(token, %{id: admin_id} = account, %{id: company_id} = company) do
    with(
      true <- Operately.People.Account.is_site_admin?(account),
      {:ok, %{admin_id: ^admin_id, person_id: person_id} = session} <- decode_support_session_cookie(token, company),
      true <- session[:credential_version] == account.credential_version,
      %Operately.People.Person{company_id: ^company_id} = person <- Operately.People.get_person(person_id),
      true <- Operately.People.Person.active?(person)
    ) do
      {:ok, person}
    else
      _ -> {:error, :not_support_session}
    end
  end

  def decode_support_session_cookie(nil, _), do: {:error, :no_cookie}

  def decode_support_session_cookie(token, company) do
    with(
      {:ok, data} <- Phoenix.Token.decrypt(OperatelyWeb.Endpoint, "support_session", token),
      {:ok, :valid} <- validate_expiry(data),
      {:ok, :valid} <- validate_company(data, company)
    ) do
      {:ok, Map.take(data, [:admin_id, :company_id, :person_id, :credential_version])}
    else
      {:error, _} -> {:error, :invalid_token}
    end
  end

  def create_support_session_token(admin_account, company) do
    # Get the first owner to impersonate during this session
    owners = Operately.Companies.list_owners(company)

    case owners do
      [] ->
        {:error, :no_owners}
      [owner | _] ->
        data = %{
          admin_id: admin_account.id,
          credential_version: admin_account.credential_version,
          company_id: OperatelyWeb.Paths.company_id(company),
          person_id: owner.id,
          expires_at: DateTime.utc_now() |> DateTime.add(3600, :second), # 1 hour
          session_id: Ecto.UUID.generate()
        }

        encrypted_token = Phoenix.Token.encrypt(OperatelyWeb.Endpoint, "support_session", data)
        {:ok, encrypted_token}
    end
  end


  def validate_expiry(%{expires_at: expires_at}) do
    if DateTime.compare(DateTime.utc_now(), expires_at) == :lt do
      {:ok, :valid}
    else
      {:error, :expired}
    end
  end

  def validate_company(data, company) do
    company_id = Map.get(data, :company_id)

    cond do
      company_id == nil ->
        {:error, :invalid_company}

      not is_binary(company_id) ->
        {:error, :invalid_company}

      company_id == OperatelyWeb.Paths.company_id(company) ->
        {:ok, :valid}

      true ->
        {:error, :invalid_company}
    end
  end
end
