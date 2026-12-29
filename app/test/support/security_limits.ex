defmodule Operately.Support.SecurityLimits do
  alias Operately.SecurityLimits.Cache

  # Only for synchronous tests. Exercise a threshold with a handful of requests.
  def override(attrs) do
    previous = Cache.get()
    ExUnit.Callbacks.on_exit(fn -> :persistent_term.put(Cache, previous) end)
    :persistent_term.put(Cache, struct!(previous, attrs))
  end
end
