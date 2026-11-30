defmodule OperatelyWeb.DesktopSessionControllerTest do
  use OperatelyWeb.ConnCase, async: true

  setup :register_and_log_in_account

  test "only the initiating webview can redeem browser approval, once, for a persistent session", %{conn: browser, account: account} do
    desktop = get(build_conn(), "/desktop")
    [link] = desktop |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a", "href")
    challenge = URI.decode_query(URI.parse(link).query)["challenge"]
    params = %{"port" => "43210", "challenge" => challenge}

    approval = get(build_conn(), "/desktop/authorize", params)
    assert %{"redirect_to" => return_to} = URI.decode_query(URI.parse(redirected_to(approval)).query)
    assert URI.parse(return_to).path == "/desktop/authorize"
    assert html_response(get(browser, return_to), 200) =~ account.email

    callback = browser |> post("/desktop/authorize", params) |> redirected_to() |> URI.parse()
    assert {callback.scheme, callback.host, callback.port, callback.path} == {"http", "127.0.0.1", 43210, "/operately/" <> challenge}
    grant = URI.decode_query(callback.query)
    wrong_window = get(build_conn(), "/desktop")
    assert get(recycle(wrong_window), "/desktop/finish", grant).status == 403

    signed_in = get(recycle(desktop), "/desktop/finish", grant)
    assert signed_in.status == 302
    assert Operately.People.get_account_by_session_token(get_session(signed_in, :account_token)).id == account.id
    assert signed_in.resp_cookies["_operately_web_account_remember_me"].max_age > 0
    # Webviews drop session cookies on restart.
    persisted = Enum.filter(signed_in.resp_cookies, fn {_name, cookie} -> (cookie[:max_age] || 0) > 0 end)
    relaunched = Enum.reduce(persisted, build_conn(), fn {name, cookie}, conn -> put_req_cookie(conn, name, cookie.value) end)
    restarted = get(relaunched, "/desktop")
    assert redirected_to(restarted) == "/"
    assert html_response(get(recycle(restarted), "/"), 200) =~ ~s("desktop":true)
    assert get(recycle(desktop), "/desktop/finish", grant).status == 403

    signed_out = delete(recycle(restarted), "/accounts/log_out")
    landing = get(recycle(signed_out), "/")
    assert redirected_to(landing) == "/desktop"
    assert html_response(get(recycle(landing), "/desktop"), 200) =~ "/desktop/browser?"
  end

  test "rejects invalid callback ports and expired grants", %{conn: browser} do
    desktop = get(build_conn(), "/desktop")
    [link] = desktop |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a", "href")
    params = URI.decode_query(URI.parse(link).query)
    assert post(browser, "/desktop/authorize", Map.put(params, "port", "8080@elsewhere")).status == 400

    callback = browser |> post("/desktop/authorize", Map.put(params, "port", "45000")) |> redirected_to() |> URI.parse()
    import Ecto.Query
    from(t in Operately.People.AccountToken, where: like(t.context, "desktop:%"))
    |> Operately.Repo.update_all(set: [inserted_at: NaiveDateTime.add(NaiveDateTime.utc_now(:second), -600)])

    assert get(recycle(desktop), "/desktop/finish", URI.decode_query(callback.query)).status == 403
  end
end
