defmodule Operately.Repo.Migrations.PreservePeopleOnInvitationCancellation do
  use Ecto.Migration

  def change do
    alter table(:invite_links) do
      add :preserve_person, :boolean, null: false, default: false
    end
  end
end
