defmodule Operately.Operations.ResourceHubFileCreatingTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo
  use Operately.Support.Notifications

  alias Operately.Access.Binding
  alias Operately.Blobs.Blob
  alias Operately.Support.RichText
  alias Operately.Operations.ResourceHubFileCreating
  alias Operately.Notifications.{SubscriptionList, Subscription}

  import Operately.BlobsFixtures

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_resource_hub(:hub, :space, :creator, company_access_level: Binding.no_access())
    |> Factory.add_space_member(:mike, :space)
    |> Factory.add_space_member(:bob, :space)
    |> Factory.add_space_member(:jane, :space)
    |> Factory.add_blob(:blob1)
    |> Factory.add_blob(:blob2)
    |> Factory.add_blob(:blob3)
  end

  describe "functionality" do
    test "stores the file title on the file, not the node", ctx do
      {:ok, files} = create_files(ctx)
      file = Enum.find(files, &(&1.name == "File 3")) |> Repo.preload(:node)

      assert file.name == "File 3"
      assert file.node.name == nil
    end

    test "creates subscriptions", ctx do
      {:ok, files} = create_files(ctx)

      Enum.each(files, fn f ->
        {:ok, list} = SubscriptionList.get(:system, parent_id: f.id)

        [ctx.creator, ctx.mike, ctx.bob]
        |> Enum.each(fn p ->
          assert {:ok, _} = Subscription.get(:system, subscription_list_id: list.id, person_id: p.id)
        end)
      end)

      file_3 = Enum.find(files, &(&1.name == "File 3"))
      {:ok, list} = SubscriptionList.get(:system, parent_id: file_3.id)
      assert {:ok, _} = Subscription.get(:system, subscription_list_id: list.id, person_id: ctx.jane.id)
    end

    test "blobs are marked as uploaded", ctx do
      [ctx.blob1, ctx.blob2, ctx.blob3]
      |> Enum.each(fn blob ->
        assert blob.status == :pending
      end)

      {:ok, _} = create_files(ctx)

      [ctx.blob1, ctx.blob2, ctx.blob3]
      |> Enum.each(fn blob ->
        blob = Repo.reload(blob)
        assert blob.status == :uploaded
        assert blob.attachment_state == :claimed
      end)
    end

    test "rolls back file creation when a preview has no stored bytes", ctx do
      File.rm!(Path.join("/media", Blob.path(ctx.blob2)))

      attrs = %{
        files: [%{blob_id: ctx.blob1.id, preview_blob_id: ctx.blob2.id, name: "File", description: RichText.rich_text("Content")}],
        send_to_everyone: false,
        subscriber_ids: []
      }

      assert {:error, :invalid_upload} = ResourceHubFileCreating.run(ctx.creator, ctx.hub, attrs)
      assert Repo.reload(ctx.blob1).status == :pending
      assert Repo.reload(ctx.blob1).attachment_state == :fresh
      assert Repo.reload(ctx.blob2).status == :pending
      assert Repo.aggregate(Operately.ResourceHubs.File, :count) == 0
    end

    test "does not enqueue a limit-reached email when file creation hits the storage limit", ctx do
      enable_billing(ctx.company)
      {:ok, _blob} = Operately.Blobs.update_blob(ctx.blob1, %{size: 1})
      Operately.BlobsFixtures.store_blob!(ctx.blob1, "x")

      blob_fixture(%{
        company_id: ctx.company.id,
        author_id: ctx.creator.id,
        status: :uploaded,
        size: Operately.Billing.Plans.storage_limit_bytes(:free) - 1
      })

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, _file} = create_file(ctx, false, [])
        refute_enqueued worker: Operately.Billing.LimitBreachAlertEmailWorker
      end)
    end

    test "enqueues a near-limit warning email when uploaded storage reaches 90 percent", ctx do
      enable_billing(ctx.company)
      threshold = Operately.Billing.EnforceLimits.near_limit_threshold(Operately.Billing.Plans.storage_limit_bytes(:free))

      {:ok, _blob} = Operately.Blobs.update_blob(ctx.blob1, %{size: 1})
      Operately.BlobsFixtures.store_blob!(ctx.blob1, "x")

      blob_fixture(%{
        company_id: ctx.company.id,
        author_id: ctx.creator.id,
        status: :uploaded,
        size: threshold - 1
      })

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, _file} = create_file(ctx, false, [])
        assert length(all_enqueued(worker: Operately.Billing.NearLimitAlertEmailWorker)) == 1
      end)
    end
  end

  describe "notifications" do
    @action "resource_hub_file_created"

    test "Creating file sends notifications to everyone", ctx do
      {:ok, file} = Oban.Testing.with_testing_mode(:manual, fn ->
        create_file(ctx, true, [])
      end)

      activity = get_activity(ctx.hub, file, @action)

      assert 0 == notifications_count(action: @action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: @action)

      assert 3 == notifications_count(action: @action)

      [ctx.mike, ctx.bob, ctx.jane]
      |> Enum.each(fn p ->
        assert Enum.find(notifications, &(&1.person_id == p.id))
      end)
    end

    test "Creating file sends notifications to selected people", ctx do
      {:ok, file} = Oban.Testing.with_testing_mode(:manual, fn ->
        create_file(ctx, false, [ctx.mike.id, ctx.jane.id])
      end)

      activity = get_activity(ctx.hub, file, @action)

      assert 0 == notifications_count(action: @action)

      dispatch_activity_notifications(activity.id)
      notifications = fetch_notifications(activity.id, action: @action)

      assert 2 == notifications_count(action: @action)

      [ctx.mike, ctx.jane]
      |> Enum.each(fn p ->
        assert Enum.find(notifications, &(&1.person_id == p.id))
      end)
    end

    test "a queued upload is skipped after one of its files is deleted", ctx do
      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, [first, second, _third]} = create_files(ctx)
        activity = get_activity(ctx.hub, first, @action)
        first = Repo.preload(first, :resource_hub)
        assert {:ok, _} = Operately.Operations.ResourceHubFileDeleting.run(ctx.creator, first)
        assert Repo.reload!(second)

        refute Repo.reload(activity)
        assert :ok = dispatch_activity_notifications(activity.id)
        assert fetch_notifications(activity.id, action: @action) == []
      end)
    end

    test "Person without permissions is not notified", ctx do
      ctx = Factory.add_company_member(ctx, :person)

      # Without permissions
      content = RichText.rich_text(mentioned_people: [ctx.person]) |> Jason.decode!()

      {:ok, file} = create_file(ctx, false, [], content)

      activity = get_activity(ctx.hub, file, @action)

      assert notifications_count(action: @action) == 0
      assert fetch_notifications(activity.id, action: @action) == []

      # With permissions
      {:ok, _} = Operately.Groups.add_members(ctx.creator, ctx.space.id, [
        %{id: ctx.person.id, access_level: Binding.view_access()}
      ])

      {:ok, file} = create_file(%{ctx | blob1: ctx.blob2}, false, [], content)

      activity = get_activity(ctx.hub, file, @action)
      notifications = fetch_notifications(activity.id, action: @action)

      assert notifications_count(action: @action) == 1
      assert hd(notifications).person_id == ctx.person.id
    end
  end

  #
  # Helpers
  #

  defp create_files(ctx) do
    ResourceHubFileCreating.run(ctx.creator, ctx.hub, %{
      files: [
        %{
          blob_id: ctx.blob1.id,
          name: "Some name",
          description: RichText.rich_text("Content"),
        },
      %{
          blob_id: ctx.blob2.id,
          name: "Some name",
          description: RichText.rich_text("Content"),
        },
        %{
          blob_id: ctx.blob3.id,
          name: "File 3",
          description: RichText.rich_text(mentioned_people: [ctx.jane]) |> Jason.decode!()
        },
      ],
      send_to_everyone: false,
      subscriber_ids: [ctx.mike.id, ctx.bob.id],
    })
  end

  defp create_file(ctx, send_to_everyone, people_list, description \\ nil) do
    {:ok, files} = ResourceHubFileCreating.run(ctx.creator, ctx.hub, %{
      files: [
        %{
          blob_id: ctx.blob1.id,
          name: "Some name",
          description: description || RichText.rich_text("Content"),
        }
      ],
      send_to_everyone: send_to_everyone,
      subscriber_ids: people_list,
    })
    {:ok, hd(files)}
  end

  defp get_activity(hub, file, action) do
    activities =
      from(a in Operately.Activities.Activity,
        where: a.action == ^action and a.content["resource_hub_id"] == ^hub.id
      )
      |> Repo.all()

    Enum.find(activities, fn a ->
      file.id in Enum.map(a.content["files"], &(&1["file_id"]))
    end)
  end

  defp enable_billing(company) do
    previous_value = Application.get_env(:operately, :billing_enabled)
    Application.put_env(:operately, :billing_enabled, true)

    on_exit(fn ->
      case previous_value do
        nil -> Application.delete_env(:operately, :billing_enabled)
        value -> Application.put_env(:operately, :billing_enabled, value)
      end
    end)

  end
end
