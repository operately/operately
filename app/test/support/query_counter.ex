defmodule Operately.Support.QueryCounter do
  def count_selects(sources \\ :all, fun) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, metadata, _ ->
        if self() == caller and (sources == :all or metadata.source in sources) and String.starts_with?(metadata.query, "SELECT") do
          send(caller, {:repo_select, handler_id, metadata.source})
        end
      end,
      nil
    )

    try do
      result = fun.()
      {result, collect_selects(handler_id) |> Enum.frequencies()}
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_selects(handler_id) do
    receive do
      {:repo_select, ^handler_id, source} -> [source | collect_selects(handler_id)]
    after
      0 -> []
    end
  end
end
