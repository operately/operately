defmodule OperatelyWeb.DesktopSignupControllerTest do
  use OperatelyWeb.ConnCase, async: false

  setup do
    previous = for key <- [:allow_signup_with_email, :allow_signup_with_google], do: {key, Application.fetch_env(:operately, key)}

    on_exit(fn ->
      for {key, value} <- previous do
        case value do
          {:ok, setting} -> Application.put_env(:operately, key, setting)
          :error -> Application.delete_env(:operately, key)
        end
      end
    end)

    Application.put_env(:operately, :allow_signup_with_google, false)
    :ok
  end

  test "the signup link returns a new browser account to desktop approval", %{conn: conn} do
    Application.put_env(:operately, :allow_signup_with_email, true)
    [link] = get(conn, "/desktop") |> html_response(200) |> Floki.parse_document!() |> Floki.attribute("a[href*='intent=signup']", "href")
    params = link |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query() |> Map.put("port", "43210")
    target = get(conn, "/desktop/authorize", params) |> redirected_to() |> URI.parse()
    assert target.path == "/sign_up"

    account = Operately.PeopleFixtures.account_fixture()
    return_to = URI.decode_query(target.query)["redirect_to"]
    approval = build_conn() |> log_in_account(account) |> get(return_to) |> html_response(200)
    assert approval =~ params["challenge"]
    assert approval =~ account.email
  end

  test "closed registration offers sign-in and ignores a signup intent", %{conn: conn} do
    Application.put_env(:operately, :allow_signup_with_email, false)
    html = get(conn, "/desktop") |> html_response(200)
    refute html =~ "intent=signup"
    params = %{"intent" => "signup", "port" => "43210", "challenge" => String.duplicate("a", 43)}
    assert URI.parse(redirected_to(get(conn, "/desktop/authorize", params))).path == "/log_in"
  end
end
