defmodule Operately.Data.Change136ConsolidateDiscussionEditingActivities do
  import Ecto.Query

  alias Operately.Repo

  def run do
    from(a in "activities", where: a.action == "goal_discussion_editing")
    |> Repo.update_all(set: [action: "discussion_editing"])

    :ok
  end
end
