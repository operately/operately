defmodule Operately.SystemSettings.Settings do
  use Operately.Schema

  alias Operately.SystemSettings.EmailSecrets

  schema "system_settings" do
    field :key, :string
    embeds_one :email_config, Operately.SystemSettings.EmailConfig, on_replace: :update, source: :data
    field :email_secrets, Operately.SystemSettings.EncryptedEmailSecrets
    field :update_badge_enabled, :boolean, default: true
    field :security_alerts_enabled, :boolean, default: false
    field :security_alert_recipients, {:array, :string}, default: [], redact: true

    timestamps()
  end

  def changeset(settings, attrs) do
    settings
    |> cast(attrs, [:key, :email_secrets, :update_badge_enabled, :security_alerts_enabled, :security_alert_recipients])
    |> validate_security_alerts()
    |> cast_embed(:email_config)
    |> put_default_email_secrets()
    |> validate_required([:key])
    |> unique_constraint(:key)
  end

  defp validate_security_alerts(changeset) do
    changeset =
      changeset
      |> validate_required([:security_alerts_enabled, :security_alert_recipients])
      |> update_change(:security_alert_recipients, fn emails -> emails |> Enum.map(&Operately.People.Account.normalize_email/1) |> Enum.uniq() end)
      |> validate_change(:security_alert_recipients, fn field, emails ->
        if Enum.all?(emails, &valid_recipient?/1), do: [], else: [{field, "is invalid"}]
      end)

    if get_field(changeset, :security_alerts_enabled) && get_field(changeset, :security_alert_recipients) == [] do
      add_error(changeset, :security_alert_recipients, "can't be blank")
    else
      changeset
    end
  end

  defp valid_recipient?(email) do
    is_binary(email) and byte_size(email) <= 255 and Regex.match?(~r/\A[^\s@,;<>]+@[^\s@.,;<>]+(?:\.[^\s@.,;<>]+)+\z/u, email)
  end

  defp put_default_email_secrets(changeset) do
    case {get_change(changeset, :email_secrets), get_field(changeset, :email_secrets)} do
      {nil, nil} -> put_change(changeset, :email_secrets, %EmailSecrets{})
      _ -> changeset
    end
  end
end
