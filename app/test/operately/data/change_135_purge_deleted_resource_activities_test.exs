defmodule Operately.Data.Change135PurgeDeletedResourceActivitiesTest do
  use Operately.DataCase

  import Operately.ActivitiesFixtures
  import Operately.NotificationsFixtures

  alias Operately.Data.Change135PurgeDeletedResourceActivities

  test "deletes orphaned resource activities, upload batches, and old deletion events" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)
      |> Factory.add_folder(:folder, :hub)
      |> Factory.add_file(:file, :hub)

    missing_node = Ecto.UUID.generate()

    kept = [
      activity(ctx, "resource_hub_document_created", %{"node_id" => ctx.document.node_id}),
      activity(ctx, "resource_hub_file_created", %{"files" => [%{"node_id" => ctx.file.node_id}]}),
      activity(ctx, "resource_hub_folder_copied", %{"node_id" => ctx.folder.node_id, "original_folder" => %{"node_id" => missing_node}}),
      activity(ctx, "resource_hub_parent_folder_edited", %{}),
      activity(ctx, "goal_created", %{})
    ]

    removed = [
      activity(ctx, "resource_hub_link_commented", %{"node_id" => missing_node}),
      activity(ctx, "resource_hub_document_edited", %{"node_id" => "invalid"}),
      activity(ctx, "resource_hub_document_created", %{}),
      activity(ctx, "resource_hub_parent_folder_edited", %{"resource_type" => "folder"}),
      activity(ctx, "resource_hub_file_created", %{"files" => [%{"node_id" => ctx.file.node_id}, %{"node_id" => missing_node}]}),
      activity(ctx, "resource_hub_file_created", %{"files" => [%{"file_id" => ctx.file.id}]}),
      activity(ctx, "resource_hub_file_created", %{"files" => %{}})
    ]

    deletion_events =
      for kind <- ~w(document file folder link) do
        activity(ctx, "resource_hub_#{kind}_deleted", %{})
      end

    notification = notification_fixture(activity_id: hd(removed).id, person_id: ctx.creator.id)

    Change135PurgeDeletedResourceActivities.run()
    Change135PurgeDeletedResourceActivities.run()

    Enum.each(kept, &assert(Repo.reload!(&1)))
    Enum.each(removed ++ deletion_events ++ [notification], &refute(Repo.reload(&1)))
  end

  defp activity(ctx, action, content) do
    activity_fixture(author_id: ctx.creator.id, action: action, content: content)
  end
end
