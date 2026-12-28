defmodule OperatelyEE.AdminApi.Plugs.RequireSiteAdminTest do
  use OperatelyWeb.TurboCase

  alias Operately.AccountRestrictions
  alias Operately.AccountRestrictions.Event
  alias OperatelyEE.AdminApi.Plugs.RequireSiteAdmin

  test "the third denial across admin APIs and support sessions flags the account once without restricting access", ctx do
    ctx = Factory.setup(ctx)
    conn = log_in_account(ctx.conn, ctx.account)
    other_session = log_in_account(ctx.conn, ctx.account)

    assert {401, _} = admin_query(conn, :get_companies, %{})
    assert support_request(other_session, "start").status == 403
    refute Repo.get_by(Event, account_id: ctx.account.id)

    assert {401, _} = admin_query(conn, :get_accounts, %{})
    flag = Repo.get_by!(Event, account_id: ctx.account.id)
    assert {flag.kind, flag.count, flag.action} == {:admin_denied, 3, :none}

    assert support_request(conn, "end").status == 403
    assert {401, _} = admin_query(conn, :get_companies, %{})
    assert Repo.get_by!(Event, account_id: ctx.account.id) == flag
    assert {200, _} = query(conn, [:companies, :list], %{})
  end

  test "anonymous requests, browser subresources and company permission errors do not count", ctx do
    ctx = ctx |> Factory.setup() |> Factory.add_company_member(:member)
    member = Factory.log_in_person(ctx, :member)
    image = put_req_header(member.conn, "sec-fetch-dest", "image")

    assert {401, _} = admin_query(ctx.conn, :get_companies, %{})
    assert support_request(ctx.conn, "start").status == 401
    assert {401, _} = admin_query(image, :get_companies, %{})
    assert {403, _} = query(member.conn, [:companies, :get_profile_policy_settings], %{})
    assert {401, _} = admin_query(member.conn, :get_companies, %{})
    assert support_request(member.conn, "start").status == 403
    refute Repo.get_by(Event, account_id: ctx.member.account_id, kind: :admin_denied)
  end

  test "a later independent signal escalates the flag and revokes the existing session", ctx do
    ctx = Factory.setup(ctx)
    conn = log_in_account(ctx.conn, ctx.account)

    for _ <- 1..3 do
      assert {401, _} = admin_query(conn, :get_companies, %{})
    end

    assert {:ok, event} = AccountRestrictions.record(ctx.account, :distinct_failures, Ecto.UUID.generate(), 50)
    assert event.action == :pending_review
    assert {401, _} = query(conn, [:companies, :list], %{})
  end

  test "operator locale uses their account, not the administration target, and respects language changes", ctx do
    ctx = Factory.setup(ctx)
    {:ok, _} = Operately.People.update_person(ctx.creator, %{language: "pt-BR"})
    {:ok, account} = Operately.People.Account.promote_to_admin(ctx.account)
    target = Operately.CompaniesFixtures.company_fixture()
    previous = Gettext.get_locale(OperatelyWeb.Gettext)
    on_exit(fn -> Gettext.put_locale(OperatelyWeb.Gettext, previous) end)

    conn = ctx.conn |> Plug.Conn.assign(:current_account, account) |> Plug.Conn.assign(:current_company, target)
    assert RequireSiteAdmin.call(conn, []).assigns.locale == "pt-BR"
    assert Gettext.get_locale(OperatelyWeb.Gettext) == "pt_BR"

    {:ok, _} = Operately.People.update_person(ctx.creator, %{language: "en"})
    assert RequireSiteAdmin.call(conn, []).assigns.locale == "en"
    assert Gettext.get_locale(OperatelyWeb.Gettext) == "en"
  end

  defp support_request(conn, action) do
    Phoenix.ConnTest.dispatch(conn, OperatelyWeb.Endpoint, :post, "/admin/api/support-session/#{action}", %{})
  end
end
