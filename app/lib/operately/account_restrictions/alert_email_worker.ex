defmodule Operately.AccountRestrictions.AlertEmailWorker do
  use Oban.Worker, queue: :mailer

  import Ecto.Query
  require Logger

  alias Operately.AccountRestrictions.{Event, Incident}
  alias Operately.{Repo, SystemSettings}
  alias OperatelyEmail.Emails.SecurityAlertEmail
  alias OperatelyEmail.Mailers.BaseMailer

  # Enqueue only after the decision commits. Each address gets its own retry cycle.
  def enqueue(event, previous) do
    if notify?(event, previous) do
      recipients = SystemSettings.security_alert_recipients()

      if recipients != [] do
        recipients
        |> Enum.map(&new(%{event_id: event.id, recipient: &1}))
        |> Oban.insert_all()
      end
    end

    :ok
  rescue
    error -> Logger.warning("Could not queue security alert for event #{event.id} (#{inspect(error.__struct__)})")
  catch
    :exit, _ -> Logger.warning("Could not queue security alert for event #{event.id}")
  end

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"event_id" => id, "recipient" => recipient}}) do
    if recipient in SystemSettings.security_alert_recipients() and BaseMailer.email_delivery_configured?() do
      event = Repo.get!(Event, id)

      case SecurityAlertEmail.send(recipient, event) do
        {:ok, _} -> :ok
        {:error, _} -> {:error, :delivery_failed}
      end
    else
      :ok
    end
  end

  defp notify?(%Event{kind: kind}, _) when kind in [:restore, :dismiss], do: false

  # A flag has no active restriction. Other instances may record the same
  # flag in this incident, but only the first one needs an email.
  defp notify?(%Event{kind: :admin_denied, action: :none} = event, _) do
    first = from e in Event, where: e.incident_id == ^event.incident_id and e.kind == :admin_denied, order_by: [e.occurred_at, e.id], limit: 1, select: e.id
    Repo.one(first) == event.id
  end

  defp notify?(event, nil), do: event.action in [:suspended, :pending_review, :banned]
  defp notify?(event, previous), do: Incident.severity(event.action) > Incident.severity(previous.action)
end
