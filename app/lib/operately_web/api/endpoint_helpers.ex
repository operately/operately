defmodule OperatelyWeb.Api.EndpointHelpers do
  # Keep runtime functions in Api.Helpers so changes to them do not recompile every endpoint.
  defmacro __using__(_) do
    quote do
      import OperatelyWeb.Api.Helpers
      import Ecto.Query, only: [from: 2]

      alias Operately.Repo
      alias OperatelyWeb.Api.Serializer
      alias OperatelyWeb.Api.Helpers.Inputs

      alias OperatelyWeb.Api.Action
      import OperatelyWeb.Api.Action, only: [run: 3]
    end
  end
end
