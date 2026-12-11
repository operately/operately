defmodule Operately.Repo.Migrations.AddProfilePoliciesToCompanies do
  use Ecto.Migration

  def change do
    alter table(:companies) do
      add :require_manager, :boolean, default: false, null: false
      add :require_profile_picture, :boolean, default: false, null: false
      add :top_level_member_ids, {:array, :uuid}, default: [], null: false
    end
  end
end
