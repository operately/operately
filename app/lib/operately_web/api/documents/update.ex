defmodule OperatelyWeb.Api.Documents.Update do
  @moduledoc """
  Updates a document.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  alias Operately.ResourceHubs.{Document, Permissions}
  alias Operately.Operations.ResourceHubDocumentEditing

  inputs do
    field :document_id, :id, null: false
    field :name, :string, null: false
    field :content, :json, null: false
    field? :expected_version, :integer, null: true
    field? :send_notifications_to_everyone, :boolean, null: true
    field? :subscriber_ids, list_of(:id), null: true
    field? :edit_notification_recipient_ids, list_of(:id), null: true
  end

  outputs do
    field? :document, :resource_hub_document, null: true
  end

  def call(conn, inputs, opts \\ []) do
    Action.new()
    |> run(:me, fn -> find_me(conn) end)
    |> run(:attrs, fn -> parse_attrs(inputs, conn.body_params, opts) end)
    |> run(:document, fn ctx -> find_document(ctx.me, ctx.attrs) end)
    |> run(:permissions, fn ctx -> Permissions.check(ctx.document.request_info.access_level, :can_edit_document, company_read_only: company_read_only(conn)) end)
    |> run(:operation, fn ctx -> ResourceHubDocumentEditing.run(ctx.me, ctx.document, ctx.attrs) end)
    |> run(:serialized, fn ctx -> {:ok, %{document: Serializer.serialize(ctx.operation)}} end)
    |> respond()
  end

  defp respond(result) do
    case result do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :attrs, _} -> {:error, :bad_request}
      {:error, :document, _} -> {:error, :not_found}
      {:error, :permissions, _} -> {:error, :forbidden}
      {:error, :operation, %{error: :version_conflict}} ->
        {:error, :bad_request, gettext("A newer version of this document exists"), %{reason: "version_conflict"}}
      {:error, :operation, %{error: :not_found}} -> {:error, :not_found}
      {:error, :operation, _} -> {:error, :internal_server_error}
      _ -> {:error, :internal_server_error}
    end
  end

  defp parse_attrs(inputs, body_params, opts) do
    subscriber_ids = optional_list(inputs, body_params, :subscriber_ids)

    subscription_attrs =
      if is_nil(inputs[:send_notifications_to_everyone]) and is_nil(subscriber_ids) do
        %{send_to_everyone: nil, subscriber_ids: nil}
      else
        %{
          send_to_everyone: inputs[:send_notifications_to_everyone] || false,
          subscriber_ids: subscriber_ids || []
        }
      end

    recipient_ids = optional_list(inputs, body_params, :edit_notification_recipient_ids)

    attrs =
      inputs
      |> Map.merge(subscription_attrs)
      |> Map.put(:edit_notification_recipients, recipient_ids || :all_subscribers)
      |> Map.put(:draft_subscriptions_only, Keyword.get(opts, :draft_subscriptions_only, false))

    {:ok, attrs}
  end

  defp optional_list(inputs, body_params, key) do
    # TurboConnect decodes explicit null as [], so check the raw request to treat null as omitted.
    # For edit notifications, null and omission mean all eligible subscribers. [] means no one.
    case Map.get(body_params, Atom.to_string(key), :omitted) do
      nil -> nil
      _ -> inputs[key]
    end
  end

  defp find_document(me, inputs) do
    Document.get(me, id: inputs.document_id, opts: [
      preload: [:node, :resource_hub],
    ])
  end
end
