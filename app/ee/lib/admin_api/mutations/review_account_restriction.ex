defmodule OperatelyEE.AdminApi.Mutations.ReviewAccountRestriction do
  use TurboConnect.Mutation
  use Gettext, backend: OperatelyWeb.Gettext

  alias Operately.AccountRestrictions
  alias Operately.People.Account

  inputs do
    field :account_id, :id, null: false
    field :action, :restriction_review, null: false
    field :version, :integer, null: false
    field :reason, :string, null: false
    field? :incident_id, :id, null: false
  end

  outputs do
    field :success, :boolean
  end

  def call(conn, inputs) do
    actor = conn.assigns.current_account

    with {:ok, account} <- Account.get(:system, id: inputs.account_id),
         true <- account.id != actor.id || {:error, :forbidden},
         {:ok, command} <- command(account, inputs),
         {:ok, _} <- AccountRestrictions.review(account, command, actor, inputs.reason, expected_version: inputs.version) do
      {:ok, %{success: true}}
    else
      {:error, reason} when reason in [:not_found, :forbidden] -> {:error, reason}
      {:error, :reason_required} -> {:error, :bad_request, gettext("Enter a reason.")}
      {:error, _} -> {:error, :bad_request, gettext("Account access changed. Review the latest history and try again.")}
    end
  end

  defp command(_, %{action: :suspend}), do: {:ok, :suspend}
  defp command(account, %{action: :restore}), do: {:ok, {:restore, AccountRestrictions.restore_snapshot(account)}}
  defp command(_, %{action: action, incident_id: id}) when action in [:confirm, :dismiss], do: {:ok, {action, id}}
  defp command(_, _), do: {:error, :bad_request}
end
