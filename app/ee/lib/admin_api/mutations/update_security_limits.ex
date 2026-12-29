defmodule OperatelyEE.AdminApi.Mutations.UpdateSecurityLimits do
  use TurboConnect.Mutation
  use Gettext, backend: OperatelyWeb.Gettext

  alias Operately.SecurityLimits
  alias OperatelyWeb.Api.Serializer

  inputs do
    field :expected_version, :integer, null: false
    field :requests_per_ip, :integer, null: false
    field :requests_per_account, :integer, null: false
    field :distinct_failures, :integer, null: false
    field :admin_denials, :integer, null: false
    field :internal_network_blocks, :integer, null: false
  end

  outputs do
    field :limits, :security_limits
  end

  def call(_conn, inputs) do
    case SecurityLimits.update(inputs.expected_version, Map.delete(inputs, :expected_version)) do
      {:ok, saved} -> {:ok, %{limits: Serializer.serialize(saved)}}
      {:error, :changed} -> {:error, :bad_request, gettext("The content has changed. Refresh and try again.")}
      {:error, _} -> {:error, :bad_request, gettext("Invalid settings")}
    end
  end
end
