defmodule OperatelyWeb.CliLoginController do
  use Gettext, backend: OperatelyWeb.Gettext
  use OperatelyWeb, :controller

  alias Operately.{InviteLinks, People}
  alias Operately.People.CliAuthSession
  alias OperatelyWeb.Paths

  @approval_key :cli_google_approval

  def show(conn, %{"id" => id} = params) do
    case CliAuthSession.get_by_id(id) do
      nil ->
        send_not_found(conn)

      session ->
        if CliAuthSession.pending_google?(session) do
          auth_url = build_google_auth_url(session.id, params)

          conn
          |> delete_session(@approval_key)
          |> put_session(:cli_login_request_id, session.id)
          |> redirect(to: auth_url)
        else
          redirect(conn, to: Paths.cli_login_success_path(session.id))
        end
    end
  end

  defp build_google_auth_url(id, params) do
    query =
      [
        {"redirect_to", Paths.cli_login_success_path(id)},
        {"invite_token", params["invite_token"]}
      ]
      |> maybe_add_test_google_params(params)
      |> Enum.reject(fn {_key, value} -> is_nil(value) or value == "" end)
      |> URI.encode_query()

    "#{auth_route(params)}?#{query}"
  end

  def request_approval(conn, id, attrs, invite_token) do
    session = CliAuthSession.get_by_id(id)
    account = People.get_account_by_email(attrs.email)

    with true <- CliAuthSession.pending_google?(session),
         :ok <- check_identity(account, attrs),
         false <- CliAuthSession.signup?(session) and not is_nil(account) do
      identity = Map.merge(attrs, %{account_id: account && account.id, credential_version: account && account.credential_version})
      approval = %{session_id: id, identity: identity, invite_token: invite_token, nonce: Ecto.UUID.generate()}

      conn
      |> put_session(@approval_key, approval)
      |> redirect(to: Paths.cli_login_approval_path(id))
    else
      false -> redirect(conn, to: Paths.cli_login_success_path(id))
      true -> fail_request(conn, session, CliAuthSession.existing_account_reason())
      {:error, :forbidden} -> fail_request(conn, session, "forbidden")
      {:error, {:rate_limited, _} = reason} -> OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)
    end
  end

  # A verified invitation can create an account even when public signup is off.
  defp check_identity(nil, %{invitation_proof: {:verified_google, _, nil}}), do: :ok
  defp check_identity(account, _), do: People.check_google_auth(account)

  def reject_invitation(conn, id) do
    session = CliAuthSession.get_by_id(id)
    if CliAuthSession.pending_google?(session), do: fail_request(conn, session, "invite_rejected"), else: redirect(conn, to: Paths.cli_login_success_path(id))
  end

  defp fail_request(conn, session, reason) do
    CliAuthSession.fail_google_auth(session, reason)
    conn |> delete_session(@approval_key) |> redirect(to: Paths.cli_login_success_path(session.id))
  end

  def approval(conn, %{"id" => id}) do
    with {:ok, session, approval} <- pending_approval(conn, id),
         {:ok, company} <- invited_company(session, approval.invite_token) do
      conn
      |> put_resp_header("cache-control", "no-store")
      |> put_view(OperatelyWeb.CliLoginHTML)
      |> render(:page,
        title: gettext("Authorize Operately CLI?"),
        body: gettext("The CLI can act on your behalf in any of your companies. Only authorize access if you started this request in your terminal."),
        approval: approval,
        invited_company: company
      )
    else
      {:error, :forbidden} -> send_resp(conn, 403, "")
      {:error, :unavailable} -> redirect(conn, to: Paths.cli_login_success_path(id))
      {:error, :invite_missing, session} -> fail_request(conn, session, "invite_rejected")
    end
  end

  def decide(conn, %{"id" => id} = params) do
    with {:ok, session, approval} <- pending_approval(conn, id),
         true <- params["nonce"] == approval.nonce,
         {:ok, _} <- decide_google_auth(session, approval, params["decision"]) do
      conn
      |> delete_session(@approval_key)
      |> redirect(to: Paths.cli_login_success_path(id))
    else
      {:error, :unavailable} -> redirect(conn, to: Paths.cli_login_success_path(id))
      {:error, {:rate_limited, _} = reason} -> OperatelyWeb.Plugs.AccountAccess.deny(conn, reason)
      _ -> send_resp(conn, 403, "")
    end
  end

  defp pending_approval(conn, id) do
    case get_session(conn, @approval_key) do
      %{session_id: ^id} = approval ->
        session = CliAuthSession.get_by_id(id)
        if CliAuthSession.pending_google?(session), do: {:ok, session, approval}, else: {:error, :unavailable}

      _ ->
        {:error, :forbidden}
    end
  end

  defp invited_company(_session, nil), do: {:ok, nil}

  defp invited_company(session, token) do
    case InviteLinks.get_invite_link_by_token(token) do
      {:ok, invite} -> {:ok, invite.company}
      {:error, :not_found} -> {:error, :invite_missing, session}
    end
  end

  defp decide_google_auth(session, _, "deny"), do: CliAuthSession.fail_google_auth(session, "denied")

  defp decide_google_auth(session, approval, "approve") do
    CliAuthSession.approve_google_auth(session, approval.identity, approval.invite_token)
  end

  defp decide_google_auth(_, _, _), do: {:error, :forbidden}

  def success(conn, %{"id" => id}) do
    case CliAuthSession.get_by_id(id) do
      nil ->
        send_not_found(conn)

      session ->
        conn
        |> put_view(OperatelyWeb.CliLoginHTML)
        |> render(:page, title: title(session), body: body(session), approval: false)
    end
  end

  defp title(session) do
    cond do
      CliAuthSession.expired?(session) -> gettext("Authentication Expired")
      session.status == :pending -> gettext("Authentication In Progress")
      CliAuthSession.no_companies?(session) -> gettext("No Companies Found")
      session.status == :failed -> gettext("Authentication Failed")
      true -> gettext("Authentication Complete")
    end
  end

  defp body(session) do
    cond do
      CliAuthSession.expired?(session) -> gettext("This authentication session has expired. Please return to the CLI and try again.")
      session.status == :pending -> gettext("Authentication is still in progress. Please complete the authentication in your browser.")
      CliAuthSession.no_companies?(session) -> gettext("Your account is not associated with any companies. Please contact your administrator.")
      session.status == :failed -> CliAuthSession.failure_message(session)
      true -> gettext("Authentication complete. Return to the CLI to finish the setup.")
    end
  end

  defp send_not_found(conn) do
    conn
    |> send_resp(404, gettext("Not Found"))
  end

  if Application.compile_env(:operately, :test_routes) do
    defp maybe_add_test_google_params(query, params) do
      if use_test_google_route?(params) do
        query ++
          [
            {"account_id", params["account_id"]},
            {"email", params["email"]},
            {"name", params["name"]},
            {"image", params["image"]}
          ]
      else
        query
      end
    end

    defp auth_route(params) do
      if use_test_google_route?(params), do: "/accounts/auth/test_google", else: "/accounts/auth/google"
    end

    defp use_test_google_route?(params) do
      present?(params["account_id"]) or present?(params["email"])
    end

    defp present?(nil), do: false
    defp present?(""), do: false
    defp present?(_), do: true
  else
    defp maybe_add_test_google_params(query, _params), do: query
    defp auth_route(_params), do: "/accounts/auth/google"
  end
end
