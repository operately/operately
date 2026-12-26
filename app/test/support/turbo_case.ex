defmodule OperatelyWeb.TurboCase do
  @moduledoc """
  This module defines the setup for tests requiring
  access to the application's API layer.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import Plug.Conn
      import OperatelyWeb.TurboCase.Helpers
      import Operately.Support.Tabletest

      alias OperatelyWeb.Api.Serializer
      alias OperatelyWeb.Paths
      alias Operately.Repo
      alias Operately.Support.Factory

      setup tags do
        Operately.DataCase.setup_sandbox(tags)

        conn =
          Phoenix.ConnTest.build_conn()
          |> Plug.Conn.put_req_header("content-type", "application/json")

        {:ok, conn: conn}
      end
    end
  end
end
