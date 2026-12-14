defmodule OperatelyWeb.Api.Mutations.AddFirstCompanyTest do
  use OperatelyWeb.TurboCase

  @add_first_company_input %{
    company_name: "Acme Co.",
    full_name: "John Doe",
    email: "john@your-company.com",
    title: "CEO",
    password: "Aa12345#&!123",
    password_confirmation: "Aa12345#&!123"
  }

  describe "add_first_company functionality" do
    setup %{conn: conn} do
      token = Plug.CSRFProtection.get_csrf_token()

      conn =
        conn
        |> Plug.Test.init_test_session(%{"_csrf_token" => Plug.CSRFProtection.dump_state()})
        |> put_req_header("x-csrf-token", token)

      %{conn: conn}
    end

    test "rejects setup without a valid browser token before creating the account", %{conn: conn} do
      conn = delete_req_header(conn, "x-csrf-token")
      assert {403, _} = mutation(conn, :add_first_company, @add_first_company_input)
      refute Operately.Setup.configured?()
    end

    test "creates company and owner account", ctx do
      assert {200, res} = mutation(ctx.conn, :add_first_company, @add_first_company_input)
      assert res.company.id

      company = Operately.Companies.get_company_by_name("Acme Co.")
      account = Operately.People.get_account_by_email_and_password("john@your-company.com", "Aa12345#&!123")
      group = Operately.Groups.get_group(company.company_space_id)

      assert Operately.Repo.aggregate(Operately.People.Person, :count, :id) == 1
      assert account
      assert account.site_admin
      assert group

      person = Operately.Repo.preload(account, :people).people |> hd()
      owners = Operately.Companies.list_owners(company)

      assert Enum.any?(owners, fn o -> o.id == person.id end)
    end

    test "allows company and admin account creation only once", ctx do
      assert {200, _} = mutation(ctx.conn, :add_first_company, @add_first_company_input)
      assert {400, _res} = mutation(ctx.conn, :add_first_company, @add_first_company_input)

      assert Operately.Companies.count_companies() == 1
    end
  end
end
