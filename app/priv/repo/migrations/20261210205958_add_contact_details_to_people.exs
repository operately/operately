defmodule Operately.Repo.Migrations.AddContactDetailsToPeople do
  use Ecto.Migration

  def change do
    alter table(:people) do
      add :contact_methods, {:array, :jsonb}, null: false, default: []
      add :contact_details_revision, :integer, null: false, default: 0
    end
  end
end
