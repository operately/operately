defmodule Operately.SystemSettings do
  import Ecto.Query

  alias Operately.Repo
  alias Operately.SystemSettings.Cache
  alias Operately.SystemSettings.Settings

  @global_key "global"

  def global_key, do: @global_key

  def get do
    Repo.get_by(Settings, key: @global_key)
  end

  def get! do
    Repo.get_by!(Settings, key: @global_key)
  end

  def upsert(attrs \\ %{}) do
    attrs = Map.put_new(attrs, :key, @global_key)

    case get() do
      nil -> %Settings{} |> Settings.changeset(attrs) |> Repo.insert()
      settings -> settings |> Settings.changeset(attrs) |> Repo.update()
    end
  end

  def security_alert_settings do
    query = from s in Settings, where: s.key == @global_key, select: %{enabled: s.security_alerts_enabled, recipients: s.security_alert_recipients}
    Repo.one(query) || %{enabled: false, recipients: []}
  end

  # A form left open must not restore recipients another admin removed.
  def update_security_alert_settings(expected, attrs) do
    Repo.transact(fn ->
      settings = Repo.one(from s in Settings, where: s.key == @global_key, lock: "FOR UPDATE") || %Settings{key: @global_key}
      current = %{enabled: settings.security_alerts_enabled, recipients: settings.security_alert_recipients}

      if current == expected do
        settings |> Settings.changeset(attrs) |> Repo.insert_or_update()
      else
        {:error, :changed}
      end
    end)
  end

  # A queued alert must respect changes made on another instance.
  def security_alert_recipients do
    Repo.one(from s in Settings, where: s.key == @global_key and s.security_alerts_enabled, select: s.security_alert_recipients) || []
  end

  def update_badge_enabled? do
    try do
      case Cache.get() do
        %Settings{update_badge_enabled: false} -> false
        _ -> true
      end
    rescue
      _ -> true
    end
  end
end
