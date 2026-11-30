defmodule Operately.Repo.Migrations.MigratePublishedProjectDiscussions do
  use Ecto.Migration

  def up do
    # PostgreSQL checks this cascading foreign key for each thread the backfill deletes.
    create index(:activities, [:comment_thread_id], where: "comment_thread_id IS NOT NULL")
    flush()

    Operately.Data.Change124MigratePublishedProjectDiscussions.run()
  end
end
