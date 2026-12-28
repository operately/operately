defmodule OperatelyWeb.Plugs.ApiFailuresTest do
  use OperatelyWeb.ConnCase

  import Mock

  alias Operately.{AccountRestrictions, People, Repo}
  alias Operately.Support.Factory

  setup ctx do
    ctx = Factory.setup(ctx)
    {:ok, _, token} = People.create_api_token(ctx.creator)
    browser = log_in_account(ctx.conn, ctx.account)
    external = put_req_header(build_conn(), "authorization", "Bearer " <> token)
    Map.merge(ctx, %{browser: browser, external: external})
  end

  test "stops a 343-request burst with 305 distinct failing API paths at the 50th failure", ctx do
    for _ <- 1..38 do
      assert get(ctx.browser, "/api/v2/companies/list").status == 200
    end

    for n <- 1..305 do
      {conn, path, status} =
        if rem(n, 2) == 0 do
          {ctx.external, "/api/external/v1/unknown/operation_#{n}/details", 400}
        else
          {ctx.browser, "/api/v2/unknown/operation_#{n}", 404}
        end

      response = get(conn, path)
      assert response.status == if(n <= 50, do: status, else: 429)
    end

    event = Repo.get_by!(AccountRestrictions.Event, account_id: ctx.account.id)
    assert {event.kind, event.count, event.action} == {:distinct_failures, 50, :restricted}
    assert DateTime.diff(event.expires_at, event.occurred_at) == 3600
    assert [retry] = get_resp_header(get(ctx.browser, "/api/v2/companies/list"), "retry-after")
    assert String.to_integer(retry) in 3500..3600
  end

  test "changing IDs, encodings or query strings on one operation counts only once", ctx do
    set_limit(2)

    short_id = Operately.ShortUuid.encode!("e29990a5-c8d3-4cc8-9a42-47683bea7cb6")
    shorter_id = Operately.ShortUuid.encode!("00010000-0000-4000-8000-000000000000")

    for id <- ["123", "456", Ecto.UUID.generate(), short_id, "project-#{shorter_id}", "0abc", "%31%32%33"] do
      assert get(ctx.browser, "/api/v2/projects/#{id}?page=#{id}").status == 404
    end

    assert get(ctx.browser, "/api/v2/projects/123?different=true").status == 404
    refute AccountRestrictions.current(ctx.account)
    assert get(ctx.browser, "/api/v2/projects/unknownoperationnumber").status == 404
    assert AccountRestrictions.current(ctx.account).action == :restricted
  end

  test "embedded images cannot cause a viewer to be restricted", ctx do
    set_limit(1)
    image = put_req_header(ctx.browser, "sec-fetch-dest", "image")
    assert get(image, "/api/v2/unknown/blobs/#{ctx.creator.id}").status == 400
    refute AccountRestrictions.current(ctx.account)

    fetch = put_req_header(ctx.browser, "sec-fetch-dest", "empty")
    assert get(fetch, "/api/v2/unknown").status == 404
    assert AccountRestrictions.current(ctx.account).action == :restricted
  end

  @tag capture_log: true
  test "a database outage while recording preserves the API failure", ctx do
    with_mock AccountRestrictions, [:passthrough], count_failed_path: fn _, _ -> raise DBConnection.ConnectionError, message: "unavailable" end do
      assert get(ctx.browser, "/api/v2/missing").status == 404
    end
  end

  test "ignores unrelated responses and starts a new window after an admin restores access", ctx do
    set_limit(2)
    ctx = Factory.add_account(ctx, :admin)
    {:ok, admin} = People.Account.promote_to_admin(ctx.admin)

    assert get(ctx.browser, "/api/v2/companies/list").status == 200
    assert get(ctx.browser, "/blobs/#{Ecto.UUID.generate()}").status == 404
    assert put(ctx.browser, "/api/v2/unknown", %{}).status == 405
    assert get(build_conn(), "/api/v2/unknown").status == 404
    assert get(ctx.browser, "/api/v2/first").status == 404
    assert get(ctx.external, "/api/external/v1/second").status == 404

    snapshot = AccountRestrictions.restore_snapshot(ctx.account)
    assert {:ok, _} = AccountRestrictions.review(ctx.account, {:restore, snapshot}, admin, "Resolved")
    assert get(ctx.browser, "/api/v2/third").status == 404
    refute AccountRestrictions.current(ctx.account)
    assert get(ctx.browser, "/api/v2/fourth").status == 404
    assert AccountRestrictions.current(ctx.account).action == :restricted
  end

  defp set_limit(limit) do
    previous = Application.fetch_env!(:operately, :distinct_failure_limit)
    Application.put_env(:operately, :distinct_failure_limit, %{limit: limit, period_seconds: 60})
    on_exit(fn -> Application.put_env(:operately, :distinct_failure_limit, previous) end)
  end
end
