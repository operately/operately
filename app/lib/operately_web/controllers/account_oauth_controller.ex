defmodule OperatelyWeb.AccountOauthController do
  use Gettext, backend: OperatelyWeb.Gettext
  use OperatelyWeb, :controller
  require Logger

  alias Operately.Billing.EnforceLimits.LimitError
  alias Operately.People
  alias Operately.People.CliAuthSession
  alias Operately.InviteLinks
  alias Operately.Companies
  alias OperatelyWeb.AccountAuth
  alias OperatelyWeb.Paths

  plug :store_redirect_in_state when action == :request
  plug Ueberauth

  @cli_auth_session_key :oauth_cli_auth_session_id

  @doc """
  Stores the redirect_to parameter in the session before initiating OAuth flow.
  This ensures we can redirect the user to the correct page after authentication.
  """
  def store_redirect_in_state(conn, _opts) do
    conn
    |> put_session(:analytics_context, OperatelyWeb.Analytics.context(conn))
    |> maybe_store_redirect(conn.params["redirect_to"])
    |> maybe_store_invite_token(conn.params["invite_token"])
  end

  @doc """
  Handles the callback from Google OAuth authentication.

  After successful authentication:
  1. Retrieves the redirect_to parameter from the session
  2. Creates or fetches the user account
  3. Logs in the user and redirects them to the appropriate page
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

    case People.find_or_create_account_with_source(account_attrs) do
      {:ok, account, account_source} ->
        {conn, cli_auth_session_id} = get_and_clear_cli_auth_session_id(conn, params)

        if cli_auth_session_id do
          Operately.Analytics.on_login(account, account_attrs.analytics_context)
          complete_cli_auth_without_browser_login(conn, account, invite_token, cli_auth_session_id, redirect_params, account_source)
        else
          {redirect_params, conn} = maybe_handle_invite(conn, account, invite_token, redirect_params)

          params = Map.put(redirect_params, "remember_me", "true")
          AccountAuth.log_in_account(conn, account, params, account_attrs.analytics_context)
        end

      e ->
        Logger.error("Failed to fetch or create account: #{inspect(e)}")
        conn |> redirect(to: "/")
    end
  end

  def callback(conn, _params) do
    conn
    |> put_flash(:error, gettext("Authentication failed"))
    |> redirect(to: "/")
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

  defp get_and_clear_cli_auth_session_id(conn, params) do
    cli_auth_session_id = params["cli_auth_session_id"] || get_session(conn, @cli_auth_session_key)
    conn = delete_session(conn, @cli_auth_session_key)

    {conn, cli_auth_session_id}
  end

  defp maybe_store_redirect(conn, nil), do: conn
  defp maybe_store_redirect(conn, ""), do: conn

  defp maybe_store_redirect(conn, redirect_to),
    do: put_session(conn, :oauth_redirect_to, redirect_to)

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

  defp maybe_complete_cli_auth(nil, _account, _account_source), do: :ok

  defp maybe_complete_cli_auth(cli_auth_session_id, account, account_source) do
    case CliAuthSession.get_by_id(cli_auth_session_id) do
      nil ->
        :ok

      session ->
        case CliAuthSession.complete_google_auth(session, account, account_source) do
          {:ok, _session} -> :ok
          {:error, _reason} -> :ok
        end
    end
  end

  defp complete_cli_auth_without_browser_login(conn, account, invite_token, cli_auth_session_id, redirect_params, account_source) do
    maybe_join_via_invite(account, invite_token)
    {:ok, account} = People.mark_account_first_login(account)
    maybe_complete_cli_auth(cli_auth_session_id, account, account_source)

    redirect_to = redirect_params["redirect_to"] || Paths.cli_login_success_path(cli_auth_session_id)
    redirect(conn, to: redirect_to)
  end

  defp maybe_join_via_invite(_account, nil), do: :ok

  defp maybe_join_via_invite(account, invite_token) do
    case InviteLinks.join_company_via_invite_link(account, invite_token) do
      {:ok, _person} -> :ok
      {:error, _reason} -> :ok
    end
  end

  defp normalize_invite_token(nil), do: nil
  defp normalize_invite_token(""), do: nil
  defp normalize_invite_token(token), do: token

  if Application.compile_env(:operately, :test_routes) do
    def test_google(conn, params) do
      verify_application_env()

      # Test-only shortcut for Google OAuth. We still complete the real CLI auth session below.
      {account, account_source} =
        cond do
          params["account_id"] ->
            {People.get_account!(params["account_id"]), :existing}

          params["email"] ->
            attrs = %{
              email: params["email"],
              name: params["name"] || params["email"],
              image: params["image"] || default_google_avatar()
            }

            case People.find_or_create_account_with_source(attrs) do
              {:ok, account, account_source} -> {account, account_source}
              {:error, reason} -> raise "Failed to create account: #{inspect(reason)}"
            end

          true ->
            raise "Missing account identifier"
        end

      {conn, redirect_params} = get_and_clear_redirect_params(conn, params)
      {conn, invite_token} = get_and_clear_invite_token(conn, params)
      {conn, cli_auth_session_id} = get_and_clear_cli_auth_session_id(conn, params)

      if cli_auth_session_id do
        complete_cli_auth_without_browser_login(conn, account, invite_token, cli_auth_session_id, redirect_params, account_source)
      else
        {redirect_params, conn} = maybe_handle_invite(conn, account, invite_token, redirect_params)
        params = Map.put(redirect_params, "remember_me", "true")

        AccountAuth.log_in_account(conn, account, params)
      end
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
