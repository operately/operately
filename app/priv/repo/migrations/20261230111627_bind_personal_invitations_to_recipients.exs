defmodule Operately.Repo.Migrations.BindPersonalInvitationsToRecipients do
  use Ecto.Migration

  def change do
    alter table(:invite_links) do
      add :invited_email, :string
      # Keep the original identity even if the account is deleted.
      add :intended_account_id, :binary_id
    end

    create unique_index(:invite_links, [:company_id, :invited_email],
             name: :invite_links_pending_email_index,
             where: "type = 'personal' AND is_active AND invited_email IS NOT NULL"
           )
  end
end
