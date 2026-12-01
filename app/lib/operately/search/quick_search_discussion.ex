defmodule Operately.Search.QuickSearchDiscussion do
  @moduledoc """
  A published discussion matched by its title in quick search.
  """

  @enforce_keys [:id, :title, :context]
  defstruct [:id, :title, :context, :project_id, :goal_id]
end
