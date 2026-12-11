defmodule Operately.Repo.Migrations.ConsolidateDiscussionEditingActivities do
  use Ecto.Migration

  def up do
    Operately.Data.Change136ConsolidateDiscussionEditingActivities.run()
  end
end
