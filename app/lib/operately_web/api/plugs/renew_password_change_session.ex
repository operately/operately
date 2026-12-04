defmodule OperatelyWeb.Api.Plugs.RenewPasswordChangeSession do
  alias Operately.People.Account
  alias OperatelyWeb.AccountAuth

  def init(opts), do: opts

  def call(%{assigns: %{turbo_req_type: :mutation, turbo_req_name: "change_password", current_account: %Account{} = account}} = conn, _opts) do
    AccountAuth.renew_session_on_password_change(conn, account)
  end

  def call(conn, _opts), do: conn
end
