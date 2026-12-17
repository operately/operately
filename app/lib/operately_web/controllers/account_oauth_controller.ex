defmodule OperatelyWeb.AccountOauthController do
  use Gettext, backend: OperatelyWeb.Gettext
  use OperatelyWeb, :controller
  require Logger

  alias Operately.Billing.EnforceLimits.LimitError
  alias Operately.People
  alias Operately.InviteLinks
  alias Operately.Companies
  alias Operately.Oidc
  alias OperatelyWeb.AccountAuth
  alias OperatelyWeb.CliLoginController
  alias OperatelyWeb.Paths

  plug :oidc_proxy_headers when action in [:request, :callback]
  plug :require_oidc_enabled when action in [:request, :callback]
  plug :store_redirect_in_state when action in [:request, :test_google]
  plug Ueberauth

  @cli_auth_session_key :oauth_cli_auth_session_id

  @doc """
  Stores the redirect_to parameter in the session before initiating OAuth flow.
  This ensures we can redirect the user to the correct page after authentication.
  """
  def store_redirect_in_state(conn, _opts) do
    conn
    |> start_cli_request()
    |> put_session(:analytics_context, OperatelyWeb.Analytics.context(conn))
    |> maybe_store_redirect(conn.params["redirect_to"])
    |> maybe_store_invite_token(conn.params["invite_token"])
  end

  # Limit TLS proxy handling to the provider flow. Ueberauth compares the
  # callback URL with the public redirect URI registered at the provider.
  def oidc_proxy_headers(%{params: %{"provider" => "oidc"}} = conn, _opts) do
    Plug.RewriteOn.call(conn, Plug.RewriteOn.init([:x_forwarded_proto, :x_forwarded_port]))
  end

  def oidc_proxy_headers(conn, _opts), do: conn

  def require_oidc_enabled(%{params: %{"provider" => "oidc"}} = conn, _opts) do
    cond do
      not Oidc.Config.enabled?() ->
        conn |> redirect(to: "/log_in?sso_error=not_configured") |> halt()

      Process.whereis(Oidc.Config.issuer()) == nil ->
        Logger.warning("OIDC provider configuration worker is not running")
        conn |> redirect(to: "/log_in?sso_error=failed") |> halt()

      true ->
        conn
    end
  end

  def require_oidc_enabled(conn, _opts), do: conn

  # Ueberauth redirects to the provider itself; this action runs only when the
  # strategy could not build that redirect (for example, no provider configuration).
  def request(%{assigns: %{ueberauth_failure: failure}} = conn, %{"provider" => "oidc"}) do
    Logger.warning("OIDC login request failed: #{inspect(Enum.map(failure.errors, &{&1.message_key, &1.message}))}")
    sso_error(conn, "failed")
  end

  @doc """
  Handles the callback from Google OAuth authentication.

  Browser sign-ins log in normally. CLI requests wait for explicit approval
  before creating an account or authorizing the terminal.
  """
  def callback(
        %{assigns: %{ueberauth_auth: %{info: account_info}}} = conn,
        params = %{"provider" => "google"}
      ) do
    {conn, redirect_params} = get_and_clear_redirect_params(conn, params)
    {conn, invite_token} = get_and_clear_invite_token(conn, params)

    account_attrs = %{
      email: account_info.email,
      name: account_info.name,
      image: account_info.image,
      analytics_context: oauth_analytics_context(conn, invite_token)
    }

    conn = delete_session(conn, :analytics_context)

    {conn, cli_auth_session_id} = get_and_clear_cli_auth_session_id(conn)

    if cli_auth_session_id do
      CliLoginController.request_approval(conn, cli_auth_session_id, account_attrs, invite_token)
    else
      case People.find_or_create_google_account(account_attrs) do
        {:ok, account, _source} ->
          {redirect_params, conn} = maybe_handle_invite(conn, account, invite_token, redirect_params)
          params = Map.put(redirect_params, "remember_me", "true")
          AccountAuth.log_in_account(conn, account, params, account_attrs.analytics_context)

        {:error, :forbidden} ->
          authentication_failed(conn)

        error ->
          Logger.error("Failed to fetch or create account: #{inspect(error)}")
          redirect(conn, to: "/")
      end
    end
  end

  def callback(%{assigns: %{ueberauth_auth: %Ueberauth.Auth{} = auth}} = conn, %{"provider" => "oidc"} = params) do
    case Oidc.Identity.from_ueberauth(auth) do
      {:ok, identity} -> handle_oidc_identity(conn, identity, params)
      {:error, _} -> sso_error(conn, "failed")
    end
  end

  def callback(conn, %{"provider" => "oidc"}) do
    sso_error(conn, "failed")
  end

  def callback(conn, _params) do
    # An older tab can fail while a newer request is pending. The next sign-in clears abandoned CLI state.
    authentication_failed(conn)
  end

  defp authentication_failed(conn) do
    conn
    |> put_flash(:error, gettext("Authentication failed"))
    |> redirect(to: "/")
  end

  defp handle_oidc_identity(conn, identity, params) do
    {conn, redirect_params} = get_and_clear_redirect_params(conn, %{})
    {conn, invite_token} = get_and_clear_invite_token(conn, params)

    analytics_context = oauth_analytics_context(conn, invite_token)
    conn = delete_session(conn, :analytics_context)

    case Oidc.FetchOrLinkAccountOperation.call(identity, invite?: valid_invite?(invite_token, identity), analytics_context: analytics_context) do
      {:ok, account, _source} ->
        {redirect_params, conn} = maybe_handle_invite(conn, account, invite_token, redirect_params)
        params = Map.put(redirect_params, "remember_me", "true")
        AccountAuth.log_in_account(conn, account, params, analytics_context, id_token_session(identity.id_token))

      {:error, :email_not_verified} ->
        sso_error(conn, "email_not_verified", redirect_params["redirect_to"], invite_token)

      {:error, :no_account} ->
        sso_error(conn, "no_account", redirect_params["redirect_to"], invite_token)

      {:error, reason} ->
        Logger.error("OIDC login failed: #{inspect(reason)}")
        sso_error(conn, "failed", redirect_params["redirect_to"], invite_token)
    end
  end

  # Account creation is unlocked only by a usable company-wide invite link
  # (active, and the email domain is allowed). Personal links belong to an
  # existing person/account, so they never justify creating a new account.
  defp valid_invite?(nil, _identity), do: false

  defp valid_invite?(invite_token, identity) do
    with {:ok, link} <- InviteLinks.get_invite_link_by_token(invite_token),
         true <- link.type == :company_wide,
         {:ok, _} <- InviteLinks.validate_invite_link(link, %{email: identity.email}) do
      true
    else
      _ -> false
    end
  end

  # Passed to log_in_account, which stores it after renewing the session.
  # Tokens too large for the cookie are skipped (logout then stays local).
  @max_id_token_bytes 2048

  defp id_token_session(id_token) when is_binary(id_token) and byte_size(id_token) <= @max_id_token_bytes,
    do: %{oidc_id_token: id_token}

  defp id_token_session(_), do: %{}

  defp sso_error(conn, code), do: sso_error(conn, code, nil, nil)

  # Carries the pending redirect and invite token back to the login page, so a retry keeps them.
  defp sso_error(conn, code, redirect_to, invite_token) do
    query =
      [
        {"sso_error", code},
        {"redirect_to", OperatelyWeb.Plugs.SsoOnlyLoginRedirect.safe_redirect_to(redirect_to)},
        {"invite_token", invite_token}
      ]
      |> Enum.reject(fn {_k, v} -> v in [nil, ""] end)
      |> URI.encode_query()

    redirect(conn, to: "/log_in?" <> query)
  end

  defp oauth_analytics_context(conn, invite_token) do
    context = get_session(conn, :analytics_context) |> Operately.Analytics.Context.normalize()
    context = if OperatelyWeb.Analytics.context(conn).preference == "denied", do: Map.put(context, :preference, "denied"), else: context

    context
    |> Map.put(:channel, if(get_session(conn, @cli_auth_session_key), do: "cli", else: "web"))
    |> Map.put(:signup_kind, if(invite_token, do: :invitation, else: :self_service))
  end

  defp get_and_clear_redirect_params(conn, params) do
    redirect_to = get_session(conn, :oauth_redirect_to)

    redirect_params =
      if redirect_to, do: Map.put(params, "redirect_to", redirect_to), else: params

    conn = delete_session(conn, :oauth_redirect_to)

    {conn, redirect_params}
  end

  defp get_and_clear_invite_token(conn, params) do
    invite_token = params["invite_token"] || get_session(conn, :oauth_invite_token)
    conn = delete_session(conn, :oauth_invite_token)

    {conn, normalize_invite_token(invite_token)}
  end

  # A launch link alone must not replace the CLI request already in OAuth.
  defp start_cli_request(conn) do
    id = get_session(conn, :cli_login_request_id)
    conn = delete_session(conn, :cli_login_request_id)

    cond do
      id && conn.params["provider"] != "oidc" && conn.params["redirect_to"] == Paths.cli_login_success_path(id) ->
        conn |> delete_session(:oauth_invite_token) |> put_session(@cli_auth_session_key, id)

      get_session(conn, @cli_auth_session_key) ->
        conn |> delete_session(@cli_auth_session_key) |> delete_session(:oauth_invite_token) |> delete_session(:oauth_redirect_to)

      true ->
        conn
    end
  end

  defp get_and_clear_cli_auth_session_id(conn) do
    cli_auth_session_id = get_session(conn, @cli_auth_session_key)
    conn = delete_session(conn, @cli_auth_session_key)

    {conn, cli_auth_session_id}
  end

  defp maybe_store_redirect(conn, redirect_to) do
    case OperatelyWeb.Plugs.SsoOnlyLoginRedirect.safe_redirect_to(redirect_to) do
      nil -> conn
      path -> put_session(conn, :oauth_redirect_to, path)
    end
  end

  defp maybe_store_invite_token(conn, nil), do: conn
  defp maybe_store_invite_token(conn, ""), do: conn

  defp maybe_store_invite_token(conn, invite_token),
    do: put_session(conn, :oauth_invite_token, invite_token)

  defp maybe_handle_invite(conn, _account, nil, params), do: {params, conn}

  defp maybe_handle_invite(conn, account, invite_token, params) do
    case InviteLinks.join_company_via_invite_link(account, invite_token) do
      {:ok, person} ->
        company = Companies.get_company!(person.company_id)
        path = Paths.home_path(company)
        {Map.put(params, "redirect_to", path), conn}

      {:error, %LimitError{}} ->
        {Map.put(params, "redirect_to", Paths.invite_join_full_path(invite_token)), conn}

      {:error, _reason} ->
        {params, conn}
    end
  end

  defp normalize_invite_token(nil), do: nil
  defp normalize_invite_token(""), do: nil
  defp normalize_invite_token(token), do: token

  if Application.compile_env(:operately, :test_routes) do
    def test_oidc(conn, params) do
      verify_application_env()

      identity = %Oidc.Identity{
        issuer: params["iss"],
        subject: params["sub"],
        email: params["email"],
        email_verified: params["email_verified"] in [true, "true"],
        name: params["name"],
        picture: params["picture"],
        id_token: params["id_token"]
      }

      handle_oidc_identity(conn, identity, params)
    end

    def test_google(conn, params) do
      verify_application_env()

      # Only the Google identity is mocked. Use the production callback for approval.
      info =
        cond do
          params["account_id"] ->
            account = People.get_account!(params["account_id"])
            %{email: account.email, name: account.full_name, image: default_google_avatar()}

          params["email"] ->
            %{email: params["email"], name: params["name"] || params["email"], image: params["image"] || default_google_avatar()}

          true ->
            raise "Missing account identifier"
        end

      conn
      |> assign(:ueberauth_auth, %{info: info})
      |> callback(Map.put(params, "provider", "google"))
    end

    defp verify_application_env() do
      if Application.get_env(:operately, :app_env) != :test do
        raise "You are trying to use the test Google auth route in a non-test environment."
      end
    end

    defp default_google_avatar() do
      "https://example.com/test-google-avatar.png"
    end
  end
end
