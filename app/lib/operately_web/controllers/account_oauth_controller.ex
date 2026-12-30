defmodule OperatelyWeb.AccountOauthController do
  use Gettext, backend: OperatelyWeb.Gettext
  use OperatelyWeb, :controller
  require Logger

  alias Operately.Billing.EnforceLimits.LimitError
  alias Operately.People
  alias Operately.InviteLinks
  alias Operately.Companies
  alias OperatelyWeb.AccountAuth
  alias OperatelyWeb.CliLoginController
  alias OperatelyWeb.Paths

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
    |> delete_session(:invitation_google)
    |> delete_session(:invitation_analytics)
    |> delete_session(:oauth_invite_token)
    |> put_session(:analytics_context, OperatelyWeb.Analytics.context(conn))
    |> maybe_store_redirect(conn.params["redirect_to"])
    |> maybe_store_invite_token(conn.params["invite_token"])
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

    case InviteLinks.get_personal_invite_link_by_token(invite_token) do
      {:ok, %{invited_email: email} = link} when is_binary(email) ->
        with {:ok, _} <- InviteLinks.validate_personal_invite_link(link),
             {:ok, proof} <- Operately.Operations.AcceptPersonalInvitation.google_proof(link, conn.assigns.ueberauth_auth) do
          if cli_auth_session_id do
            CliLoginController.request_approval(conn, cli_auth_session_id, Map.put(account_attrs, :invitation_proof, proof), invite_token)
          else
            OperatelyWeb.PersonalInvitationController.remember_google(conn, link, proof, account_attrs.analytics_context)
          end
        else
          _ when not is_nil(cli_auth_session_id) -> CliLoginController.reject_invitation(conn, cli_auth_session_id)
          _ -> OperatelyWeb.PersonalInvitationController.retry(conn, link.token)
        end

      _ when not is_nil(cli_auth_session_id) ->
        CliLoginController.request_approval(conn, cli_auth_session_id, account_attrs, invite_token)

      _ ->
        login(conn, account_attrs, invite_token, redirect_params)
    end
  end

  def callback(conn, _params) do
    # An older tab can fail while a newer request is pending. The next sign-in clears abandoned CLI state.
    authentication_failed(conn)
  end

  defp login(conn, account_attrs, invite_token, redirect_params) do
    case People.find_or_create_google_account(account_attrs) do
      {:ok, account, _source} ->
        {redirect_params, conn} = maybe_handle_invite(conn, account, invite_token, redirect_params)
        params = Map.put(redirect_params, "remember_me", "true")
        AccountAuth.log_in_account(conn, account, params, account_attrs.analytics_context)

      {:error, {:rate_limited, _} = reason} ->
        OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)

      {:error, :forbidden} ->
        authentication_failed(conn)

      error ->
        Logger.error("Failed to fetch or create account: #{inspect(error)}")
        redirect(conn, to: "/")
    end
  end

  defp authentication_failed(conn) do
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
    invite_token = get_session(conn, :oauth_invite_token) || params["invite_token"]
    conn = delete_session(conn, :oauth_invite_token)

    {conn, normalize_invite_token(invite_token)}
  end

  # A launch link alone must not replace the CLI request already in OAuth.
  defp start_cli_request(conn) do
    id = get_session(conn, :cli_login_request_id)
    conn = delete_session(conn, :cli_login_request_id)

    cond do
      id && conn.params["redirect_to"] == Paths.cli_login_success_path(id) ->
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

  defp normalize_invite_token(nil), do: nil
  defp normalize_invite_token(""), do: nil
  defp normalize_invite_token(token) when is_binary(token), do: token
  defp normalize_invite_token(_), do: nil

  if Application.compile_env(:operately, :test_routes) do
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
      |> assign(:ueberauth_auth, %Ueberauth.Auth{
        provider: :google,
        strategy: Ueberauth.Strategy.Google,
        info: struct(Ueberauth.Auth.Info, info),
        extra: %Ueberauth.Auth.Extra{raw_info: %{user: %{"email" => info.email, "email_verified" => true}}}
      })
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
