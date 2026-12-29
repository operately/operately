defmodule OperatelyEE.AdminApi.Queries.GetSecurityLimits do
  use TurboConnect.Query

  alias Operately.SecurityLimits
  alias OperatelyWeb.Api.Serializer

  outputs do
    field :limits, :security_limits
  end

  def call(_conn, _inputs) do
    {:ok, %{limits: Serializer.serialize(SecurityLimits.get!())}}
  end
end
