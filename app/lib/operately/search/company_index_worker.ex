defmodule Operately.Search.CompanyIndexWorker do
  @moduledoc """
  Indexes one imported company's current search sources in bounded batches.

  The cursor and next job commit with each batch, so a failed batch can be
  retried without skipping source records.
  """

  use Oban.Worker,
    queue: :search_maintenance,
    max_attempts: 5,
    unique: [period: :infinity, fields: [:worker, :args], states: [:available, :scheduled, :executing, :retryable]]

  import Ecto.Query

  alias Operately.Repo
  alias Operately.Search.CompanyQuery.{CoreWorkItems, ResourceHubItems}
  alias Operately.Search.IndexMaintenance.EntrySynchronizer
  alias Operately.Search.SourceRegistry

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"company_id" => company_id} = args}) do
    batch_size = Application.get_env(:operately, :search_index_batch_size, 500)

    Repo.transaction(fn ->
      items = next_batch(company_id, args, batch_size)

      with :ok <- index_items(items),
           :ok <- enqueue_continuation(company_id, items, batch_size) do
        :ok
      else
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
    |> case do
      {:ok, :ok} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  defp next_batch(company_id, args, batch_size) do
    core_items = CoreWorkItems.query(company_id)
    sources = ResourceHubItems.query(company_id) |> union_all(^core_items)

    from(source in subquery(sources), select: %{source_type: source.source_type, source_id: source.source_id})
    |> after_cursor(args)
    |> order_by([source], asc: source.source_type, asc: source.source_id)
    |> limit(^batch_size)
    |> Repo.all(with_deleted: true)
  end

  defp after_cursor(query, %{"cursor_type" => source_type, "cursor_id" => source_id}) do
    where(query, [source], source.source_type > ^source_type or (source.source_type == ^source_type and source.source_id > ^source_id))
  end

  defp after_cursor(query, _args), do: query

  defp index_items(items) do
    items
    |> Enum.chunk_by(& &1.source_type)
    |> Enum.reduce_while(:ok, fn group, :ok ->
      source_type = hd(group).source_type
      source_ids = Enum.map(group, & &1.source_id)

      with {:ok, adapter} <- SourceRegistry.fetch(source_type),
           {:ok, _result} <- EntrySynchronizer.reconcile_ids(adapter, source_ids) do
        {:cont, :ok}
      else
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp enqueue_continuation(_company_id, [], _batch_size), do: :ok

  defp enqueue_continuation(company_id, items, batch_size) do
    if length(items) == batch_size do
      last = List.last(items)

      %{company_id: company_id, cursor_type: last.source_type, cursor_id: last.source_id}
      |> new()
      |> Oban.insert()
      |> case do
        {:ok, _job} -> :ok
        {:error, reason} -> {:error, reason}
      end
    else
      :ok
    end
  end
end
