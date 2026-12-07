defmodule Operately.Support.ExternalApi.MutationSpec do
  @callback mutation_name() :: String.t()
  @callback expected_status() :: pos_integer()
  @callback setup(map()) :: map()
  @callback inputs(map()) :: map()
  @callback assert(any(), map()) :: any()

  @optional_callbacks [inputs: 1]

  defmacro __using__(_opts) do
    quote do
      @behaviour Operately.Support.ExternalApi.MutationSpec

      import ExUnit.Assertions

      @impl true
      def mutation_name do
        __MODULE__
        |> Module.split()
        |> List.last()
        |> Macro.underscore()
      end

      @impl true
      def expected_status, do: 200

      defoverridable mutation_name: 0, expected_status: 0
    end
  end
end
