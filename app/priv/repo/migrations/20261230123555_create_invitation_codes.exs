defmodule Operately.Repo.Migrations.CreateInvitationCodes do
  use Ecto.Migration

  def change do
    create table(:invitation_codes, primary_key: false) do
      add :id, :binary_id, primary_key: true
      # Keep the send limit in effect even if an invitation is canceled.
      add :invite_link_id, references(:invite_links, type: :binary_id, on_delete: :nilify_all)
      add :recipient_hash, :binary, null: false
      add :token_hash, :binary, null: false
      add :code_hash, :binary
      add :sent_at, :utc_datetime, null: false
      add :expires_at, :utc_datetime, null: false
      add :attempts, :integer, null: false, default: 0
    end

    create index(:invitation_codes, [:recipient_hash, :sent_at])
    create unique_index(:invitation_codes, [:invite_link_id], where: "code_hash IS NOT NULL")
  end
end
