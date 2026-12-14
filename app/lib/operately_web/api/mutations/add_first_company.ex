defmodule OperatelyWeb.Api.Mutations.AddFirstCompany do
  use TurboConnect.Mutation

  alias OperatelyWeb.AccountAuth
  alias OperatelyWeb.Api.Serializer

  inputs do
    field? :company_name, :string, null: true
    field? :full_name, :string, null: true
    field? :email, :string, null: true
    field? :title, :string, null: true
    field? :password, :string, null: true
    field? :password_confirmation, :string, null: true
  end

  outputs do
    field? :company, :company, null: true
  end

  def call(conn, inputs) do
    cond do
      Operately.Setup.configured?() -> {:error, :bad_request}
      not valid_csrf_token?(conn) -> {:error, :forbidden}
      true -> setup(conn, inputs)
    end
  end

  defp valid_csrf_token?(conn) do
    state = Plug.Conn.get_session(conn, "_csrf_token")
    token = Plug.Conn.get_req_header(conn, "x-csrf-token") |> List.first()
    Plug.CSRFProtection.valid_state_and_csrf_token?(state, token)
  end

  defp setup(conn, inputs) do
    with {:ok, company} <- Operately.Operations.CompanyAdding.run(inputs, nil, OperatelyWeb.Analytics.context(conn)) do
      account = Operately.People.get_account_by_email(inputs.email)
      {:ok, admin} = Operately.People.Account.promote_to_admin(account)
      conn = AccountAuth.start_account_session(conn, admin, %{"remember_me" => "true"})
      {:ok, %{company: Serializer.serialize(company)}, conn}
    end
  end
end
