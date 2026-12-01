defmodule Operately.Operations.NotificationsUnsubscribing do
  alias Operately.{Messages, Repo}
  alias Operately.Notifications.Subscription

  def run(person_id, subscription_list_id) do
    case Repo.get_by(Subscription, person_id: person_id, subscription_list_id: subscription_list_id) do
      nil -> opt_out_of_discussion(person_id, subscription_list_id)
      subscription -> subscription |> Subscription.changeset(%{canceled: true}) |> Repo.update()
    end
  end

  defp opt_out_of_discussion(person_id, list_id) do
    case Messages.get_discussion(person_id, subscription_list_id: list_id, opts: [preload: :subscription_list]) do
      {:ok, %{subscription_list: %{send_to_everyone: true}}} ->
        Subscription.changeset(%{person_id: person_id, subscription_list_id: list_id, type: :joined, canceled: true})
        |> Repo.insert(on_conflict: {:replace, [:canceled, :updated_at]}, conflict_target: [:subscription_list_id, :person_id])

      _ ->
        {:error, :not_found}
    end
  end
end
