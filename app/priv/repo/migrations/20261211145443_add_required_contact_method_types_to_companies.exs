defmodule Operately.Repo.Migrations.AddRequiredContactMethodTypesToCompanies do
  use Ecto.Migration

  def change do
    alter table(:companies) do
      add :required_contact_method_types, {:array, :string}, null: false, default: []
    end
  end
end
