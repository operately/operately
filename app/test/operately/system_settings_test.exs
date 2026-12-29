defmodule Operately.SystemSettingsTest do
  use Operately.DataCase

  alias Operately.SystemSettings
  alias Operately.SystemSettings.Cache

  setup do
    Cache.clear()
    on_exit(fn -> Cache.clear() end)
    :ok
  end

  test "enabling security alerts requires a nonempty list of valid addresses" do
    for recipients <- [
          [],
          ["invalid"],
          ["mailto:team@example.org"],
          ["team@example.org/"],
          ["team@example.org:587"],
          ["team@-example.org"],
          ["a@example.org,b@example.org"],
          ["a@example.org\nBcc: b@example.org"]
        ] do
      assert {:error, changeset} = SystemSettings.upsert(%{security_alerts_enabled: true, security_alert_recipients: recipients})
      assert Keyword.has_key?(changeset.errors, :security_alert_recipients)
    end
  end

  test "disabling security alerts preserves the list independently of provider settings" do
    {:ok, _} = SystemSettings.upsert(%{security_alerts_enabled: true, security_alert_recipients: ["alerts@example.org"]})
    {:ok, _} = SystemSettings.upsert(%{email_config: %{notification_email: "sender@example.org"}})
    assert SystemSettings.security_alert_recipients() == ["alerts@example.org"]

    {:ok, _} = SystemSettings.upsert(%{security_alerts_enabled: false})
    assert SystemSettings.security_alert_recipients() == []
    assert SystemSettings.get!().security_alert_recipients == ["alerts@example.org"]
  end

  test "update_badge_enabled?/0 defaults to true when settings are missing" do
    assert SystemSettings.update_badge_enabled?()
  end

  test "update_badge_enabled?/0 reflects the stored value" do
    assert {:ok, _} = SystemSettings.upsert(%{update_badge_enabled: false})
    Cache.refresh()

    refute SystemSettings.update_badge_enabled?()

    assert {:ok, _} = SystemSettings.upsert(%{update_badge_enabled: true})
    Cache.refresh()

    assert SystemSettings.update_badge_enabled?()
  end
end
