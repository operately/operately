defmodule Operately.Repo.Migrations.TrackInvitationDeliveryAndPasswordOnlyAccounts do
  use Ecto.Migration

  def change do
    alter table(:accounts) do
      add :password_only, :boolean, default: false, null: false
    end

    alter table(:invite_links) do
      add :delivery, :string
    end
  end
end
