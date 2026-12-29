defmodule OperatelyWeb.Api.External do
  use TurboConnect.Api, default_source: :external, custom_request_pipeline: true

  defdelegate prepare_inputs(conn, inputs), to: OperatelyWeb.Api.RichContent.Preparation
  defdelegate prepare_response(conn, response), to: OperatelyWeb.Api.RichContent.Preparation

  plug(OperatelyWeb.Api.Plugs.RequireApiToken)
  plug(OperatelyWeb.Plugs.AccountAccess)
  plug(TurboConnect.Plugs.Match, __MODULE__)
  plug(TurboConnect.Plugs.ParseInputs)
  plug(OperatelyWeb.Plugs.SetLocale)
  plug(OperatelyWeb.Api.Plugs.EnforceTokenAccessMode)

  use_types(OperatelyWeb.Api.Types)
  use_types(OperatelyWeb.Api.Types.Scalars)

  import OperatelyWeb.Api

  external_endpoints()
end
