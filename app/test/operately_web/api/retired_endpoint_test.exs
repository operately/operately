defmodule OperatelyWeb.Api.RetiredEndpointTest do
  use ExUnit.Case, async: true

  defmodule Api do
    use TurboConnect.Api

    mutation(:old_action, OperatelyWeb.Api.RetiredEndpoint, catalog: :omit)
  end

  test "a retired route without a replacement accepts its old payload and points users to CLI help" do
    conn = Plug.Test.conn(:post, "/old_action", %{"filters" => %{"tags" => ["old"]}})
    response = Api.call(conn, Api.init([]))

    assert response.status == 410
    assert %{"error" => "Gone", "message" => message} = Jason.decode!(response.resp_body)
    assert message =~ "old_action"
    assert message =~ "op --help"
  end
end
