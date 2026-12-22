defmodule OperatelyWeb.DesktopSessionControllerTest do
  use OperatelyWeb.ConnCase, async: true

  alias Operately.Support.Factory

  setup :register_and_log_in_account

  test "only the initiating webview can redeem browser approval, once, for a persistent session", %{conn: browser, account: account} = ctx do
    desktop = get(build_conn(), "/desktop")
    [link] = desktop |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a[data-action=login]", "href")
    challenge = URI.decode_query(URI.parse(link).query)["challenge"]
    params = %{"port" => "43210", "challenge" => challenge}

    approval = get(build_conn(), "/desktop/authorize", params)
    assert %{"redirect_to" => return_to} = URI.decode_query(URI.parse(redirected_to(approval)).query)
    assert URI.parse(return_to).path == "/desktop/authorize"
    approval_page = html_response(get(browser, return_to), 200)
    assert approval_page =~ account.email
    assert Floki.find(Floki.parse_document!(approval_page), "form[action='/desktop/authorize'] #open-desktop-links[type=checkbox]") == []

    Factory.enable_feature(ctx, "desktop_links")
    approval_page = html_response(get(browser, return_to), 200)
    assert Floki.find(Floki.parse_document!(approval_page), "form[action='/desktop/authorize'] #open-desktop-links[type=checkbox]") != []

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
    [link] = desktop |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a[data-action=login]", "href")
    params = URI.decode_query(URI.parse(link).query)
    assert post(browser, "/desktop/authorize", Map.put(params, "port", "8080@elsewhere")).status == 400

    callback = browser |> post("/desktop/authorize", Map.put(params, "port", "45000")) |> redirected_to() |> URI.parse()
    import Ecto.Query
    from(t in Operately.People.AccountToken, where: like(t.context, "desktop:%"))
    |> Operately.Repo.update_all(set: [inserted_at: NaiveDateTime.add(NaiveDateTime.utc_now(:second), -600)])

    assert get(recycle(desktop), "/desktop/finish", URI.decode_query(callback.query)).status == 403
  end

  test "a desktop can add a second account, switch after relaunch, and sign out of only one account", %{conn: browser, account: first} do
    second = Operately.PeopleFixtures.account_fixture()
    desktop = get(build_conn(), "/desktop")
    signed_in = approve(desktop, browser, login_challenge(desktop))
    adding = get(recycle(signed_in), "/desktop/add")
    challenge = login_challenge(adding)
    second_browser = log_in_account(build_conn(), second)
    added = approve(adding, second_browser, challenge)
    assert current_account(added).id == second.id

    reopened = recycle(added) |> delete_req_cookie("_operately_key")
    switched = post(reopened, "/desktop/switch", %{"account_id" => first.id})
    assert current_account(switched).id == first.id
    assert current_account(post(recycle(switched), "/desktop/switch", %{"account_id" => second.id})).id == second.id

    signed_out = delete(recycle(switched), "/accounts/log_out")
    chooser = get(recycle(signed_out), "/desktop")
    assert html_response(chooser, 200) =~ second.email
    refute html_response(chooser, 200) =~ first.email
    assert current_account(post(recycle(chooser), "/desktop/switch", %{"account_id" => second.id})).id == second.id
    assert post(build_conn(), "/desktop/switch", %{"account_id" => second.id}).status == 403
  end

  test "the menu shows each saved account's photo and keeps uploads scoped to that device", %{conn: browser, person: person, account: first} do
    alias Operately.Blobs.Blob
    alias Operately.People

    photo = Operately.BlobsFixtures.blob_fixture(%{company_id: person.company_id, author_id: person.id, content_type: "image/png", status: :uploaded})
    {:ok, _} = People.update_person(person, %{avatar_url: Blob.url(photo), avatar_blob_id: photo.id})
    desktop = get(build_conn(), "/desktop")
    first_session = approve(desktop, browser, login_challenge(desktop))

    other = Operately.Support.Factory.setup(%{})
    external_url = "https://example.com/portrait.jpg"
    {:ok, _} = People.update_person(other.creator, %{avatar_url: external_url})
    adding = get(recycle(first_session), "/desktop/add")
    second_session = approve(adding, log_in_account(build_conn(), other.account), login_challenge(adding))
    page = get(recycle(second_session), "/")
    photos = Map.new(page.assigns.app_config.desktopAccounts, &{&1.id, &1.avatarUrl})
    assert photos[other.account.id] == external_url
    assert photos[first.id] == "/desktop/avatars/#{photo.id}"
    assert get(recycle(second_session), Blob.url(photo)).status == 404
    image = get(recycle(second_session), photos[first.id])
    assert URI.parse(redirected_to(image)).path =~ Blob.path(photo)
    assert get(log_in_account(build_conn(), other.account), photos[first.id]).status == 404

    unrelated = Operately.BlobsFixtures.blob_fixture(%{company_id: person.company_id, author_id: person.id})
    assert get(recycle(second_session), "/desktop/avatars/#{unrelated.id}").status == 404

    People.delete_account_session_token(get_session(first_session, :account_token))
    assert get(recycle(second_session), photos[first.id]).status == 404
  end

  test "adding an account to an existing installation keeps its original session and honors later revocation", %{conn: browser, account: first} do
    legacy = build_conn() |> log_in_account(first) |> put_req_cookie("_operately_desktop", "1")
    original_token = get_session(legacy, :account_token)
    adding = get(legacy, "/desktop/add")
    second = Operately.PeopleFixtures.account_fixture()
    added = approve(adding, log_in_account(build_conn(), second), login_challenge(adding))
    chooser = get(recycle(added), "/desktop/accounts")
    assert html_response(chooser, 200) =~ first.email
    Operately.People.delete_account_session_token(original_token)
    expired = post(recycle(chooser), "/desktop/switch", %{"account_id" => first.id})
    assert expired.status == 403
    assert current_account(expired).id == second.id
    refute html_response(expired, 403) =~ first.email
    refute html_response(get(browser, "/"), 200) =~ "desktopAccounts"
  end

  test "a throttled desktop can retry an unexpired approval", %{account: account} do
    verifier = Operately.People.DesktopSignIn.new_verifier()
    {:ok, code} = Operately.People.DesktopSignIn.issue(account, Operately.People.DesktopSignIn.challenge(verifier))
    {:ok, _} = Operately.AccountRestrictions.record(account, :high_volume, Ecto.UUID.generate(), 301)

    for _ <- 1..2 do
      desktop = init_test_session(build_conn(), %{desktop_verifier: verifier})
      assert get(desktop, "/desktop/finish", %{code: code}).status == 429
    end
  end

  test "choosing another browser account preserves the desktop challenge", %{conn: browser} do
    desktop = get(build_conn(), "/desktop")
    params = %{"challenge" => login_challenge(desktop), "port" => "43210"}
    changed = post(browser, "/desktop/change-browser-account", params)
    assert is_nil(get_session(changed, :account_token))
    url = URI.parse(redirected_to(changed))
    assert url.path == "/log_in"
    return_to = URI.decode_query(url.query)["redirect_to"] |> URI.parse()
    assert return_to.path == "/desktop/authorize"
    assert URI.decode_query(return_to.query) == params
  end

  defp login_challenge(desktop) do
    [url] = desktop |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a[data-action=login]", "href")
    URI.decode_query(URI.parse(url).query)["challenge"]
  end

  defp approve(desktop, browser, challenge) do
    params = %{"port" => "43210", "challenge" => challenge}
    callback = browser |> post("/desktop/authorize", params) |> redirected_to() |> URI.parse()
    get(recycle(desktop), "/desktop/finish", URI.decode_query(callback.query))
  end

  defp current_account(conn), do: Operately.People.get_account_by_session_token(get_session(conn, :account_token))
end
