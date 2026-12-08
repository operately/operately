defmodule Operately.Operations.ResourceHubFileCreating do
  alias Ecto.Multi
  alias Operately.Repo
  alias Operately.Activities
  alias Operately.Billing
  alias Operately.Blobs
  alias Operately.Companies
  alias Operately.ResourceHubs
  alias Operately.ResourceHubs.Parent
  alias Operately.ResourceHubs.{File, Node}
  alias Operately.Notifications.{SubscriptionList, Subscription}
  alias Operately.Search.ResourceHubIndex

  def run(author, hub, attrs) do
    company = Companies.get_company!(author.company_id)
    previous_storage_usage = Billing.company_storage_bytes(company)
    multi =
      Multi.new()
      |> ResourceHubs.lock_creation_destination(hub.id, attrs[:folder_id])
      |> validate_blobs(author, attrs.files)

    attrs.files
    |> Enum.with_index()
    |> Enum.reduce(multi, fn ({file, index}, multi) ->
      multi
      |> insert_subscriptions_list(index, attrs)
      |> insert_subscription(author, file, index, attrs)
      |> insert_node(hub, file, index, attrs)
      |> insert_file(author, file, index)
      |> update_subscriptions_list(index)
      |> update_blobs(file, index)
    end)
    |> parse_result(attrs.files)
    |> ResourceHubIndex.enqueue_resource(:search_files, :file, fn changes -> Enum.map(changes.result, & &1.id) end)
    |> insert_activity(author, hub)
    |> Repo.transaction()
    |> OperatelyWeb.Api.Subscriptions.ProjectUpdated.broadcast_result(hub.project_id)
    |> extract_result()
    |> maybe_enqueue_near_limit_warning(company, previous_storage_usage)
  end

  defp validate_blobs(multi, author, files) do
    blob_ids = Enum.flat_map(files, fn file -> [file.blob_id, file[:preview_blob_id]] end) |> Enum.reject(&is_nil/1)

    Multi.run(multi, :blobs, fn _, _ -> Blobs.lock_for_attachment(author, blob_ids) end)
  end

  defp extract_result({:error, :blobs, :not_found, _}), do: {:error, :not_found}
  defp extract_result({:error, _step, :invalid_upload, _}), do: {:error, :invalid_upload}
  defp extract_result({:error, _step, {:storage_error, _} = error, _}), do: {:error, error}
  defp extract_result(result), do: ResourceHubs.extract_created_resource(result, :result)

  defp insert_subscriptions_list(multi, index, attrs) do
    multi
    |> Multi.insert(subscriptions_list_name(index), SubscriptionList.changeset(%{
      send_to_everyone: attrs.send_to_everyone,
      parent_type: :resource_hub_file,
    }))
  end

  defp insert_subscription(multi, author, file, index, attrs) do
    mentioned = Operately.RichContent.find_mentioned_ids(file.description, :decode_ids)
    invited = [author.id | attrs.subscriber_ids]
    ids = Operately.Operations.Notifications.Subscription.categorize_ids(invited, mentioned)

    Enum.reduce(ids, multi, fn {id, type}, multi ->
      name = subscription_name(index, id)

      Multi.insert(multi, name, fn changes ->
        subscription_list = subscriptions_list_name(index)

        Subscription.changeset(%{
          subscription_list_id: changes[subscription_list].id,
          person_id: id,
          type: type,
        })
      end)
    end)
  end

  defp insert_node(multi, hub, _file, index, attrs) do
    Multi.insert(multi, node_name(index), Node.changeset(%{
      resource_hub_id: hub.id,
      parent_folder_id: attrs[:folder_id],
      type: :file,
    }))
  end

  defp insert_file(multi, author, file, index) do
    Multi.insert(multi, file_name(index), fn changes ->
      File.changeset(%{
        node_id: changes[node_name(index)].id,
        author_id: author.id,
        name: file.name,
        blob_id: file.blob_id,
        preview_blob_id: file[:preview_blob_id],
        description: file.description,
        subscription_list_id: changes[subscriptions_list_name(index)].id,
      })
    end)
  end

  defp update_subscriptions_list(multi, index) do
    name = subscriptions_list_updated_name(index)

    multi
    |> Multi.update(name, fn changes ->
      SubscriptionList.changeset(changes[subscriptions_list_name(index)], %{
        parent_id: changes[file_name(index)].id,
      })
    end)
  end

  defp update_blobs(multi, file, index) do
    multi
    |> Multi.run(blob_name(index), fn _, changes ->
      Blobs.finalize_upload(Map.fetch!(changes.blobs, Ecto.UUID.cast!(file.blob_id)))
    end)
    |> Multi.run(blob_preview_name(index), fn _, changes ->
      if file[:preview_blob_id] do
        Blobs.finalize_upload(Map.fetch!(changes.blobs, Ecto.UUID.cast!(file.preview_blob_id)))
      else
        {:ok, nil}
      end
    end)
  end

  defp insert_activity(multi, author, hub) do
    multi
    |> Activities.insert_sync(author.id, :resource_hub_file_created, fn changes ->
      %{
        resource_hub_id: hub.id,
        files: Enum.map(changes.result, fn file ->
          %{file_id: file.id, node_id: file.node.id}
        end)
      }
      |> Map.merge(Parent.parent_fields(hub))
    end)
  end

  defp parse_result(multi, files) do
    multi
    |> Multi.run(:result, fn _, changes ->
      count = length(files) - 1

      files = Enum.map(0..count, fn index ->
        node = changes[node_name(index)]
        file = changes[file_name(index)]

        Map.put(file, :node, node)
      end)

      {:ok, files}
    end)
  end

  defp maybe_enqueue_near_limit_warning({:ok, _files} = result, company, previous_storage_usage) do
    Billing.maybe_enqueue_near_limit_warning_email(company, :storage_bytes, previous_storage_usage,
      current_usage: Billing.company_storage_bytes(company)
    )

    result
  end

  defp maybe_enqueue_near_limit_warning(error, _company, _previous_storage_usage), do: error

  #
  # Names
  #

  defp subscriptions_list_name(index), do: "subscription_list_#{index}"
  defp subscriptions_list_updated_name(index), do: "subscription_list_updated_#{index}"
  defp subscription_name(index, person_id), do: "subscription_#{index}_#{person_id}"
  defp node_name(index), do: "node_#{index}"
  defp file_name(index), do: "file_#{index}"
  defp blob_name(index), do: "blob_#{index}"
  defp blob_preview_name(index), do: "blob_preview_#{index}"
end
