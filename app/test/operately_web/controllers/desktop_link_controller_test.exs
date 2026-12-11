defmodule OperatelyWeb.DesktopLinkControllerTest do
  use OperatelyWeb.ConnCase, async: true

  alias OperatelyWeb.DesktopLinks

  @destination "/company/tasks/example?tab=activity&taskId=selected#comment-123"
  @port "43210"

  setup :register_and_log_in_account

  test "opens an ordinary link at its complete destination in the active account", %{conn: browser} do
    desktop = desktop_sign_in(browser)
    assert redirected_to(get(recycle(desktop), "/desktop/open", %{destination: @destination})) == @destination
  end

  test "opens a notification in the recipient's saved account", %{conn: browser, account: first} do
    recipient = Operately.PeopleFixtures.account_fixture()
    recipient_browser = log_in_account(build_conn(), recipient)
    desktop = desktop_sign_in(browser)
    desktop = approve(get(recycle(desktop), "/desktop/add"), recipient_browser)
    desktop = post(recycle(desktop), "/desktop/switch", %{account_id: first.id})

    landing = get(recycle(desktop), "/desktop/open", notification(recipient))
    assert current_account(landing).id == first.id
    assert html_response(landing, 200) =~ ~s(action="/desktop/open")

    opened = post(recycle(landing), "/desktop/open")
    assert redirected_to(opened) == @destination
    assert current_account(opened).id == recipient.id
  end

  test "requires the intended browser account when the notification recipient is missing", %{conn: browser, account: first} do
    recipient = Operately.PeopleFixtures.account_fixture()
    desktop = desktop_sign_in(browser)
    landing = get(recycle(desktop), "/desktop/open", notification(recipient))
    params = authorize_params(landing)

    refute html_response(get(browser, "/desktop/authorize", params), 200) =~ ~s(action="/desktop/authorize")
    assert post(browser, "/desktop/authorize", params).status == 403
    assert current_account(landing).id == first.id

    callback = browser |> post("/desktop/authorize", Map.delete(params, "recipient")) |> redirected_to() |> URI.parse()
    rejected = get(recycle(landing), "/desktop/finish", URI.decode_query(callback.query))
    assert rejected.status == 403
    assert current_account(rejected).id == first.id

    recipient_browser = log_in_account(build_conn(), recipient)
    opened = approve(landing, recipient_browser)
    assert redirected_to(opened) == @destination
    assert current_account(opened).id == recipient.id
  end

  test "keeps a destination through account selection while signed out", %{conn: browser, account: account} do
    desktop = desktop_sign_in(browser)
    chooser = get(recycle(desktop), "/desktop/accounts", %{destination: @destination})
    opened = post(recycle(chooser), "/desktop/switch", %{account_id: account.id})

    assert redirected_to(opened) == @destination
  end

  test "rejects non-page and cross-origin destinations and mismatched notification hints", %{account: account} do
    for destination <- ["https://elsewhere.example", "//elsewhere.example", "/%2Felsewhere.example", "/tasks/../accounts/log_out", "/desktop/finish"] do
      assert get(build_conn(), "/desktop/open", %{destination: destination}).status == 400
    end

    assert get(build_conn(), "/desktop/open", %{notification(account) | destination: "/another-page"}).status == 400
  end

  test "keeps the normal email URL and embeds the recipient before the comment fragment", %{account: recipient} do
    url = OperatelyWeb.Paths.to_url(@destination)
    uri = url |> DesktopLinks.for_email(recipient.id) |> URI.parse()
    assert uri.fragment == "comment-123"

    token = URI.decode_query(uri.query)["desktop_recipient"]
    assert {:ok, %{recipient_id: id}} = DesktopLinks.resolve(@destination, token)
    assert id == recipient.id
    assert DesktopLinks.for_email("https://external.example/page", recipient.id) == "https://external.example/page"
  end

  defp notification(account), do: %{destination: @destination, recipient: DesktopLinks.recipient_token(account.id, @destination)}

  defp desktop_sign_in(browser), do: approve(get(build_conn(), "/desktop"), browser)

  defp authorize_params(landing) do
    [url] = landing |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a[data-action=login]", "href")
    url |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query() |> Map.put("port", @port)
  end

  defp approve(landing, browser) do
    callback = browser |> post("/desktop/authorize", authorize_params(landing)) |> redirected_to() |> URI.parse()
    get(recycle(landing), "/desktop/finish", URI.decode_query(callback.query))
  end

  defp current_account(conn), do: Operately.People.get_account_by_session_token(get_session(conn, :account_token))
end
