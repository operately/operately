defmodule Operately.Notifications.EmailWorker do
  require Logger
  use Oban.Worker

  alias Operately.Notifications.EmailDelivery
  alias Operately.Notifications.Notification
  alias Operately.People.Person
  alias Operately.Repo

  def perform(job) do
    with %Notification{} = notification <- Repo.get(Notification, job.args["notification_id"]),
         {:ok, _result} <- deliver(notification) do
      :ok
    else
      nil -> :ok
      {:error, reason} -> {:error, reason}
    end
  rescue
    e ->
      Logger.error("Failed to send email")
      Logger.error(Exception.format(:error, e, __STACKTRACE__))
      {:error, e}
  end

  def deliver(notification) do
    person = Operately.People.get_person!(notification.person_id)

    with true <- Person.active?(person) and person.account_id != nil,
         %Operately.Activities.Activity{} = activity <- Operately.Activities.get_activity(notification.activity_id) do
      module = email_module(activity)

      Operately.I18n.EffectiveLanguage.with_locale(person, fn ->
        with {:ok, _result} <- deliver_email(module, person, activity),
             {:ok, _notification} <- EmailDelivery.mark_sent(notification) do
          {:ok, :sent}
        else
          :skip -> {:ok, :skipped}
          {:error, reason} -> {:error, reason}
        end
      end)
    else
      _ -> {:ok, :skipped}
    end
  end

  defp email_module(activity) do
    String.to_existing_atom("Elixir.OperatelyEmail.Emails.#{Macro.camelize(activity.action)}Email")
  end

  defp deliver_email(module, person, activity) do
    case apply(module, :send, [person, activity]) do
      :skip -> :skip
      {:error, reason} -> {:error, reason}
      result -> {:ok, result}
    end
  end
end
