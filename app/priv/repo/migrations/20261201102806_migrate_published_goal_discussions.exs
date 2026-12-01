defmodule Operately.Repo.Migrations.MigratePublishedGoalDiscussions do
  use Ecto.Migration

  def up do
    Operately.Data.Change125MigratePublishedGoalDiscussions.run()
  end
end
