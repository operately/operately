defmodule Operately.Repo.Migrations.CreateAccountRestrictions do
  use Ecto.Migration

  def change do
    create table(:account_restriction_incidents, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :account_id, references(:accounts, type: :binary_id), null: false
      add :source, :string, null: false
      add :status, :string, null: false
      add :action, :integer, null: false
      add :opened_at, :utc_datetime_usec, null: false
      add :expires_at, :utc_datetime_usec
      add :released_at, :utc_datetime_usec
    end

    create index(:account_restriction_incidents, [:account_id, :opened_at])

    create table(:account_restriction_events, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :account_id, references(:accounts, type: :binary_id), null: false
      add :incident_id, references(:account_restriction_incidents, type: :binary_id), null: false
      add :actor_id, references(:accounts, type: :binary_id)
      add :signal_id, :binary_id
      add :kind, :string, null: false
      add :count, :integer
      add :reason, :text
      add :occurred_at, :utc_datetime_usec, null: false
      add :action, :integer, null: false
      add :expires_at, :utc_datetime_usec
    end

    create unique_index(:account_restriction_events, [:account_id, :signal_id])
    create index(:account_restriction_events, [:incident_id, :occurred_at])
  end
end
