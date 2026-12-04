defmodule Operately.Search.CompanyIndexWorkerTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo

  import Ecto.Query

  alias Operately.Repo
  alias Operately.Search
  alias Operately.Search.{CompanyIndexWorker, Entry, IndexRun, SourceRegistry}
  alias Operately.Support.{Factory, RichText}

  defmodule FailingProjectSource do
    @behaviour Operately.Search.Source

    def source_type, do: "project"
    defdelegate fetch_batch(cursor, limit), to: Operately.Search.Sources.CoreWork.Project
    defdelegate fetch_by_ids(ids), to: Operately.Search.Sources.CoreWork.Project
    def to_entry(_record), do: {:error, :deliberate_failure}
  end

  setup do
    previous_size = Application.get_env(:operately, :search_index_batch_size, 500)
    previous_sources = Application.fetch_env(:operately, SourceRegistry)
    Application.put_env(:operately, :search_index_batch_size, 2)

    on_exit(fn ->
      Application.put_env(:operately, :search_index_batch_size, previous_size)

      case previous_sources do
        {:ok, sources} -> Application.put_env(:operately, SourceRegistry, sources)
        :error -> Application.delete_env(:operately, SourceRegistry)
      end
    end)

    :ok
  end

  test "indexes mixed sources across batches for one company and safely replays a batch" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      ctx =
        Factory.setup(%{})
        |> Factory.add_space(:space)
        |> Factory.add_project(:first, :space, name: "First imported project")
        |> Factory.add_project(:second, :space, name: "Second imported project")
        |> Factory.add_messages_board(:board, :space)
        |> Factory.add_message(:archived_discussion, :board, title: "Archived imported discussion")
        |> Factory.add_resource_hub(:hub, :space, :creator)
        |> Factory.add_document(:published, :hub, name: "Published imported document", content: RichText.rich_text("Searchable document body"))
        |> Factory.add_document(:draft, :hub, name: "Draft imported document", state: :draft)

      Repo.soft_delete!(ctx.archived_discussion)

      unrelated = Factory.setup(%{}) |> Factory.add_space(:space) |> Factory.add_project(:project, :space)
      Repo.delete_all(from entry in Entry, where: entry.company_id in ^[ctx.company.id, unrelated.company.id])

      %{source_type: "project", kind: :backfill, status: :running, phase: :source_scan, started_at: DateTime.utc_now()}
      |> IndexRun.changeset()
      |> Repo.insert!()

      args = %{"company_id" => ctx.company.id}
      assert {:ok, _job} = Oban.insert(CompanyIndexWorker.new(args))
      assert %{failure: 0, success: success} = Oban.drain_queue(queue: :search_maintenance, with_recursion: true)
      assert success > 1

      indexed = Repo.all(from entry in Entry, where: entry.company_id == ^ctx.company.id)
      indexed_keys = MapSet.new(indexed, &{&1.source_type, &1.source_id})
      assert MapSet.member?(indexed_keys, {:project, ctx.first.id})
      assert MapSet.member?(indexed_keys, {:project, ctx.second.id})
      assert Repo.get_by!(Entry, source_type: :discussion, source_id: ctx.archived_discussion.id).state == :archived
      assert MapSet.member?(indexed_keys, {:resource_hub_document, ctx.published.id})
      refute MapSet.member?(indexed_keys, {:resource_hub_document, ctx.draft.id})
      refute Repo.exists?(from entry in Entry, where: entry.company_id == ^unrelated.company.id)

      assert :ok = CompanyIndexWorker.perform(%Oban.Job{args: args})
      assert %{failure: 0} = Oban.drain_queue(queue: :search_maintenance, with_recursion: true)
      assert Repo.aggregate(from(entry in Entry, where: entry.company_id == ^ctx.company.id), :count) == length(indexed)
    end)
  end

  test "a permanently invalid document is reported and a document in a later batch becomes searchable" do
    Application.put_env(:operately, :search_index_batch_size, 1)

    Oban.Testing.with_testing_mode(:manual, fn ->
      ctx =
        Factory.setup(%{})
        |> Factory.add_space(:space)
        |> Factory.add_resource_hub(:hub, :space, :creator)
        |> Factory.add_document(:first, :hub, content: RichText.rich_text("Quasar"))
        |> Factory.add_document(:second, :hub, content: RichText.rich_text("Quasar"))

      [invalid, valid] = Enum.sort_by([ctx.first, ctx.second], & &1.id)
      invalid |> Ecto.Changeset.change(name: "") |> Repo.update!()
      Repo.delete_all(from entry in Entry, where: entry.company_id == ^ctx.company.id)

      assert {:ok, _job} = Oban.insert(CompanyIndexWorker.new(%{company_id: ctx.company.id}))

      log =
        ExUnit.CaptureLog.capture_log(fn ->
          assert %{failure: 0} = Oban.drain_queue(queue: :search_maintenance, with_recursion: true)
        end)

      assert log =~ invalid.id
      assert log =~ "missing_title"
      assert Enum.map(Search.search_company(ctx.creator, "Quasar"), & &1.id) == [valid.id]
    end)
  end

  test "a failed batch leaves no entries or continuation and succeeds on retry" do
    Oban.Testing.with_testing_mode(:manual, fn ->
      ctx = Factory.setup(%{}) |> Factory.add_space(:space) |> Factory.add_project(:project, :space)
      Repo.delete_all(from entry in Entry, where: entry.company_id == ^ctx.company.id)
      {:ok, registry} = SourceRegistry.configured()
      sources = registry |> Map.values() |> Enum.map(fn source -> if source.source_type() == "project", do: FailingProjectSource, else: source end)
      Application.put_env(:operately, SourceRegistry, sources)

      args = %{"company_id" => ctx.company.id, "cursor_type" => "goal", "cursor_id" => ctx.creator.id}
      assert {:error, :deliberate_failure} = CompanyIndexWorker.perform(%Oban.Job{args: args})
      refute Repo.exists?(from entry in Entry, where: entry.company_id == ^ctx.company.id)
      refute_enqueued(worker: CompanyIndexWorker)

      Application.put_env(:operately, SourceRegistry, Map.values(registry))
      assert :ok = CompanyIndexWorker.perform(%Oban.Job{args: args})
      assert Repo.get_by!(Entry, source_type: :project, source_id: ctx.project.id).company_id == ctx.company.id
    end)
  end
end
