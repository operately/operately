defmodule OperatelyWeb.AccountAuth do
  import Plug.Conn
  import Phoenix.Controller

  alias Operately.People
  alias OperatelyWeb.Plugs.AccountAccess
  alias Operately.Billing
  alias Operately.Companies.Company

  # Make the remember me cookie valid for 60 days.
  # If you want bump or reduce this value, also change
  # the token expiry itself in AccountToken.
  @max_age 60 * 60 * 24 * 60
  @device_cookie "_operately_desktop_device"
  @remember_me_cookie "_operately_web_account_remember_me"
  @remember_me_options [sign: true, max_age: @max_age, same_site: "Lax"]

  @doc """
  Logs the account in.

  It renews the session ID and clears the whole session
  to avoid fixation attacks. See the renew_session
  function to customize this behaviour.

  OAuth callers can supply the analytics context saved before the redirect.
  """
  def log_in_account(conn, account, params \\ %{}, analytics_context \\ nil) do
    path = params["redirect_to"] || get_session(conn, :redirect_to) || get_session(conn, :account_return_to) || after_login_path(account)

    conn = start_account_session(conn, account, params, analytics_context)
    if conn.halted, do: conn, else: redirect(conn, to: path)
  end

  @doc "Starts a session for an authenticated account without redirecting the browser."
  def start_account_session(conn, account, params, analytics_context \\ nil) do
    case People.generate_account_session_token(account) do
      {:error, reason} ->
        AccountAccess.deny(conn, reason)

      token ->
        record_login(conn, account, analytics_context)
        activate_session(conn, token, params)
    end
  end

  defp record_login(conn, account, analytics_context) do
    {:ok, account} = People.mark_account_first_login(account)
    Operately.Analytics.on_login(account, analytics_context || OperatelyWeb.Analytics.context(conn))
    account
  end

  defp activate_session(conn, token, params) do
    conn
    |> renew_session()
    |> put_token_in_session(token)
    |> maybe_write_remember_me_cookie(token, params)
  end

  @doc """
  Renews the requesting browser's session only when a password change succeeds.

  Register after fetching the session and before dispatching the mutation so
  renewal runs before Plug.Session persists the response cookies. Read the
  signed remember-me cookie before the password transaction revokes its token.
  Prepare the replacement token here; the mutation inserts it in that transaction.
  """
  def renew_session_on_password_change(conn, account) do
    conn = fetch_cookies(conn, signed: [@remember_me_cookie, @device_cookie])
    remembered_token = conn.cookies[@remember_me_cookie]
    remembered_account = remembered_token && People.get_account_by_session_token(remembered_token)
    params = if remembered_account && remembered_account.id == account.id, do: %{"remember_me" => "true"}, else: %{}

    device_secret =
      case conn.cookies do
        %{@device_cookie => secret} -> secret
        %{"_operately_desktop" => "1"} -> :crypto.strong_rand_bytes(32)
        _ -> nil
      end

    {token, session_token} = People.AccountToken.build_session_token(account)
    session_token = %{session_token | desktop_device_hash: device_secret && :crypto.hash(:sha256, device_secret)}

    conn
    |> assign(:password_change_session_token, session_token)
    |> register_before_send(fn
      %{status: 200} = conn ->
        conn
        |> renew_session()
        |> put_token_in_session(token)
        |> maybe_write_remember_me_cookie(token, params)
        |> put_desktop_cookies(device_secret)

      conn ->
        conn
    end)
  end

  def desktop_device_hash(conn) do
    conn = fetch_cookies(conn, signed: [@device_cookie])
    if secret = conn.cookies[@device_cookie], do: :crypto.hash(:sha256, secret)
  end

  def log_in_desktop_account(conn, account, destination \\ nil) do
    conn = fetch_cookies(conn, signed: [@device_cookie])
    existing_device = conn.cookies[@device_cookie]
    secret = existing_device || :crypto.strong_rand_bytes(32)
    previous_token = if is_nil(existing_device) && conn.cookies["_operately_desktop"] == "1", do: get_session(conn, :account_token)

    case People.DesktopSessions.approve(account, :crypto.hash(:sha256, secret), previous_token) do
      {:error, reason} ->
        AccountAccess.deny(conn, reason)

      token ->
        record_login(conn, account, nil)

        conn
        |> put_desktop_cookies(secret)
        |> activate_session(token, %{"remember_me" => "true"})
        |> redirect(to: destination || after_login_path(account))
    end
  end

  def switch_desktop_account(conn, account, token, destination \\ nil) do
    case Operately.AccountRestrictions.check_access(account) do
      :ok ->
        conn
        |> put_flash(:desktop_account, account.email)
        |> activate_session(token, %{"remember_me" => "true"})
        |> redirect(to: destination || after_login_path(account))

      {:error, reason} ->
        AccountAccess.deny(conn, reason)
    end
  end

  defp put_desktop_cookies(conn, nil), do: conn

  defp put_desktop_cookies(conn, secret) do
    conn
    |> put_resp_cookie(@device_cookie, secret, sign: true, max_age: @max_age, same_site: "Lax")
    |> put_resp_cookie("_operately_desktop", "1", max_age: @max_age, same_site: "Lax")
  end

  defp maybe_write_remember_me_cookie(conn, token, %{"remember_me" => "true"}) do
    put_resp_cookie(conn, @remember_me_cookie, token, @remember_me_options)
  end

  defp maybe_write_remember_me_cookie(conn, _token, _params) do
    conn
  end

  defp after_login_path(account = %Operately.People.Account{}) do
    companies = Operately.Companies.list_companies(account)

    if length(companies) == 1 do
      OperatelyWeb.Paths.home_path(hd(companies))
    else
      "/"
    end
  end

  # This function renews the session ID and erases the whole
  # session to avoid fixation attacks. If there is any data
  # in the session you may want to preserve after log in/log out,
  # you must explicitly fetch the session data before clearing
  # and then immediately set it after clearing, for example:
  #
  #     defp renew_session(conn) do
  #       preferred_locale = get_session(conn, :preferred_locale)
  #
  #       conn
  #       |> configure_session(renew: true)
  #       |> clear_session()
  #       |> put_session(:preferred_locale, preferred_locale)
  #     end
  #
  defp renew_session(conn) do
    conn
    |> configure_session(renew: true)
    |> clear_session()
  end

  @doc """
  Logs the account out.

  It clears all session data for safety. See renew_session.
  """
  def log_out_account(conn) do
    conn |> end_account_session() |> send_resp(200, "")
  end

  def end_account_session(conn) do
    account_token = get_session(conn, :account_token)
    account_token && People.delete_account_session_token(account_token)

    if live_socket_id = get_session(conn, :live_socket_id) do
      OperatelyWeb.Endpoint.broadcast(live_socket_id, "disconnect", %{})
    end

    conn
    |> renew_session()
    |> delete_resp_cookie(@remember_me_cookie)
  end

  @doc """
  Authenticates the account by looking into the session
  and remember me token.
  """
  def fetch_current_account(conn, _opts) do
    {account_token, conn} = ensure_account_token(conn)
    account = account_token && People.get_account_by_session_token(account_token)

    assign(conn, :current_account, account)
  end

  def fetch_current_company(conn, _opts) do
    case get_req_header(conn, "x-company-id") do
      [company_id] ->
        id = OperatelyWeb.Api.Helpers.id_without_comments(company_id)

        with {:ok, short_id} <- Operately.Companies.ShortId.decode(id),
             {:ok, company} <- Company.get(:system, short_id: short_id) do
          assign(conn, :current_company, Billing.attach_access_state(company))
        else
          {:error, _} ->
            conn
            |> send_resp(404, "Not Found")
            |> halt()
        end

      _ ->
        conn
    end
  end

  def fetch_current_person(conn, _opts) do
    if conn.assigns[:current_account] && conn.assigns[:current_company] do
      account = conn.assigns[:current_account]
      company = conn.assigns[:current_company]

      case get_person_for_session(conn, account, company) do
        nil ->
          conn
          |> send_resp(404, "Not Found")
          |> halt()

        person ->
          assign(conn, :current_person, person)
      end
    else
      conn
    end
  end

  defp ensure_account_token(conn) do
    if token = get_session(conn, :account_token) do
      {token, conn}
    else
      conn = fetch_cookies(conn, signed: [@remember_me_cookie])

      if token = conn.cookies[@remember_me_cookie] do
        {token, put_token_in_session(conn, token)}
      else
        {nil, conn}
      end
    end
  end

  @doc """
  Used for routes that require the account to not be authenticated.
  """
  def redirect_if_account_is_authenticated(conn, _opts) do
    if conn.assigns[:current_account] do
      conn
      |> redirect(to: after_login_path(conn.assigns[:current_account]))
      |> halt()
    else
      conn
    end
  end

  @doc """
  Used for routes that require the account to be authenticated.

  If you want to enforce the account email is confirmed before
  they use the application at all, here would be a good place.
  """
  def require_authenticated_account(conn, _opts) do
    if conn.assigns[:current_account] do
      conn
    else
      conn
      |> maybe_store_return_to()
      |> redirect(to: "/log_in")
      |> halt()
    end
  end

  defp put_token_in_session(conn, token) do
    conn
    |> put_session(:account_token, token)
    |> put_session(:live_socket_id, "accounts_sessions:#{Base.url_encode64(token)}")
  end

  defp maybe_store_return_to(%{method: "GET"} = conn) do
    put_session(conn, :account_return_to, current_path(conn))
  end

  defp maybe_store_return_to(conn), do: conn

  defp get_person_for_session(conn, account, company) do
    token = conn.cookies["support_session_token"]

    case OperatelyEE.SupportSession.get_as_person(token, account, company) do
      {:ok, person} ->
        person

      {:error, :not_support_session} ->
        person = Operately.People.get_person(account, company)
        if Operately.People.Person.active?(person), do: person, else: nil
    end
  end
end
