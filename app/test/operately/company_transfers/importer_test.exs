defmodule Operately.CompanyTransfers.ImporterTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo
  import Ecto.Query, only: [from: 2]
  import Mock

  alias Operately.Activities
  alias Operately.Activities.Activity
  alias Operately.Access
  alias Operately.Access.{Binding, GroupMembership}
  alias Operately.Blobs
  alias Operately.Blobs.Blob
  alias Operately.Companies.Company
  alias Operately.CompanyTransfers.BlobIO
  alias Operately.CompanyTransfers
  alias Operately.CompanyTransfers.{Exporter, Importer}
  alias Operately.InviteLinks
  alias Operately.InviteLinks.PersonalInvitation
  alias Operately.CompanyTransfers.Package.{Archive, Limits, PackageJson, Paths}
  alias Operately.Notifications.{Subscription, SubscriptionList}
  alias Operately.People
  alias Operately.People.Account
  alias Operately.People.Person
  alias Operately.Goals.{Goal, Update}
  alias Operately.ProjectTemplates.{ProjectTemplate, ResourceNode}
  alias Operately.Projects.Project
  alias Operately.ResourceHubs.Document
  alias Operately.ResourceHubs.DocumentVersion
  alias Operately.ResourceHubs.File, as: ResourceHubFile
  alias Operately.Repo
  alias Operately.Search
  alias Operately.Search.CompanyIndexWorker
  alias Operately.Support.RichText
  alias Operately.Support.CompanyTransfer.Helpers, as: Transfers
  alias OperatelyWeb.Paths, as: WebPaths

  setup do
    on_exit(fn -> File.rm_rf!(Paths.root()) end)
    {:ok, Factory.setup(%{})}
  end

  test "successful import queues destination indexing and makes imported bodies searchable", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space, name: "Imported project")
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub,
        name: "Imported document",
        content: RichText.rich_text("Unicorn archive material")
      )

    ctx.project
    |> Project.changeset(%{description: RichText.rich_text("Quasar planning material")})
    |> Operately.Blobs.Attachments.track(nil)
    |> Repo.update!()

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, import_run} = export_and_stage_import(ctx)
      assert {:ok, completed} = Importer.run(import_run)
      assert completed.status == :completed
      assert_enqueued(worker: CompanyIndexWorker, args: %{company_id: completed.company_id})

      assert :ok = perform_job(Operately.CompanyTransfers.ImportWorker, %{import_run_id: completed.id})
      assert Repo.reload!(completed) == completed

      imported_project = Repo.get_by!(Project, company_id: completed.company_id, name: ctx.project.name)
      imported_document = Document |> Repo.all() |> Enum.find(&(&1.name == ctx.document.name and &1.id != ctx.document.id))
      imported_person = Repo.get_by!(Person, company_id: completed.company_id, account_id: ctx.account.id)

      assert imported_project.id != ctx.project.id
      assert imported_document.id != ctx.document.id
      assert Search.search_company(imported_person, "Quasar") == []
      assert Search.search_company(imported_person, "Unicorn") == []

      assert %{failure: 0} = Oban.drain_queue(queue: :search_maintenance, with_recursion: true)

      assert Enum.map(Search.search_company(imported_person, "Quasar"), & &1.id) == [imported_project.id]
      assert Enum.map(Search.search_company(imported_person, "Unicorn"), & &1.id) == [imported_document.id]
    end)
  end

  test "a rejected import queues no company indexing job", ctx do
    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, import_run} = export_and_stage_import(ctx, &add_unknown_company_column(&1, "unknown", "value"))
      assert {:error, {:unknown_columns, "companies", ["unknown"]}} = Importer.run(import_run)
      refute_enqueued(worker: CompanyIndexWorker)
    end)
  end

  test "a failed indexing job insert rolls back the destination company before onboarding", ctx do
    ctx = Factory.add_company_member(ctx, :member)
    member_email = ctx.member.email

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, import_run} = export_and_stage_import(ctx)
      company_count = Repo.aggregate(Company, :count)

      Repo.query!("ALTER TABLE oban_jobs ADD CONSTRAINT reject_company_index CHECK (worker <> 'Operately.Search.CompanyIndexWorker')")

      assert {:error, {:exception, message}} = Importer.run(import_run)
      assert message =~ "reject_company_index"
      assert Repo.aggregate(Company, :count) == company_count
      refute_received {:email, %{to: [{_, ^member_email}]}}
      refute CompanyTransfers.get_import_run(import_run.id).status == :completed
      refute_enqueued(worker: CompanyIndexWorker)
    end)
  end

  test "run/1 imports the minimal relational package with translated ids and reused accounts", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_company_member(:member)

    ctx =
      ctx
      |> Factory.add_subscription(:subscription, :project, person: ctx.member)

    ctx = Factory.add_project_task(ctx, :project_task, nil, project_id: ctx.project.id)
    source_board = Project.task_board(ctx.project)
    # The board is authoritative even when the package contains stale project fields.
    source_board |> change(tasks_kanban_state: %{"pending" => [WebPaths.task_id(ctx.project_task)]}) |> Repo.update!()

    short_id = unique_short_id()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               package
               |> replace_company_short_id(short_id)
               |> add_stale_project_workflow_fields()
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)
    imported_project = Repo.get_by!(Project, company_id: imported_company.id, name: ctx.project.name)
    imported_people = Repo.all(from p in Person, where: p.company_id == ^imported_company.id)
    imported_member = Enum.find(imported_people, &(&1.full_name == ctx.member.full_name))
    imported_creator = Enum.find(imported_people, &(&1.full_name == ctx.creator.full_name))
    imported_subscription_list = Repo.get_by!(SubscriptionList, parent_type: :project, parent_id: imported_project.id)
    imported_subscription = Repo.get_by!(Subscription, subscription_list_id: imported_subscription_list.id, person_id: imported_member.id)

    assert completed_run.status == :completed
    assert completed_run.started_at != nil
    assert completed_run.completed_at != nil
    assert completed_run.current_step == "completed"
    assert completed_run.percentage == 100.0
    assert completed_run.company_id != ctx.company.id

    assert imported_company.name == ctx.company.name
    assert imported_company.short_id == short_id
    assert imported_project.id != ctx.project.id
    assert imported_project.company_id == imported_company.id

    imported_board = Project.task_board(imported_project)
    imported_task = Repo.get_by!(Operately.Tasks.Task, project_id: imported_project.id, name: ctx.project_task.name)

    assert imported_task.board_id == imported_board.id
    assert imported_board.id != source_board.id
    assert imported_board.task_statuses == source_board.task_statuses
    assert imported_board.tasks_kanban_state == %{"pending" => [WebPaths.task_id(imported_task)]}

    assert imported_creator.account_id == ctx.creator.account_id
    assert imported_member.account_id == ctx.member.account_id
    assert imported_member.company_id == imported_company.id

    assert imported_subscription.id != ctx.subscription.id
    assert imported_subscription.subscription_list_id == imported_subscription_list.id
    assert imported_subscription.person_id == imported_member.id
    assert imported_subscription_list.parent_id == imported_project.id

    assert completed_run.manifest_summary["source_company"]["id"] == ctx.company.id

    assert completed_run.manifest_summary["account_resolution"] == %{
             "reused_count" => 2,
             "created_count" => 0
           }
  end

  test "run/1 preserves company and space Work Maps with imported resource IDs", ctx do
    alias Operately.{Groups.Group, Kpis.Kpi, ShortUuid, WorkMaps.Settings}

    ctx = ctx |> Factory.add_space(:space) |> Factory.add_project(:project, :space) |> Factory.add_goal(:goal, :space)
    kpi = Operately.KpisFixtures.kpi_fixture(ctx.creator, %{space_id: ctx.space.id})
    filters = [
      %{"field" => "space", "operator" => "is", "values" => [ShortUuid.encode!(ctx.space.id)]},
      %{"field" => "champion", "operator" => "is", "values" => [ShortUuid.encode!(ctx.creator.id)]},
      %{"field" => "name", "operator" => "contains", "values" => ["release"]}
    ]
    Repo.insert!(%Settings{company_id: ctx.company.id, default_view: %{"view" => "timeline", "filters" => filters}, ordered_item_ids: [ctx.project.id, ctx.goal.id]})
    Repo.insert!(%Settings{space_id: ctx.space.id, pinned_kpi_ids: [kpi.id]})

    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, imported} = Importer.run(import_run)
    space = Repo.get_by!(Group, company_id: imported.company_id, name: ctx.space.name)
    project = Repo.get_by!(Project, company_id: imported.company_id, name: ctx.project.name)
    goal = Repo.get_by!(Goal, company_id: imported.company_id, name: ctx.goal.name)
    creator = Repo.get_by!(Person, company_id: imported.company_id, account_id: ctx.creator.account_id)
    imported_kpi = Repo.get_by!(Kpi, space_id: space.id, name: kpi.name)

    settings = Repo.get_by!(Settings, company_id: imported.company_id)
    assert settings.ordered_item_ids == [project.id, goal.id]
    assert settings.default_view["view"] == "timeline"
    assert Enum.map(settings.default_view["filters"], & &1["values"]) == [[ShortUuid.encode!(space.id)], [ShortUuid.encode!(creator.id)], ["release"]]
    assert Repo.get_by!(Settings, space_id: space.id).pinned_kpi_ids == [imported_kpi.id]
  end

  test "run/1 preserves board state when a transitional package also contains legacy group fields", ctx do
    alias Operately.Groups.Group
    alias Operately.Tasks.{Task, TaskBoard}

    ctx = ctx |> Factory.add_space(:space) |> Factory.create_space_task(:task, :space)
    board =
      Repo.insert!(%TaskBoard{
        space_id: ctx.space.id,
        name: "Team board",
        position: 3,
        task_statuses: Repo.get!(Operately.Tasks.TaskBoard, ctx.space.default_task_board_id).task_statuses,
        tasks_kanban_state: %{"pending" => [WebPaths.task_id(ctx.task)]}
      })
    ctx.space |> change(default_task_board_id: board.id) |> Repo.update!()
    ctx.task |> change(board_id: board.id) |> Repo.update!()

    {:ok, archived} = Operately.Operations.TaskBoardCreating.run(ctx.creator, ctx.space, "Archived board")
    ctx = Factory.create_space_task(ctx, :archived_task, :space, board_id: archived.id)
    {:ok, archived} = Operately.Operations.TaskBoardArchiving.run(ctx.creator, ctx.space, archived)


    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               boards = Enum.find(package["tables"], &(&1["name"] == "task_boards"))
               assert board.id in Enum.map(boards["rows"], & &1["id"])
               Map.update!(package, "tables", fn tables ->
                 Enum.map(tables, fn table ->
                   if table["name"] == "groups" do
                     Map.update!(table, "rows", fn rows ->
                       Enum.map(rows, fn row ->
                         refute Map.has_key?(row, "task_statuses")
                         refute Map.has_key?(row, "tasks_kanban_state")
                         Map.merge(row, %{"task_statuses" => [], "tasks_kanban_state" => %{}})
                       end)
                     end)
                   else
                     table
                   end
                 end)
               end)
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    space = Repo.get_by!(Group, company_id: completed_run.company_id, name: ctx.space.name)
    imported_board = Repo.get_by!(TaskBoard, space_id: space.id, name: board.name)
    task = Repo.get_by!(Task, space_id: space.id, name: ctx.task.name)

    assert imported_board.id != board.id
    assert space.id != ctx.space.id
    assert task.id != ctx.task.id
    assert space.default_task_board_id == imported_board.id
    assert task.board_id == imported_board.id
    assert imported_board.position == board.position
    assert imported_board.task_statuses == board.task_statuses
    assert imported_board.tasks_kanban_state == %{"pending" => [WebPaths.task_id(task)]}

    imported_archive = Repo.get_by!(TaskBoard, space_id: space.id, name: archived.name)
    archived_task = Repo.get_by!(Task, space_id: space.id, name: ctx.archived_task.name)

    assert imported_archive.archived_at == archived.archived_at
    assert imported_archive.position == archived.position
    assert imported_archive.task_statuses == archived.task_statuses
    assert archived_task.board_id == imported_archive.id
    assert imported_archive.tasks_kanban_state == Map.put(archived.tasks_kanban_state, ctx.archived_task.task_status.value, [WebPaths.task_id(archived_task)])
    assert Repo.exists?(from a in Operately.Activities.Activity,
      where: a.action == "task_board_archived" and a.content["board_id"] == ^imported_archive.id and a.content["space_id"] == ^space.id)

  end

  test "run/1 initializes board ownership and ordering for older packages", ctx do
    alias Operately.Groups.Group
    alias Operately.Tasks.{Task, TaskBoard}

    ctx = ctx |> Factory.add_space(:space) |> Factory.create_space_task(:task, :space)
    ctx = Factory.add_project(ctx, :project, :space)
    ctx = Factory.add_project_task(ctx, :project_task, nil, project_id: ctx.project.id)
    project_board = Project.task_board(ctx.project)
    project_board |> change(tasks_kanban_state: %{"pending" => [WebPaths.task_id(ctx.project_task)]}) |> Repo.update!()
    ordering = %{"pending" => [WebPaths.task_id(ctx.task)]}

    Repo.get!(TaskBoard, ctx.space.default_task_board_id) |> change(tasks_kanban_state: ordering) |> Repo.update!()

    assert {:ok, import_run} = export_and_stage_import(ctx, fn package ->
      boards = package["tables"] |> Enum.find(&(&1["name"] == "task_boards")) |> Map.fetch!("rows") |> Map.new(&{&1["id"], &1})
      tables = package["tables"] |> Enum.reject(&(&1["name"] == "task_boards")) |> Enum.map(fn table ->
        case table["name"] do
          "groups" -> Map.update!(table, "rows", &Enum.map(&1, fn row ->
            board = Map.fetch!(boards, row["default_task_board_id"])
            row |> Map.merge(Map.take(board, ["task_statuses", "tasks_kanban_state"])) |> Map.delete("default_task_board_id")
          end))
          "projects" -> Map.update!(table, "rows", &Enum.map(&1, fn row ->
            board = Enum.find(Map.values(boards), fn board -> board["project_id"] == row["id"] end)
            Map.merge(row, Map.take(board, ["task_statuses", "tasks_kanban_state"]))
          end))
          "tasks" -> Map.update!(table, "rows", &Enum.map(&1, fn row -> Map.delete(row, "board_id") end))
          _ -> table
        end
      end)
      Map.put(package, "tables", tables)
    end)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed} = Importer.run(import_run)
    space = Repo.get_by!(Group, company_id: completed.company_id, name: ctx.space.name)
    task = Repo.get_by!(Task, space_id: space.id, name: ctx.task.name)
    board = Repo.get!(TaskBoard, space.default_task_board_id)
    assert task.board_id == board.id
    assert board.task_statuses == Repo.get!(Operately.Tasks.TaskBoard, ctx.space.default_task_board_id).task_statuses
    assert board.tasks_kanban_state == %{"pending" => [WebPaths.task_id(task)]}
    assert board.inserted_at == ctx.space.inserted_at

    project = Repo.get_by!(Project, company_id: completed.company_id, name: ctx.project.name)
    task = Repo.get_by!(Task, project_id: project.id, name: ctx.project_task.name)
    board = Project.task_board(project)

    assert task.board_id == board.id
    assert board.task_statuses == project_board.task_statuses
    assert board.tasks_kanban_state == %{"pending" => [WebPaths.task_id(task)]}
    assert board.inserted_at == ctx.project.inserted_at
  end

  test "run/1 round-trips the core project template graph and provenance", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_company_member(:template_member)
      |> Factory.add_project(:source_project, :space)
      |> Factory.add_project(:generated_project, :space)
      |> Factory.add_project_template(:template, :space,
        source_project: :source_project,
        name: "Launch template",
        duration_days: 30
      )
      |> Factory.add_project_template_milestone(:milestone, :template, title: "Launch", due_offset_days: 14)
      |> Factory.add_project_template_task(:root_task, :template,
        name: "Prepare",
        due_offset_days: 0,
        reminders: [%{type: :before_due, days: 2}]
      )
      |> Factory.add_project_template_task(:milestone_task, :template,
        milestone: :milestone,
        name: "Ship",
        due_offset_days: 14
      )
      |> Factory.add_project_template_person(:template_person, :template, :template_member,
        responsibility: "Launch communications",
        access_level: Operately.Access.Binding.edit_access()
      )
      |> Factory.add_project_template_task_assignment(:template_assignment, :template, :root_task, :template_person)

    template =
      ctx.template
      |> change(%{
        milestones_ordering_state: [WebPaths.milestone_id(ctx.milestone)],
        tasks_kanban_state: %{"pending" => [WebPaths.task_id(ctx.root_task), WebPaths.task_id(ctx.milestone_task)]}
      })
      |> Repo.update!()

    milestone =
      ctx.milestone
      |> change(%{
        tasks_ordering_state: [WebPaths.task_id(ctx.milestone_task)],
        tasks_kanban_state: %{"pending" => [WebPaths.task_id(ctx.milestone_task)]}
      })
      |> Repo.update!()

    ctx.generated_project
    |> Project.changeset(%{source_template_id: template.id})
    |> Repo.update!()

    ctx = %{ctx | template: template, milestone: milestone}
    short_id = unique_short_id()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               assignment_table = Enum.find(package["tables"], &(&1["name"] == "project_template_task_assignments"))
               assert assignment_table["row_count"] == 1
               replace_company_short_id(package, short_id)
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_template = Repo.get_by!(ProjectTemplate, company_id: completed_run.company_id, name: "Launch template")
    imported_template = Repo.preload(imported_template, [:milestones, :tasks, :people, :task_assignments])
    imported_milestone = Enum.find(imported_template.milestones, &(&1.title == "Launch"))
    imported_root_task = Enum.find(imported_template.tasks, &(&1.name == "Prepare"))
    imported_milestone_task = Enum.find(imported_template.tasks, &(&1.name == "Ship"))
    imported_source_project = Repo.get_by!(Project, company_id: completed_run.company_id, name: ctx.source_project.name)
    imported_generated_project = Repo.get_by!(Project, company_id: completed_run.company_id, name: ctx.generated_project.name)
    imported_person = Repo.get_by!(Operately.People.Person, company_id: completed_run.company_id, full_name: ctx.template_member.full_name)
    [imported_template_person] = imported_template.people
    [imported_assignment] = imported_template.task_assignments

    assert imported_template.id != ctx.template.id
    assert imported_milestone.id != ctx.milestone.id
    assert imported_root_task.id != ctx.root_task.id
    assert imported_milestone_task.id != ctx.milestone_task.id
    assert imported_template_person.id != ctx.template_person.id
    assert imported_assignment.id != ctx.template_assignment.id

    assert imported_template.source_project_id == imported_source_project.id
    assert imported_generated_project.source_template_id == imported_template.id
    assert imported_milestone_task.project_template_milestone_id == imported_milestone.id
    assert imported_root_task.project_template_milestone_id == nil
    assert imported_template_person.person_id == imported_person.id
    assert imported_assignment.project_template_person_id == imported_template_person.id
    assert imported_assignment.project_template_task_id == imported_root_task.id

    assert imported_template.duration_days == 30
    assert imported_milestone.due_offset_days == 14
    assert imported_root_task.due_offset_days == 0
    assert imported_milestone_task.due_offset_days == 14
    assert imported_root_task.task_status.value == "pending"
    assert [%{type: :before_due, days: 2}] = imported_root_task.reminders

    assert imported_template.milestones_ordering_state == [WebPaths.milestone_id(imported_milestone)]

    assert imported_template.tasks_kanban_state == %{
             "pending" => [WebPaths.task_id(imported_root_task), WebPaths.task_id(imported_milestone_task)]
           }

    assert imported_milestone.tasks_ordering_state == [WebPaths.task_id(imported_milestone_task)]
    assert imported_milestone.tasks_kanban_state == %{"pending" => [WebPaths.task_id(imported_milestone_task)]}
  end

  test "run/1 round-trips a project template resource tree and its blob payloads", ctx do
    ctx =
      ctx
      |> Factory.add_blob(:embedded_blob)
      |> Factory.add_blob(:file_blob)
      |> Factory.add_blob(:preview_blob)
      |> Factory.add_space(:space)
      |> Factory.add_project_template(:template, :space, name: "Resource template")
      |> Factory.add_project_template_resource_folder(:folder, :template, name: "Launch assets")

    ctx =
      ctx
      |> Factory.add_project_template_resource_document(:document, :template,
        parent_folder: :folder,
        position: 0,
        name: "Launch guide",
        content: blob_document(ctx.embedded_blob)
      )
      |> Factory.add_project_template_resource_file(:file, :template, :file_blob,
        parent_folder: :folder,
        position: 1,
        preview_blob: :preview_blob,
        name: "Launch artwork"
      )
      |> Factory.add_project_template_resource_link(:link, :template,
        parent_folder: :folder,
        position: 2,
        name: "Launch dashboard"
      )

    on_exit(fn -> cleanup_blob_storage([ctx.embedded_blob, ctx.file_blob, ctx.preview_blob]) end)

    upload_blob_payload!(ctx.embedded_blob, "embedded template payload")
    upload_blob_payload!(ctx.file_blob, "template file payload")
    upload_blob_payload!(ctx.preview_blob, "template preview payload")

    assert {:ok, export_run} = CompanyTransfers.create_export_run(ctx.company, ctx.account, %{}, dispatch: false)
    assert {:ok, export_run} = CompanyTransfers.mark_export_run_running(export_run)
    assert {:ok, export_run} = Exporter.run(export_run)

    assert {:ok, import_run} =
             CompanyTransfers.create_import_run(
               ctx.account,
               %{package_blob_id: export_run.package_blob_id},
               dispatch: false
             )

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_template = Repo.get_by!(ProjectTemplate, company_id: completed_run.company_id, name: "Resource template")

    imported_nodes =
      from(node in ResourceNode,
        where: node.project_template_id == ^imported_template.id,
        order_by: [asc: node.position]
      )
      |> Repo.all()
      |> Repo.preload([:folder, :document, :link, file: [:blob, :preview_blob]])

    imported_folder_node = Enum.find(imported_nodes, &(&1.type == :folder))
    imported_document_node = Enum.find(imported_nodes, &(&1.type == :document))
    imported_file_node = Enum.find(imported_nodes, &(&1.type == :file))
    imported_link_node = Enum.find(imported_nodes, &(&1.type == :link))

    assert imported_folder_node.id != ctx.folder.node.id
    assert imported_document_node.id != ctx.document.node.id
    assert imported_file_node.id != ctx.file.node.id
    assert imported_link_node.id != ctx.link.node.id
    assert imported_folder_node.folder.id != ctx.folder.id
    assert imported_document_node.document.id != ctx.document.id
    assert imported_file_node.file.id != ctx.file.id
    assert imported_link_node.link.id != ctx.link.id

    assert Enum.all?(imported_nodes, &(&1.project_template_id == imported_template.id))

    assert imported_folder_node.folder.name == "Launch assets"
    assert imported_document_node.document.name == "Launch guide"
    assert imported_file_node.file.name == "Launch artwork"
    assert imported_link_node.link.name == "Launch dashboard"

    assert imported_document_node.parent_folder_id == imported_folder_node.folder.id
    assert imported_file_node.parent_folder_id == imported_folder_node.folder.id
    assert imported_link_node.parent_folder_id == imported_folder_node.folder.id
    assert Enum.map([imported_document_node, imported_file_node, imported_link_node], & &1.position) == [0, 1, 2]

    [imported_embedded_blob_id] = Operately.RichContent.Blob.find_ids(imported_document_node.document.content)
    imported_embedded_blob = Blobs.get_blob!(imported_embedded_blob_id)
    imported_file_blob = imported_file_node.file.blob
    imported_preview_blob = imported_file_node.file.preview_blob

    assert imported_embedded_blob.id != ctx.embedded_blob.id
    assert imported_embedded_blob.attachment_state == :claimed
    assert Repo.get_by!(Operately.Blobs.Attachment, blob_id: imported_embedded_blob.id, resource_type: "project_template_document", resource_id: imported_document_node.document.id)
    assert imported_file_blob.id != ctx.file_blob.id
    assert imported_preview_blob.id != ctx.preview_blob.id

    assert File.read!(storage_path(imported_embedded_blob)) == "embedded template payload"
    assert File.read!(storage_path(imported_file_blob)) == "template file payload"
    assert File.read!(storage_path(imported_preview_blob)) == "template preview payload"

    [blob_node] = imported_document_node.document.content["content"]
    assert blob_node["attrs"]["id"] == WebPaths.blob_id(imported_embedded_blob)
    assert blob_node["attrs"]["src"] == Blob.url(imported_embedded_blob)

    on_exit(fn -> cleanup_blob_storage([imported_embedded_blob, imported_file_blob, imported_preview_blob]) end)
  end

  test "run/1 generates new short_id when the package short_id is already taken", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    original_short_id = ctx.company.short_id

    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)

    # Import should succeed
    assert completed_run.status == :completed

    # Imported company should have a different short_id than the original
    assert imported_company.short_id != original_short_id

    # Original company should still exist with its short_id
    original_company = Repo.get!(Company, ctx.company.id)
    assert original_company.short_id == original_short_id
  end

  test "run/1 keeps original short_id when it is not taken", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    unique_id = unique_short_id()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               replace_company_short_id(package, unique_id)
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)

    # Import should succeed
    assert completed_run.status == :completed

    # Imported company should keep the original short_id since it wasn't taken
    assert imported_company.short_id == unique_id
  end

  test "run/1 rejects package columns that are not backed by the table schema", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    company_count_before = Repo.aggregate(Company, :count, :id)

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               add_unknown_company_column(package, "not_a_real_column", "not a real value")
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:unknown_columns, "companies", ["not_a_real_column"]}} = Importer.run(import_run)
    assert Repo.aggregate(Company, :count, :id) == company_count_before
  end

  test "run/1 rejects import artifacts that exceed configured size limits", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    assert {:ok, json_limited_run} = export_and_stage_import(ctx)
    assert {:ok, json_limited_run} = CompanyTransfers.mark_import_run_running(json_limited_run)

    with_package_limits([max_json_size_bytes: 1], fn ->
      assert {:error, {:package_limit_exceeded, :max_json_size_bytes, 1, actual}} = Importer.run(json_limited_run)
      assert actual > 1
    end)

    assert {:ok, zip_limited_run} = export_and_stage_import(ctx)
    assert {:ok, zip_limited_run} = CompanyTransfers.mark_import_run_running(zip_limited_run)

    with_package_limits([max_zip_size_bytes: 1], fn ->
      assert {:error, {:package_limit_exceeded, :max_zip_size_bytes, 1, actual}} = Importer.run(zip_limited_run)
      assert actual > 1
    end)
  end

  test "run/1 fails when the package is missing data.json", ctx do
    assert {:ok, import_run} = CompanyTransfers.create_import_run(ctx.account, %{}, dispatch: false)
    assert {:ok, import_run, workspace} = CompanyTransfers.prepare_import_workspace(import_run)

    Archive.create!(workspace.zip_path, [
      {"files/blobs/blob-1/file.txt", "payload"}
    ])

    assert {:ok, import_run} = stage_package_blob(import_run, ctx.account, workspace.zip_path)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:invalid_archive, "Archive does not contain data.json"}} = Importer.run(import_run)
  end

  test "run/1 fails when the package contains duplicate data.json entries", ctx do
    assert {:ok, import_run} = CompanyTransfers.create_import_run(ctx.account, %{}, dispatch: false)
    assert {:ok, import_run, workspace} = CompanyTransfers.prepare_import_workspace(import_run)

    create_zip_with_duplicate_data_json!(workspace.zip_path)

    assert {:ok, import_run} = stage_package_blob(import_run, ctx.account, workspace.zip_path)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:invalid_archive, message}} = Importer.run(import_run)
    assert message =~ "Archive contains duplicate data.json entries"
  end

  test "run/1 fails when data.json is invalid JSON", ctx do
    assert {:ok, import_run} = CompanyTransfers.create_import_run(ctx.account, %{}, dispatch: false)
    assert {:ok, import_run, workspace} = CompanyTransfers.prepare_import_workspace(import_run)

    Archive.create!(workspace.zip_path, [
      {"data.json", "{invalid"}
    ])

    assert {:ok, import_run} = stage_package_blob(import_run, ctx.account, workspace.zip_path)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:exception, message}} = Importer.run(import_run)
    assert message =~ "unexpected byte"
  end

  test "run/1 creates missing destination accounts when exported emails do not exist", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_company_member(:member)

    imported_email = "imported-#{System.unique_integer([:positive])}@example.com"
    imported_name = "Imported #{ctx.member.full_name}"
    short_id = unique_short_id()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               package
               |> replace_company_short_id(short_id)
               |> replace_account_email(ctx.member.account_id, imported_email, imported_name)
               |> replace_person_email(ctx.member.id, imported_email, imported_name)
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)
    imported_person = Repo.get_by!(Person, company_id: imported_company.id, email: imported_email)
    imported_account = Repo.get!(Account, imported_person.account_id)

    assert imported_account.email == imported_email
    assert imported_account.id != ctx.member.account_id

    assert completed_run.manifest_summary["account_resolution"] == %{
             "reused_count" => 1,
             "created_count" => 1
           }
  end

  test "run/1 makes the imported importer person an owner", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:member, has_open_invitation: false)

    import_account = Repo.get!(Account, ctx.member.account_id)

    refute Company.is_owner?(ctx.company, ctx.member)

    assert {:ok, import_run} = export_and_stage_import_as(ctx, import_account)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)
    imported_importer = People.get_person!(import_account, imported_company)

    assert imported_importer.email == ctx.member.email
    assert Company.is_owner?(imported_company, imported_importer)
  end

  test "run/1 creates an owner person when the importer was not in the package", ctx do
    import_account =
      Operately.PeopleFixtures.account_fixture(%{
        full_name: "Destination Importer",
        email: "destination-importer-#{System.unique_integer([:positive])}@example.com"
      })

    ctx = Factory.add_company(ctx, :destination_company, import_account, name: "Destination Company")

    assert {:ok, import_run} = export_and_stage_import_as(ctx, import_account)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)
    imported_importer = People.get_person!(import_account, imported_company)

    assert imported_importer.full_name == import_account.full_name
    assert imported_importer.email == import_account.email
    assert Company.is_owner?(imported_company, imported_importer)
  end

  test "run/1 keeps owner finalization idempotent when the importer is already an owner", ctx do
    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)
    imported_importer = People.get_person!(ctx.account, imported_company)

    assert Company.is_owner?(imported_company, imported_importer)
    assert owner_group_membership_count(imported_company, imported_importer) == 1
    assert personal_owner_binding_count(imported_company, imported_importer) == 1
  end

  test_with_mock "canceling an imported author's invitation preserves their work", ctx, PersonalInvitation, [:passthrough], [enabled?: fn -> true end] do
    ctx =
      ctx
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space, creator: :member)

    assert {:ok, run} = export_and_stage_import(ctx)
    assert {:ok, completed} = Importer.run(run)
    company = Repo.get!(Company, completed.company_id)
    owner = People.get_person!(ctx.account, company)
    author = People.get_person_by_email(company, ctx.member.email)
    assert {:ok, link} = InviteLinks.get_personal_invite_link_for_person(author.id)

    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(owner, author)
    assert Repo.reload!(author).suspended
    refute Repo.reload(link)
    assert Repo.get_by!(Project, company_id: company.id, name: ctx.project.name).creator_id == author.id
  end

  test_with_mock "a pending importer becomes the owner without reserving a second seat", ctx, PersonalInvitation, [:passthrough], [enabled?: fn -> true end] do
    ctx = Factory.add_account(ctx, :importer)
    person = Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: ctx.importer.email, full_name: "Source name"})
    {:ok, _} = PersonalInvitation.create(ctx.creator, person, :manual)

    assert {:ok, run} = export_and_stage_import_as(ctx, ctx.importer)
    assert {:ok, completed} = Importer.run(run)
    company = Repo.get!(Company, completed.company_id)
    owner = People.get_person_by_email(company, ctx.importer.email)
    assert owner.account_id == ctx.importer.id
    assert owner.full_name == person.full_name
    assert Company.is_owner?(company, owner)
    assert Enum.map(Operately.Billing.list_alert_recipients(company), & &1.id) == [owner.id]
  end

  test_with_mock "unusable addresses do not block imports or receive another person's role", ctx, PersonalInvitation, [:passthrough], [enabled?: fn -> true end] do
    ctx = Factory.add_account(ctx, :importer)

    for email <- [nil, "duplicate@example.com", "DUPLICATE@example.com", ctx.importer.email, String.upcase(ctx.importer.email)] do
      Operately.PeopleFixtures.person_fixture(%{company_id: ctx.company.id, email: email})
    end

    assert {:ok, run} = export_and_stage_import_as(ctx, ctx.importer)
    assert {:ok, completed} = Importer.run(run)
    company = Repo.get!(Company, completed.company_id)
    owner = People.get_person!(ctx.importer, company)
    assert owner.full_name == ctx.importer.full_name
    assert Repo.aggregate(from(p in Person, where: p.company_id == ^company.id and p.suspended), :count) == 5
    creator_email = ctx.creator.email
    assert_received {:email, %{to: [{_, ^creator_email}]}}
    refute_received {:email, _}
  end

  test_with_mock "restoring a suspended import invites the same person at their account address", ctx, PersonalInvitation, [:passthrough], [enabled?: fn -> true end] do
    ctx = Factory.add_company_member(ctx, :member)
    {:ok, _} = People.update_person(ctx.member, %{suspended: true, suspended_at: DateTime.utc_now(:second), email: "outdated@example.com"})

    assert {:ok, run} = export_and_stage_import(ctx)
    assert {:ok, completed} = Importer.run(run)
    company = Repo.get!(Company, completed.company_id)
    owner = People.get_person!(ctx.account, company)
    member = Repo.get_by!(Person, company_id: company.id, suspended: true)
    assert {:error, :not_found} = InviteLinks.get_personal_invite_link_for_person(member.id)

    assert {:ok, restored} = Operately.Operations.CompanyMemberRestoring.run(owner, company, member)
    refute restored.account_id
    assert {:ok, link} = InviteLinks.get_personal_invite_link_for_person(member.id)
    assert link.invited_email == ctx.member.email
    assert link.intended_account_id == ctx.member.account_id
  end

  test_with_mock "only the importer joins immediately and other imported people get individual invitations", ctx, PersonalInvitation, [:passthrough], [enabled?: fn -> true end] do
    ctx = ctx |> Factory.add_company_member(:member, has_open_invitation: false) |> Factory.add_outside_collaborator(:guest, :creator)
    # The source company also emailed the guest when we set up the export.
    source_email = ctx.guest.email
    assert_received {:email, %{to: [{_, ^source_email}]}}
    email = "new-guest@example.com"

    assert {:ok, run} = export_and_stage_import(ctx, fn package ->
      package
      |> replace_account_email(ctx.guest.account_id, email, ctx.guest.full_name)
      |> replace_person_email(ctx.guest.id, email, ctx.guest.full_name)
    end)
    assert {:ok, completed} = Importer.run(run)
    company = Repo.get!(Company, completed.company_id)
    owner = People.get_person!(ctx.account, company)
    assert owner_group_membership_count(company, owner) == 1
    refute People.get_account_by_email(email)
    for address <- [ctx.member.email, email] do
      person = People.get_person_by_email(company, address)
      refute person.account_id
      assert {:ok, link} = InviteLinks.get_personal_invite_link_for_person(person.id)
      assert link.author_id == owner.id
      assert_received {:email, %{to: [{_, ^address}], text_body: body}}
      assert body =~ link.token
    end
    refute_received {:email, _}
  end

  test "run/1 emails imported people, excludes the importer, and creates invite links for newly created accounts", ctx do
    ctx =
      ctx
      # This account has already logged in, so import should treat it as reusable
      # without issuing a fresh personal invite link.
      |> Factory.add_company_member(:member, has_open_invitation: false)
      |> Factory.add_company_member(:new_member)
      |> Factory.add_outside_collaborator(:guest, :creator)

    imported_new_member_email = "imported-member-#{System.unique_integer([:positive])}@example.com"
    imported_new_member_name = "Imported #{ctx.new_member.full_name}"
    imported_guest_email = "imported-guest-#{System.unique_integer([:positive])}@example.com"
    imported_guest_name = "Imported #{ctx.guest.full_name}"

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               package
               |> replace_account_email(ctx.new_member.account_id, imported_new_member_email, imported_new_member_name)
               |> replace_person_email(ctx.new_member.id, imported_new_member_email, imported_new_member_name)
               |> replace_account_email(ctx.guest.account_id, imported_guest_email, imported_guest_name)
               |> replace_person_email(ctx.guest.id, imported_guest_email, imported_guest_name)
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_company = Repo.get!(Company, completed_run.company_id)
    imported_creator = People.get_person!(ctx.account, imported_company)
    imported_member = Repo.get_by!(Person, company_id: imported_company.id, email: ctx.member.email)
    imported_new_member = Repo.get_by!(Person, company_id: imported_company.id, email: imported_new_member_email)
    imported_guest = Repo.get_by!(Person, company_id: imported_company.id, email: imported_guest_email)

    login_url = WebPaths.login_path() |> WebPaths.to_url()
    {:ok, new_member_invite_link} = InviteLinks.get_personal_invite_link_for_person(imported_new_member.id)
    {:ok, invite_link} = InviteLinks.get_personal_invite_link_for_person(imported_guest.id)
    new_member_invite_url = WebPaths.join_path(new_member_invite_link.token) |> WebPaths.to_url()
    invite_url = WebPaths.join_path(invite_link.token) |> WebPaths.to_url()

    assert new_member_invite_link.author_id == imported_creator.id
    assert invite_link.author_id == imported_creator.id

    importer_short_name = Person.short_name(imported_creator)

    # Reused accounts should be notified without getting a fresh personal invite link.
    assert {:error, :not_found} = InviteLinks.get_personal_invite_link_for_person(imported_member.id)

    member_email = imported_member.email
    new_member_email = imported_new_member.email
    guest_email = imported_guest.email
    creator_email = ctx.creator.email

    # Existing destination accounts get the standard "added to company" email path.
    assert_received {:email, %{to: [{_, ^member_email}], text_body: member_text_body}}
    assert member_text_body =~ importer_short_name
    assert member_text_body =~ "added you as a company member"
    assert member_text_body =~ login_url
    refute String.contains?(member_text_body, "/join?token=")

    # Newly created company members get the first-login invite path too.
    assert_received {:email, %{to: [{_, ^new_member_email}], text_body: new_member_text_body}}
    assert new_member_text_body =~ importer_short_name
    assert new_member_text_body =~ "invited you to join #{imported_company.name}"
    assert new_member_text_body =~ new_member_invite_url

    # Newly created destination accounts get the first-login invite path.
    assert_received {:email, %{to: [{_, ^guest_email}], text_body: guest_text_body}}
    assert guest_text_body =~ importer_short_name
    assert guest_text_body =~ "outside collaborator"
    assert guest_text_body =~ invite_url

    # The importer already knows about the transfer and should not be emailed.
    refute_received {:email, %{to: [{_, ^creator_email}]}}
  end

  test "run/1 imports activities, preserves missing content ids, and clears untranslated comment_thread_id", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    create_transfer_activity!(ctx.creator, :project_champion_updating, %{
      company_id: ctx.company.id,
      space_id: ctx.space.id,
      project_id: ctx.project.id,
      old_champion_id: ctx.creator.id,
      new_champion_id: ctx.member.id
    })

    missing_champion_id = Ecto.UUID.generate()
    missing_comment_thread_id = Ecto.UUID.generate()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               activity = activity_row!(package, "project_champion_updating")

               Transfers.update_row(package, "activities", activity["id"], fn row ->
                 row
                 |> Map.put("comment_thread_id", missing_comment_thread_id)
                 |> put_in(["content", "new_champion_id"], missing_champion_id)
               end)
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_project = Repo.get_by!(Project, company_id: completed_run.company_id, name: ctx.project.name)

    imported_activity =
      Repo.one!(
        from a in Activity,
          where: a.action == "project_champion_updating",
          where: fragment("? ->> 'company_id' = ?", a.content, ^completed_run.company_id)
      )

    assert imported_activity.comment_thread_id == nil
    assert imported_activity.content["project_id"] == imported_project.id
    assert imported_activity.content["new_champion_id"] == missing_champion_id
  end

  test "rejects an export with stale resource activity before importing company data", ctx do
    Operately.ActivitiesFixtures.activity_fixture(
      author_id: ctx.creator.id,
      action: "resource_hub_document_created",
      content: %{"company_id" => ctx.company.id, "node_id" => Ecto.UUID.generate()}
    )

    assert {:ok, import_run} = export_and_stage_import(ctx)
    company_count = Repo.aggregate(Company, :count)
    assert :ok = Operately.CompanyTransfers.ImportWorker.perform(%Oban.Job{args: %{"import_run_id" => import_run.id}})

    failed = Repo.reload!(import_run)
    assert failed.status == :failed
    assert [%{"code" => "unsupported_resource_activities"}] = failed.validation_errors
    assert failed.error_message == "This export contains activity for deleted Docs & Files items. Update the source installation and export the company again."
    assert Repo.aggregate(Company, :count) == company_count
  end

  test "rejects a legacy project discussion export before importing a company", ctx do
    alias Operately.Comments.CommentThread
    alias Operately.CompanyTransfers.ImportWorker

    ctx = ctx |> Factory.add_space(:space) |> Factory.add_project(:project, :space)
    thread_id = Ecto.UUID.generate()
    list = Repo.insert!(%SubscriptionList{parent_id: thread_id, parent_type: :comment_thread})

    Repo.insert!(%CommentThread{
      id: thread_id,
      parent_id: ctx.project.id,
      parent_type: :project,
      author_id: ctx.creator.id,
      subscription_list_id: list.id,
      title: "Project discussion",
      message: Operately.Support.RichText.rich_text("Legacy discussion")
    })

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               put_in(package, ["manifest", "operately_version"], "1.0.0")
             end)

    company_count = Repo.aggregate(Company, :count)

    assert :ok = ImportWorker.perform(%Oban.Job{args: %{"import_run_id" => import_run.id}})

    failed = Repo.reload!(import_run)
    assert failed.status == :failed
    assert failed.manifest_summary["operately_version"] == "1.0.0"
    assert [%{"code" => "unsupported_project_discussions"}] = failed.validation_errors
    assert Repo.aggregate(Company, :count) == company_count
  end

  test "restores a migrated company when a goal discussion edit outlived its creation activity", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.Goals.add_legacy_goal_discussion(:thread, :goal)

    creation = Repo.get!(Activity, ctx.thread.parent_id)
    Repo.insert!(%Activity{
      action: "goal_discussion_editing",
      author_id: ctx.creator.id,
      content: %{"company_id" => ctx.company.id, "space_id" => ctx.space.id, "goal_id" => ctx.goal.id, "activity_id" => creation.id}
    })
    Repo.delete!(creation)
    :ok = Operately.Data.Change125MigratePublishedGoalDiscussions.run()

    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, imported} = Importer.run(import_run)
    goal = Repo.get_by!(Goal, company_id: imported.company_id, name: ctx.goal.name)
    edit = Repo.one!(from a in Activity, where: a.action == "discussion_editing" and a.content["goal_id"] == ^goal.id)
    assert edit.content["activity_id"] == creation.id
    refute Map.has_key?(edit.content, "discussion_id")
  end

  test "run/1 imports messages with their translated board, project, and goal owners", ctx do
    alias Operately.Messages.{Message, MessagesBoard}

    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_messages_board(:board, :space, name: "Team discussions")
      |> Factory.add_message(:space_message, :board)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:project_discussion, :project)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_discussion(:goal_discussion, :goal)
      |> Factory.add_comment(:reply, :goal_discussion)

    {:ok, _} = Operately.Operations.DiscussionEditing.run(ctx.creator, ctx.goal_discussion, %{title: "Edited goal discussion"})

    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, imported} = Importer.run(import_run)

    space = Repo.get_by!(Operately.Groups.Group, company_id: imported.company_id, name: ctx.space.name)
    board = Repo.get_by!(MessagesBoard, space_id: space.id, name: ctx.board.name)
    project = Repo.get_by!(Project, company_id: imported.company_id, name: ctx.project.name)
    goal = Repo.get_by!(Goal, company_id: imported.company_id, name: ctx.goal.name)

    assert Repo.get_by!(Message, messages_board_id: board.id).title == ctx.space_message.title
    discussion = Repo.get_by!(Message, project_id: project.id)
    assert discussion.title == ctx.project_discussion.title
    goal_discussion = Repo.get_by!(Message, goal_id: goal.id)
    assert goal_discussion.title == "Edited goal discussion"
    assert Repo.get_by!(Operately.Updates.Comment, entity_type: :message, entity_id: goal_discussion.id).content == ctx.reply.content

    for action <- ["goal_discussion_creation", "discussion_editing", "discussion_comment_submitted"] do
      event = Repo.one!(from a in Activity, where: a.action == ^action and a.content["goal_id"] == ^goal.id)
      assert event.content["discussion_id"] == goal_discussion.id
    end

    activity = Repo.one!(from a in Activity, where: a.action == "project_discussion_submitted" and a.content["project_id"] == ^project.id)
    assert activity.content["discussion_id"] == discussion.id
  end

  test "run/1 restores published project and goal discussions after their author is removed", ctx do
    alias Operately.Messages.Message

    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_company_member(:author, has_open_invitation: true)

    ctx = Factory.add_goal(ctx, :goal, :space)
    goal_discussion = Operately.MessagesFixtures.message_fixture(ctx.author.id, nil, goal_id: ctx.goal.id)
    discussion = Operately.MessagesFixtures.message_fixture(ctx.author.id, nil, project_id: ctx.project.id)
    assert {:ok, _} = Operately.Operations.CompanyMemberRemoving.run(ctx.creator, ctx.author)
    assert Repo.reload!(discussion).author_id == nil

    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, imported} = Importer.run(import_run)

    project = Repo.get_by!(Project, company_id: imported.company_id, name: ctx.project.name)
    restored = Repo.get_by!(Message, project_id: project.id)
    assert %{author_id: nil, state: :published} = restored
    assert restored.title == discussion.title
    assert restored.body == discussion.body

    goal = Repo.get_by!(Goal, company_id: imported.company_id, name: ctx.goal.name)
    assert %Message{author_id: nil, state: :published, title: title} = Repo.get_by!(Message, goal_id: goal.id)
    assert title == goal_discussion.title
  end

  test "run/1 fails when a message author_id cannot be translated", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_messages_board(:board, :space)
      |> Factory.add_message(:message, :board)

    missing_author_id = Ecto.UUID.generate()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               Transfers.update_row(package, "messages", ctx.message.id, &Map.put(&1, "author_id", missing_author_id))
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:missing_reference_translation, "messages", "author_id", "people", ^missing_author_id}} = Importer.run(import_run)
  end

  test "imported check-in readings reference the imported target and source KPI", ctx do
    ctx = ctx |> Factory.add_space(:space) |> Factory.add_goal(:goal, :space, targets: [])
    kpi = Operately.KpisFixtures.kpi_fixture(ctx.creator, space_id: ctx.space.id)
    entry = Operately.KpisFixtures.kpi_entry_fixture(ctx.creator, kpi, period: ~D[2026-10-01], value: 120)

    ctx
    |> Factory.add_goal_target(:target, :goal, kpi_id: kpi.id, baseline_period: entry.period)
    |> Factory.add_goal_update(:update, :goal, :creator)

    assert {:ok, run} = export_and_stage_import(ctx)
    assert {:ok, run} = CompanyTransfers.mark_import_run_running(run)
    assert {:ok, imported} = Importer.run(run)
    goal = Repo.get_by!(Goal, company_id: imported.company_id, name: ctx.goal.name)
    [target] = Operately.Goals.list_targets(goal.id)
    [snapshot] = Repo.get_by!(Update, goal_id: goal.id).targets

    assert snapshot.value == 120
    assert snapshot.kpi_id == target.kpi_id
    assert snapshot.kpi_id != kpi.id
    assert snapshot.id == target.id
  end

  test "run/1 fails when a goal update author_id cannot be translated", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_update(:goal_update, :goal, :creator)

    missing_author_id = Ecto.UUID.generate()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               Transfers.update_row(package, "goal_updates", ctx.goal_update.id, &Map.put(&1, "author_id", missing_author_id))
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:missing_reference_translation, "goal_updates", "author_id", "people", ^missing_author_id}} = Importer.run(import_run)
  end

  test "run/1 clears goal update acknowledgment fields when acknowledged_by_id cannot be translated", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:reviewer)
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_goal_update(:goal_update, :goal, :creator)
      |> Factory.acknowledge_goal_update(:goal_update, :reviewer)

    missing_acknowledger_id = Ecto.UUID.generate()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               Transfers.update_row(package, "goal_updates", ctx.goal_update.id, &Map.put(&1, "acknowledged_by_id", missing_acknowledger_id))
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_goal =
      Repo.one!(
        from g in Goal,
          join: s in assoc(g, :group),
          where: s.company_id == ^completed_run.company_id,
          where: g.name == ^ctx.goal.name
      )

    imported_update = Repo.get_by!(Update, goal_id: imported_goal.id)

    assert imported_update.acknowledged_by_id == nil
    assert imported_update.acknowledged_at == nil
  end

  test "run/1 fails when an activity author_id cannot be translated", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    create_transfer_activity!(ctx.creator, :project_champion_updating, %{
      company_id: ctx.company.id,
      space_id: ctx.space.id,
      project_id: ctx.project.id,
      old_champion_id: ctx.creator.id,
      new_champion_id: ctx.member.id
    })

    missing_author_id = Ecto.UUID.generate()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               activity = activity_row!(package, "project_champion_updating")

               Transfers.update_row(package, "activities", activity["id"], &Map.put(&1, "author_id", missing_author_id))
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:missing_reference_translation, "activities", "author_id", "people", ^missing_author_id}} = Importer.run(import_run)
  end

  test "run/1 fails when an activity access_context_id cannot be translated", ctx do
    ctx =
      ctx
      |> Factory.add_company_member(:member)
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)

    create_transfer_activity!(ctx.creator, :project_champion_updating, %{
      company_id: ctx.company.id,
      space_id: ctx.space.id,
      project_id: ctx.project.id,
      old_champion_id: ctx.creator.id,
      new_champion_id: ctx.member.id
    })

    missing_access_context_id = Ecto.UUID.generate()

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               activity = activity_row!(package, "project_champion_updating")

               Transfers.update_row(package, "activities", activity["id"], &Map.put(&1, "access_context_id", missing_access_context_id))
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)

    assert {:error, {:missing_reference_translation, "activities", "access_context_id", "access_contexts", ^missing_access_context_id}} = Importer.run(import_run)
  end

  test "run/1 uploads blob payloads and rewrites blob references in rich text", ctx do
    ctx =
      ctx
      |> Factory.add_blob(:embedded_blob)
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)

    ctx =
      ctx
      |> Factory.add_document(:document, :hub, content: blob_document(ctx.embedded_blob))

    on_exit(fn ->
      cleanup_blob_storage([ctx.embedded_blob])
    end)

    upload_blob_payload!(ctx.embedded_blob, "embedded payload")

    assert {:ok, export_run} = CompanyTransfers.create_export_run(ctx.company, ctx.account, %{}, dispatch: false)
    assert {:ok, export_run} = CompanyTransfers.mark_export_run_running(export_run)
    assert {:ok, export_run} = Exporter.run(export_run)

    assert {:ok, import_run} =
             CompanyTransfers.create_import_run(
               ctx.account,
               %{
                 package_blob_id: export_run.package_blob_id
               },
               dispatch: false
             )

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_document =
      Repo.one!(
        from d in Document,
          join: n in assoc(d, :node),
          join: h in assoc(n, :resource_hub),
          join: s in assoc(h, :space),
          where: s.company_id == ^completed_run.company_id,
          where: d.name == "Document"
      )

    [imported_blob_id] = Operately.RichContent.Blob.find_ids(imported_document.content)
    imported_blob = Blobs.get_blob!(imported_blob_id)

    assert imported_blob.id != ctx.embedded_blob.id
    assert Repo.get_by!(Operately.Blobs.Attachment, blob_id: imported_blob.id, resource_type: "document", resource_id: imported_document.id)
    assert imported_blob.storage_type == String.to_existing_atom(Application.get_env(:operately, :storage_type))
    assert completed_run.files_count == 1
    assert File.read!(storage_path(imported_blob)) == "embedded payload"

    [blob_node] = imported_document.content["content"]
    assert blob_node["attrs"]["id"] == WebPaths.blob_id(imported_blob)
    assert blob_node["attrs"]["src"] == Blob.url(imported_blob)

    _ = File.rm(storage_path(imported_blob))
  end

  test "run/1 copies resource file names from the related node when the file name is blank", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_file(:file, :hub)

    assert {:ok, import_run} =
             export_and_stage_import(ctx, fn package ->
               package
               |> Transfers.update_row("resource_files", ctx.file.id, &Map.put(&1, "name", nil))
               |> Transfers.update_row("resource_nodes", ctx.file.node_id, &Map.put(&1, "name", "Launch artwork"))
             end)

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_file = imported_resource_file!(completed_run.company_id)

    assert imported_file.name == "Launch artwork"
  end

  test "run/1 round-trips document versions including historical-only blobs", ctx do
    ctx =
      ctx
      |> Factory.add_blob(:historical_blob)
      |> Factory.add_company_member(:editor)
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub, name: "Versioned Doc", content: %{"type" => "doc", "content" => []})

    on_exit(fn ->
      cleanup_blob_storage([ctx.historical_blob])
    end)

    upload_blob_payload!(ctx.historical_blob, "historical-only payload")

    # Fixture already creates version 1 for published documents; replace history
    # with the export/import shapes this test exercises.
    from(v in DocumentVersion, where: v.document_id == ^ctx.document.id)
    |> Repo.delete_all()

    assert {:ok, _} =
             Operately.ResourceHubs.create_document_version(%{
               document_id: ctx.document.id,
               version_number: 1,
               title: "Baseline title",
               content: %{"type" => "doc", "content" => []},
               editor_id: nil,
               origin: :migration,
               inserted_at: ~U[2024-01-01 10:00:00Z]
             })

    assert {:ok, _} =
             Operately.ResourceHubs.create_document_version(%{
               document_id: ctx.document.id,
               version_number: 2,
               title: "Edited title",
               content: blob_document(ctx.historical_blob),
               editor_id: ctx.editor.id,
               origin: :edited,
               inserted_at: ~U[2024-01-02 11:00:00Z]
             })

    assert {:ok, _} =
             Operately.ResourceHubs.create_document_version(%{
               document_id: ctx.document.id,
               version_number: 3,
               title: "Restored title",
               content: %{"type" => "doc", "content" => []},
               editor_id: ctx.editor.id,
               origin: :restored,
               restored_from_version_number: 1,
               inserted_at: ~U[2024-01-03 12:00:00Z]
             })

    {:ok, document} =
      ctx.document
      |> Ecto.Changeset.change(%{current_version: 3, public_token: "original-public-link"})
      |> Repo.update()

    ctx = Map.put(ctx, :document, document)

    assert {:ok, export_run} = CompanyTransfers.create_export_run(ctx.company, ctx.account, %{}, dispatch: false)
    assert {:ok, export_run} = CompanyTransfers.mark_export_run_running(export_run)
    assert {:ok, export_run} = Exporter.run(export_run)

    assert {:ok, import_run} =
             CompanyTransfers.create_import_run(
               ctx.account,
               %{
                 package_blob_id: export_run.package_blob_id
               },
               dispatch: false
             )

    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_document =
      Repo.one!(
        from d in Document,
          join: n in assoc(d, :node),
          join: h in assoc(n, :resource_hub),
          join: s in assoc(h, :space),
          where: s.company_id == ^completed_run.company_id,
          where: d.name == "Versioned Doc"
      )

    assert imported_document.current_version == 3
    assert imported_document.public_token == nil
    assert imported_document.id != ctx.document.id

    imported_versions =
      from(v in DocumentVersion,
        where: v.document_id == ^imported_document.id,
        order_by: [asc: v.version_number]
      )
      |> Repo.all()

    assert length(imported_versions) == 3
    assert Enum.map(imported_versions, & &1.version_number) == [1, 2, 3]
    assert Enum.map(imported_versions, & &1.origin) == [:migration, :edited, :restored]
    assert Enum.at(imported_versions, 2).restored_from_version_number == 1
    assert Enum.at(imported_versions, 0).editor_id == nil
    assert Enum.at(imported_versions, 1).editor_id != nil
    assert Enum.at(imported_versions, 1).editor_id != ctx.editor.id

    [imported_blob_id] = Operately.RichContent.Blob.find_ids(Enum.at(imported_versions, 1).content)
    imported_blob = Blobs.get_blob!(imported_blob_id)

    assert imported_blob.id != ctx.historical_blob.id
    assert Repo.get_by!(Operately.Blobs.Attachment, blob_id: imported_blob.id, resource_type: "document_version", resource_id: Enum.at(imported_versions, 1).id)
    refute Repo.get_by(Operately.Blobs.Attachment, blob_id: imported_blob.id, resource_type: "document")
    assert File.read!(storage_path(imported_blob)) == "historical-only payload"

    _ = File.rm(storage_path(imported_blob))
  end

  test "run/1 round-trips inline threads, messages, and reactions with translated references", ctx do
    ctx =
      ctx
      |> Factory.add_space(:space)
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub, content: Operately.Support.RichText.rich_text("Hello world"))
      |> Factory.add_inline_thread(:thread, :document, from: 1, to: 6, quote: "Hello")

    {:ok, thread} = Operately.Operations.InlineThreadReplying.run(ctx.creator, ctx.thread, Operately.Support.RichText.rich_text("Reply"))
    {:ok, thread} = Operately.Operations.InlineThreadResolving.run(ctx.creator, thread)
    ctx = ctx |> Map.put(:message, hd(thread.messages)) |> Factory.add_reactions(:reaction, :message)

    assert {:ok, import_run} = export_and_stage_import(ctx)
    assert {:ok, import_run} = CompanyTransfers.mark_import_run_running(import_run)
    assert {:ok, completed_run} = Importer.run(import_run)

    imported_author = Repo.get_by!(Person, company_id: completed_run.company_id, email: ctx.creator.email)

    imported_thread =
      Operately.Comments.InlineThread.get!(:system,
        author_id: imported_author.id,
        opts: Operately.Comments.InlineThread.read_options()
      )

    assert imported_thread.id != thread.id
    assert imported_thread.resource_id != ctx.document.id
    assert imported_thread.document.author_id == imported_author.id
    assert imported_thread.resolved_by_id == imported_author.id
    assert imported_thread.resolved_at == thread.resolved_at
    assert imported_thread.anchor == thread.anchor
    assert Enum.sort(Enum.map(imported_thread.messages, & &1.content)) == Enum.sort(Enum.map(thread.messages, & &1.content))

    for message <- imported_thread.messages do
      refute message.id in Enum.map(thread.messages, & &1.id)
      assert message.entity_type == :inline_thread
      assert message.entity_id == imported_thread.id
      assert message.author_id == imported_author.id
    end

    [reaction] = Enum.flat_map(imported_thread.messages, & &1.reactions)
    assert reaction.id != ctx.reaction.id
    assert reaction.person_id == imported_author.id
    assert reaction.entity_id in Enum.map(imported_thread.messages, & &1.id)
  end

  defp export_and_stage_import(ctx, mutate_package \\ & &1) do
    export_and_stage_import_as(ctx, ctx.account, mutate_package)
  end

  defp export_and_stage_import_as(ctx, account, mutate_package \\ & &1) do
    package = export_package(ctx, mutate_package)
    stage_import(account, package)
  end

  defp owner_group_membership_count(%Company{} = company, %Person{} = person) do
    owner_group = Access.get_group!(company_id: company.id, tag: :full_access)

    Repo.aggregate(
      from(m in GroupMembership,
        where: m.group_id == ^owner_group.id,
        where: m.person_id == ^person.id
      ),
      :count,
      :id
    )
  end

  defp personal_owner_binding_count(%Company{} = company, %Person{} = person) do
    context = Access.get_context!(company_id: company.id)
    person_group = Access.get_group!(person_id: person.id)

    Repo.aggregate(
      from(b in Binding,
        where: b.context_id == ^context.id,
        where: b.group_id == ^person_group.id,
        where: b.access_level == ^Binding.full_access()
      ),
      :count,
      :id
    )
  end

  defp export_package(ctx, mutate_package) do
    assert {:ok, export_run} = CompanyTransfers.create_export_run(ctx.company, ctx.account, %{}, dispatch: false)
    assert {:ok, export_run} = CompanyTransfers.mark_export_run_running(export_run)
    assert {:ok, export_run} = Exporter.run(export_run)

    # Download blob to read and mutate package
    export_run = Repo.preload(export_run, :package_blob)
    temp_export_path = Path.join(System.tmp_dir!(), "export_#{export_run.id}.zip")
    :ok = Operately.Blobs.download_blob_to_file(export_run.package_blob, temp_export_path)

    package =
      temp_export_path
      |> Archive.read_entry!("data.json")
      |> Jason.decode!()
      |> mutate_package.()

    File.rm!(temp_export_path)
    package
  end

  defp stage_import(account, package) do
    assert {:ok, import_run} = CompanyTransfers.create_import_run(account, %{}, dispatch: false)
    assert {:ok, import_run, workspace} = CompanyTransfers.prepare_import_workspace(import_run)
    _json_meta = PackageJson.write!(workspace.json_path, package)

    Operately.Support.CompanyTransfer.Helpers.upload_import_artifacts_as_blobs(import_run, workspace, account)
  end

  defp replace_company_short_id(package, short_id) do
    package
    |> update_in(["tables"], fn tables ->
      Enum.map(tables, fn table ->
        if table["name"] == "companies" do
          update_in(table, ["rows"], fn rows ->
            Enum.map(rows, &Map.put(&1, "short_id", short_id))
          end)
        else
          table
        end
      end)
    end)
    |> put_in(["manifest", "source_company", "short_id"], short_id)
  end

  defp add_stale_project_workflow_fields(package) do
    package
    |> Map.update!("tables", fn tables ->
      Enum.map(tables, fn
        %{"name" => "projects"} = table ->
          Map.update!(table, "rows", fn rows ->
            Enum.map(rows, fn row ->
              refute Map.has_key?(row, "task_statuses")
              refute Map.has_key?(row, "tasks_kanban_state")
              Map.merge(row, %{"task_statuses" => [], "tasks_kanban_state" => %{}})
            end)
          end)

        table -> table
      end)
    end)
  end

  defp add_unknown_company_column(package, column, value) do
    update_in(package, ["tables"], fn tables ->
      Enum.map(tables, fn table ->
        if table["name"] == "companies" do
          update_in(table, ["rows"], fn rows ->
            Enum.map(rows, &Map.put(&1, column, value))
          end)
        else
          table
        end
      end)
    end)
  end

  defp replace_account_email(package, account_id, email, full_name) do
    update_in(package, ["tables"], fn tables ->
      Enum.map(tables, fn table ->
        if table["name"] == "accounts" do
          update_in(table, ["rows"], fn rows ->
            Enum.map(rows, fn row ->
              if row["id"] == account_id do
                row
                |> Map.put("email", email)
                |> Map.put("full_name", full_name)
              else
                row
              end
            end)
          end)
        else
          table
        end
      end)
    end)
  end

  defp replace_person_email(package, person_id, email, full_name) do
    update_in(package, ["tables"], fn tables ->
      Enum.map(tables, fn table ->
        if table["name"] == "people" do
          update_in(table, ["rows"], fn rows ->
            Enum.map(rows, fn row ->
              if row["id"] == person_id do
                row
                |> Map.put("email", email)
                |> Map.put("full_name", full_name)
              else
                row
              end
            end)
          end)
        else
          table
        end
      end)
    end)
  end

  defp unique_short_id do
    1_000_000 + System.unique_integer([:positive])
  end

  defp blob_document(blob) do
    %{
      "type" => "doc",
      "content" => [
        %{
          "type" => "blob",
          "attrs" => %{
            "id" => WebPaths.blob_id(blob),
            "src" => Blob.url(blob),
            "title" => blob.filename,
            "filetype" => blob.content_type
          }
        }
      ]
    }
  end

  defp upload_blob_payload!(blob, content) do
    source_path = Path.join(System.tmp_dir!(), "blob-payload-#{blob.id}")
    File.write!(source_path, content)
    {:ok, blob} = Blobs.update_blob(blob, %{size: byte_size(content)})
    assert {:ok, _blob} = BlobIO.upload_to_blob(blob, source_path)
    File.rm!(source_path)
  end

  defp cleanup_blob_storage(blobs) do
    Enum.each(blobs, fn blob ->
      _ = File.rm(storage_path(blob))
    end)
  end

  defp imported_resource_file!(company_id) do
    Repo.one!(
      from f in ResourceHubFile,
        join: n in assoc(f, :node),
        join: h in assoc(n, :resource_hub),
        join: s in assoc(h, :space),
        where: s.company_id == ^company_id
    )
  end

  defp create_zip_with_duplicate_data_json!(zip_path) do
    {:ok, {_name, archive}} =
      :zip.create(~c"duplicate-data-json.zip", [{~c"data.json", "{}"}, {~c"data.json", "{}"}], [:memory])

    File.write!(zip_path, archive)
  end

  defp storage_path(%Blob{} = blob) do
    Path.join("/media", Blob.path(blob))
  end

  defp create_transfer_activity!(author, action, content) do
    multi =
      Ecto.Multi.new()
      |> Activities.insert_sync(author.id, action, fn _ -> content end, include_notification: false)

    {:ok, %{updated_activity: activity}} = Repo.transaction(multi)
    activity
  end

  defp activity_row!(package, action) do
    package
    |> Map.fetch!("tables")
    |> Enum.find(&(&1["name"] == "activities"))
    |> Map.get("rows", [])
    |> Enum.find(&(&1["action"] == action))
    |> case do
      nil -> raise "Activity #{inspect(action)} not found in package"
      row -> row
    end
  end

  defp with_package_limits(limits, fun) do
    original = Application.get_env(:operately, Limits)

    defaults = %{
      max_json_size_bytes: 1_000_000_000,
      max_zip_size_bytes: 1_000_000_000,
      max_extracted_file_size_bytes: 1_000_000_000,
      max_files_count: 1_000_000,
      max_rows_count: 1_000_000,
      max_tables_count: 1_000
    }

    merged_limits = Map.merge(defaults, Map.new(limits))
    Application.put_env(:operately, Limits, merged_limits)

    try do
      fun.()
    after
      if original == nil do
        Application.delete_env(:operately, Limits)
      else
        Application.put_env(:operately, Limits, original)
      end
    end
  end

  defp stage_package_blob(import_run, account, package_path) do
    {:ok, package_blob} =
      Operately.Blobs.create_blob(%{
        purpose: :company_transfer_import_artifact,
        account_id: account.id,
        status: :pending,
        filename: Path.basename(package_path),
        size: File.stat!(package_path).size,
        content_type: "application/zip"
      })

    {:ok, package_blob} = BlobIO.upload_to_blob(package_blob, package_path)
    CompanyTransfers.update_import_run(import_run, %{package_blob_id: package_blob.id})
  end
end
