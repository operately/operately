defmodule OperatelyWeb.McpOAuthController do
  use Gettext, backend: OperatelyWeb.Gettext
  use OperatelyWeb, :controller

  alias Operately.Mcp
  alias Operately.Mcp.Observability
  alias OperatelyWeb.Paths

  @validated_client_salt "mcp-validated-client"

  plug OperatelyWeb.Mcp.Plugs.RateLimitOAuth, :oauth_authorize when action in [:authorize, :submit_authorization]
  plug OperatelyWeb.Mcp.Plugs.RateLimitOAuth, :oauth_token when action in [:token]
  plug OperatelyWeb.Mcp.Plugs.RateLimitOAuth, :oauth_register when action in [:register]

  def authorize(conn, params) do
    with {:ok, account} <- require_account(conn),
         {:ok, request} <- Mcp.authorize_client_request(params) do
      companies = Mcp.eligible_companies(account)

      case companies do
        [] ->
          render_error(conn, 403, gettext("No Companies Found"), gettext("Your account is not associated with any active companies."))

        [company] ->
          render_consent(conn, request, company)

        companies ->
          render_company_picker(conn, request, companies)
      end
    else
      {:redirect, conn} -> conn
      {:error, reason} -> render_authorization_error(conn, reason)
    end
  end

  def submit_authorization(conn, params) do
    with {:ok, account} <- require_account(conn),
         {:ok, request} <- Mcp.authorize_client_request(params) do
      companies = Mcp.eligible_companies(account)

      case params["decision"] do
        "select_company" ->
          with {:ok, company} <- selected_company(companies, params) do
            render_consent(conn, request, company)
          else
            {:error, _} -> render_authorization_error(conn, :invalid_request)
          end

        "approve" ->
          with {:ok, company} <- selected_company(companies, params),
               {:ok, scopes} <- Mcp.grant_scopes(request.scopes, params["access_level"]),
               request = %{request | scopes: scopes, scope_string: Mcp.scopes_to_string(scopes)},
               {:ok, grant} <- Mcp.upsert_grant(account, company, request),
               {:ok, _code, raw_code} <- Mcp.issue_authorization_code(grant, request) do
            redirect(conn, external: append_query_params(request.redirect_uri, %{"code" => raw_code, "state" => request.state}))
          else
            {:error, reason} -> render_authorization_error(conn, reason)
          end

        "deny" ->
          redirect_oauth_error(conn, request.redirect_uri, "access_denied", request.state)

        _ ->
          render_authorization_error(conn, :invalid_request)
      end
    else
      {:redirect, conn} -> conn
      {:error, reason} -> render_authorization_error(conn, reason)
    end
  end

  def token(conn, params) do
    conn =
      conn
      |> put_resp_header("cache-control", "no-store")
      |> put_resp_header("pragma", "no-cache")

    case params["grant_type"] do
      "authorization_code" ->
        case Mcp.exchange_authorization_code(params) do
          {:ok, response} -> json(conn, oauth_token_response(response))
          {:error, reason} -> oauth_json_error(conn, reason)
        end

      "refresh_token" ->
        case Mcp.refresh_access_token(params) do
          {:ok, response} -> json(conn, oauth_token_response(response))
          {:error, reason} -> oauth_json_error(conn, reason)
        end

      _ ->
        oauth_json_error(conn, :unsupported_grant_type)
    end
  end

  def register(conn, params) do
    conn =
      conn
      |> put_resp_header("cache-control", "no-store")
      |> put_resp_header("pragma", "no-cache")

    case Mcp.register_oauth_client(params) do
      {:ok, response} ->
        conn
        |> put_status(201)
        |> json(response)

      {:error, reason} ->
        Observability.oauth_register(%{result: reason})
        registration_json_error(conn, reason)
    end
  end

  defp oauth_token_response(response) do
    %{
      access_token: response.access_token,
      refresh_token: response.refresh_token,
      token_type: response.token_type,
      expires_in: response.expires_in,
      scope: response.scope
    }
  end

  defp require_account(conn) do
    case conn.assigns[:current_account] do
      nil ->
        encoded_path = URI.encode_www_form(current_path(conn))
        {:redirect, redirect(conn, to: Paths.login_path() <> "?redirect_to=" <> encoded_path)}

      account ->
        {:ok, account}
    end
  end

  defp selected_company([company], _params), do: {:ok, company}

  defp selected_company(companies, params) do
    company_id = params["selected_company_id"]

    Enum.find(companies, &(&1.id == company_id))
    |> case do
      nil -> {:error, :invalid_request}
      company -> {:ok, company}
    end
  end

  defp append_query_params(uri, params) do
    uri = URI.parse(uri)
    existing_params = if uri.query, do: URI.decode_query(uri.query), else: %{}

    query =
      existing_params
      |> Map.merge(Enum.reject(params, fn {_key, value} -> is_nil(value) end) |> Map.new())
      |> URI.encode_query()

    %{uri | query: query}
    |> URI.to_string()
  end

  defp redirect_oauth_error(conn, redirect_uri, error, state) do
    redirect(conn, external: append_query_params(redirect_uri, %{"error" => error, "state" => state}))
  end

  defp render_company_picker(conn, request, companies) do
    conn
    |> put_view(OperatelyWeb.McpOAuthHTML)
    |> render(:company_picker,
      title: gettext("Choose a Company"),
      request: request,
      companies: companies,
      hidden_fields: hidden_fields(conn, request)
    )
  end

  defp render_consent(conn, request, company) do
    person = Operately.People.get_person!(conn.assigns.current_account, company)
    conn = conn |> assign(:current_person, person) |> assign(:current_company, company) |> OperatelyWeb.Plugs.SetLocale.call([])

    conn
    |> put_view(OperatelyWeb.McpOAuthHTML)
    |> render(:consent,
      title: gettext("Authorize MCP Client"),
      request: request,
      company: company,
      hidden_fields: Map.put(hidden_fields(conn, request), "selected_company_id", company.id),
      client_host: client_host(request),
      redirect_host: redirect_host(request.redirect_uri)
    )
  end

  defp render_authorization_error(conn, {:rate_limited, _} = reason), do: OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)

  # Anyone can send a signed-in user an authorization link. Only a CSRF-protected
  # submission with a client ID we did not put in the form is attributable.
  defp render_authorization_error(conn, :internal_network_blocked) do
    if conn.method == "POST" and not validated_client?(conn) do
      OperatelyWeb.Plugs.ApiFailures.internal_network_blocked(conn.assigns.current_account)
    end

    render_authorization_error(conn, :invalid_client)
  end

  defp render_authorization_error(conn, reason) do
    Observability.oauth_authorize(%{
      result: reason,
      client_id: conn.params["client_id"]
    })

    case reason do
      :forbidden -> render_error(conn, 403, gettext("Authorization Error"), gettext("You don't have permission to perform this action"))
      :invalid_grant -> render_error(conn, 400, gettext("Authorization Error"), gettext("The supplied authorization grant is invalid, expired, or has already been used."))
      :invalid_redirect_uri -> render_error(conn, 400, gettext("Invalid Redirect URI"), gettext("The requested redirect URI is not registered for this client."))
      :invalid_target_resource -> render_error(conn, 400, gettext("Invalid Resource"), gettext("The authorization request must target this server's canonical MCP endpoint."))
      :invalid_scope -> render_error(conn, 400, gettext("Invalid Scope"), gettext("The authorization request contains an unsupported scope."))
      :missing_code_challenge -> render_error(conn, 400, gettext("Missing PKCE Challenge"), gettext("This authorization request must include a PKCE code challenge."))
      :unsupported_code_challenge_method -> render_error(conn, 400, gettext("Unsupported PKCE Method"), gettext("Only the S256 PKCE challenge method is supported."))
      :unsupported_client_authentication -> render_error(conn, 400, gettext("Unsupported Client Authentication"), gettext("Only public OAuth clients using token_endpoint_auth_method=none are supported."))
      :invalid_client -> render_error(conn, 400, gettext("Invalid Client"), gettext("The OAuth client is not registered for this Operately MCP server."))
      :invalid_request -> render_error(conn, 400, gettext("Invalid Request"), gettext("The authorization request is missing required parameters or contains invalid values."))
      _ -> render_error(conn, 500, gettext("Authorization Error"), gettext("Operately couldn't complete this authorization request."))
    end
  end

  defp render_error(conn, status, title, message) do
    conn
    |> put_status(status)
    |> put_view(OperatelyWeb.McpOAuthHTML)
    |> render(:error, title: title, message: message)
  end

  defp oauth_json_error(conn, {:rate_limited, seconds}), do: OperatelyWeb.Mcp.Plugs.RateLimitOAuth.deny(conn, :oauth_token, seconds)

  defp oauth_json_error(conn, reason) do
    {status, error, description} =
      case reason do
        :invalid_client -> {401, "invalid_client", gettext("The client could not be authenticated.")}
        :invalid_target_resource -> {400, "invalid_target_resource", gettext("The requested resource does not match this MCP server.")}
        :invalid_grant -> {400, "invalid_grant", gettext("The supplied authorization grant is invalid, expired, or has already been used.")}
        :unsupported_grant_type -> {400, "unsupported_grant_type", gettext("The token endpoint only supports authorization_code and refresh_token grants.")}
        :invalid_request -> {400, "invalid_request", gettext("The token request is missing required parameters or contains invalid values.")}
        _ -> {400, "invalid_request", gettext("The token request could not be completed.")}
      end

    Observability.oauth_token(%{
      result: reason,
      client_id: conn.params["client_id"],
      grant_type: conn.params["grant_type"]
    })

    conn
    |> put_status(status)
    |> json(%{error: error, error_description: description})
  end

  defp registration_json_error(conn, reason) do
    {status, error, description} =
      case reason do
        :invalid_redirect_uri ->
          {400, "invalid_redirect_uri", gettext("One or more redirect URIs are not allowed for this MCP server.")}

        :unsupported_client_authentication ->
          {400, "invalid_client_metadata", gettext("Only public OAuth clients using token_endpoint_auth_method=none are supported.")}

        :invalid_client_metadata ->
          {400, "invalid_client_metadata", gettext("The client registration request is missing required fields or contains invalid values.")}

        _ ->
          {400, "invalid_client_metadata", gettext("The client registration request could not be completed.")}
      end

    conn
    |> put_status(status)
    |> json(%{error: error, error_description: description})
  end

  # DNS can change between rendering the form and revalidating its client.
  # The form can outlive the default token expiry. This proof only affects
  # attribution and never authorizes a fetch or grants access.
  defp validated_client?(conn) do
    token = conn.params["validated_client"]
    client = {conn.assigns.current_account.id, conn.params["client_id"]}
    is_binary(token) and Phoenix.Token.verify(conn, @validated_client_salt, token, max_age: :infinity) == {:ok, client}
  end

  defp hidden_fields(conn, request) do
    %{
      "validated_client" => Phoenix.Token.sign(conn, @validated_client_salt, {conn.assigns.current_account.id, request.client_id}),
      "client_id" => request.client_id,
      "redirect_uri" => request.redirect_uri,
      "resource" => request.resource,
      "scope" => request.scope_string,
      "state" => request.state,
      "code_challenge" => request.code_challenge,
      "code_challenge_method" => request.code_challenge_method
    }
  end

  defp client_host(request) do
    case URI.parse(request.client.client_id) do
      %URI{host: host} when is_binary(host) and host != "" -> host
      _ -> request.client.client_id
    end
  end

  defp redirect_host(redirect_uri) do
    case URI.parse(redirect_uri) do
      %URI{host: host} when is_binary(host) and host != "" -> host
      _ -> redirect_uri
    end
  end
end
