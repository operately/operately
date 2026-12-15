defmodule Operately.Repo.Migrations.UseMicrosecondTaskTimestamps do
  use Ecto.Migration

  def change do
    alter table(:tasks) do
      modify :inserted_at, :naive_datetime_usec, from: :naive_datetime
      modify :updated_at, :naive_datetime_usec, from: :naive_datetime
    end
  end
end
