defmodule Operately.RichContent.ResourceLinkResolver do
  @moduledoc """
  Resolves resource titles for authenticated rich-text rendering.
  Missing, inaccessible, deleted, and unsupported resources are omitted.
  """

  use Gettext, backend: OperatelyWeb.Gettext

  import Ecto.Query, only: [from: 2]

  alias Operately.Goals.Goal
  alias Operately.Groups.Group
  alias Operately.Messages.Message
  alias Operately.People.Person
  alias Operately.ProjectTemplates
  alias Operately.ProjectTemplates.ProjectTemplate
  alias Operately.Projects.{Milestone, Project}
  alias Operately.Repo
  alias Operately.ResourceHubs.{Document, File, Folder, Link}
  alias Operately.RichContent.ResourceLinks
  alias Operately.Tasks.Task
  alias OperatelyWeb.Api.Helpers

  @supported_types ResourceLinks.types()
  @template_child_types [:template_task, :template_milestone, :template_folder]
  @max_unique_refs 100

  def max_unique_refs, do: @max_unique_refs

  def resolve(person, company, resources) when is_list(resources) do
    resources
    |> normalize_refs()
    |> Enum.uniq_by(&elem(&1, 1))
    |> Enum.take(@max_unique_refs)
    |> resolve_titles(person, company)
  end

  def resolve(_person, _company, _resources), do: []

  def resolve_all(person, company, resources) do
    resources
    |> Enum.uniq()
    |> normalize_refs()
    |> resolve_titles(person, company)
  end

  defp normalize_refs(resources) do
    Enum.flat_map(resources, fn
      %{type: type, id: id} = ref when type in @supported_types and is_binary(id) and id != "" ->
        case ResourceLinks.decode_ref(ref) do
          {:ok, decoded} -> [{ref, decoded}]
          :error -> []
        end

      _ ->
        []
    end)
  end

  defp resolve_titles(refs, person, company) do
    decoded = Enum.map(refs, &elem(&1, 1))
    resources = load_resources(decoded, person, company)

    Enum.flat_map(refs, fn {original, ref} ->
      case title(ref, resources) do
        title when is_binary(title) and title != "" -> [Map.put(original, :title, title)]
        _ -> []
      end
    end)
  end

  defp load_resources(refs, person, company) do
    {template_children, resources} = Enum.split_with(refs, &(&1.type in @template_child_types))
    template_children = Enum.filter(template_children, &match?(%{scope: %{template_id: _}}, &1))
    template_refs = Enum.map(template_children, &%{type: :project_template, id: &1.scope.template_id})

    loaded =
      (resources ++ template_refs)
      |> Enum.group_by(& &1.type)
      |> Enum.flat_map(fn {type, refs} -> load_type(type, refs, person, company) end)
      |> Map.new()

    load_template_children(template_children, loaded)
  end

  defp load_type(type, refs, person, company) do
    {schema, matchers} = resource_schema(type, company)
    options = getter_options(type, refs)

    refs
    |> Enum.map(& &1.id)
    |> Enum.uniq()
    |> Enum.chunk_every(@max_unique_refs)
    |> Enum.flat_map(fn ids -> schema.list(person, matchers ++ [opts: [ids: ids] ++ options]) end)
    |> Enum.filter(&visible?(&1, person))
    |> preload_task_context(type, refs)
    |> Enum.map(&{{type, &1.id}, &1})
  end

  defp getter_options(:discussion, _refs), do: [getter_profile: :space_discussion]

  defp getter_options(type, refs) when type in [:project, :goal] do
    if Enum.any?(refs, &(Map.get(&1, :section) == "docs-and-files")), do: [auth_preload: [:resource_hub]], else: []
  end

  defp getter_options(_type, _refs), do: []

  defp preload_task_context(tasks, :task, refs) do
    owners = tasks |> Enum.map(&task_owner_association/1) |> Enum.uniq()
    profile_task? = Enum.any?(refs, &match?(%{scope: %{person_id: _}}, &1))
    legacy_board_task? = Enum.any?(refs, &match?(%{scope: %{default_board_space_id: _}}, &1))
    associations = if profile_task?, do: [:assignees | owners], else: owners
    associations = if legacy_board_task?, do: [:space | associations], else: associations
    Repo.preload(tasks, associations)
  end

  defp preload_task_context(resources, _type, _refs), do: resources

  defp task_owner_association(%Task{project_id: nil}), do: :board
  defp task_owner_association(%Task{}), do: :project

  # A template's children inherit access from the template. Use only the template IDs authorized above.
  defp load_template_children(refs, resources) do
    refs
    |> Enum.filter(&Map.has_key?(resources, {:project_template, &1.scope.template_id}))
    |> Enum.group_by(& &1.type)
    |> Enum.reduce(resources, fn {type, refs}, loaded ->
      refs
      |> Enum.uniq_by(&{&1.id, &1.scope.template_id})
      |> Enum.chunk_every(@max_unique_refs)
      |> Enum.flat_map(fn batch ->
        ids = Enum.map(batch, & &1.id)
        template_ids = Enum.map(batch, & &1.scope.template_id) |> Enum.uniq()
        type |> template_child_query(ids, template_ids) |> Repo.all()
      end)
      |> Enum.reduce(loaded, &Map.put(&2, {type, &1.id}, &1))
    end)
  end

  defp template_child_query(:template_folder, ids, template_ids) do
    from folder in ProjectTemplates.ResourceFolder,
      join: node in assoc(folder, :node),
      where: folder.id in ^ids and node.project_template_id in ^template_ids,
      preload: [node: node]
  end

  defp template_child_query(type, ids, template_ids) do
    schema = %{template_task: ProjectTemplates.Task, template_milestone: ProjectTemplates.Milestone} |> Map.fetch!(type)
    from child in schema, where: child.id in ^ids and child.project_template_id in ^template_ids
  end

  defp title(ref, resources) do
    resource = Map.get(resources, {ref.type, ref.id})
    resource_title(resource, ref, resources)
  end

  defp resource_title(%Task{} = task, ref, _resources) do
    if task_in_scope?(task, Map.get(ref, :scope, %{})) do
      case task do
        %Task{project: %Project{name: name}} -> contextual_title(name, task.name)
        %Task{project_id: nil, board: %{name: name}} -> contextual_title(name, task.name)
        _ -> nil
      end
    end
  end

  defp resource_title(%ProjectTemplates.Task{project_template_id: id} = task, %{scope: %{template_id: id} = scope}, resources) do
    with %ProjectTemplate{name: name} <- Map.get(resources, {:project_template, id}),
         true <- Map.get(scope, :template_milestone_id, task.project_template_milestone_id) == task.project_template_milestone_id do
      contextual_title(name, task.name)
    else
      _ -> nil
    end
  end

  defp resource_title(%ProjectTemplates.Milestone{project_template_id: id, title: title}, %{scope: %{template_id: id}}, _resources), do: title
  defp resource_title(%ProjectTemplates.ResourceFolder{node: %{project_template_id: id}, name: name}, %{scope: %{template_id: id}}, _resources), do: name
  defp resource_title(_resource, %{type: type}, _resources) when type in @template_child_types, do: nil

  defp resource_title(resource, %{section: section}, _resources) do
    case section_label(section, resource) do
      nil -> name(resource)
      label -> contextual_title(name(resource), label)
    end
  end

  defp resource_title(resource, _ref, _resources), do: name(resource)

  defp name(%Person{full_name: name}), do: name
  defp name(%{name: name}), do: name
  defp name(%{title: title}), do: title
  defp name(nil), do: nil

  defp task_in_scope?(%Task{project_id: id}, %{project_id: id}), do: true
  defp task_in_scope?(%Task{milestone_id: id}, %{milestone_id: id}), do: true
  defp task_in_scope?(%Task{space_id: space_id, board_id: board_id}, %{space_id: space_id, board_id: board_id}), do: true
  defp task_in_scope?(%Task{space_id: space_id, board_id: board_id, space: %Group{default_task_board_id: board_id}}, %{default_board_space_id: space_id}), do: true
  defp task_in_scope?(%Task{assignees: assignees}, %{person_id: id}), do: Enum.any?(assignees, &(&1.person_id == id))
  defp task_in_scope?(_task, scope), do: map_size(scope) == 0

  defp section_label("docs-and-files", %ProjectTemplate{}), do: gettext("Docs & Files")
  defp section_label("docs-and-files", %{resource_hub: %Operately.ResourceHubs.ResourceHub{}}), do: gettext("Docs & Files")
  defp section_label("docs-and-files", _resource), do: nil
  # A space's Discussions page remains accessible when its navigation tool is hidden.
  defp section_label("discussions", _resource), do: gettext("Discussions")
  defp section_label("tasks", _resource), do: gettext("Tasks")
  defp section_label("check-ins", _resource), do: gettext("Check-ins")
  defp section_label("activity", _resource), do: gettext("Activity")
  defp section_label("assigned", _resource), do: gettext("Assigned")
  defp section_label("reviewing", _resource), do: gettext("Reviewing")
  defp section_label("paused", _resource), do: gettext("Paused")
  defp section_label("completed", _resource), do: gettext("Completed")
  defp section_label("about", _resource), do: gettext("About")
  defp section_label("work-map", _resource), do: gettext("Work Map")

  defp contextual_title(parent, destination) when is_binary(parent) and parent != "" and is_binary(destination) and destination != "" do
    gettext("%{parent} - %{destination}", parent: parent, destination: destination)
  end

  defp contextual_title(_parent, _destination), do: nil

  defp resource_schema(:project, company), do: {Project, [company_id: company.id]}
  defp resource_schema(:project_template, company), do: {ProjectTemplate, [company_id: company.id]}
  defp resource_schema(:goal, company), do: {Goal, [company_id: company.id]}
  defp resource_schema(:space, company), do: {Group, [company_id: company.id]}
  defp resource_schema(:person, company), do: {Person, [company_id: company.id]}
  defp resource_schema(:task, _company), do: {Task, []}
  defp resource_schema(:milestone, _company), do: {Milestone, []}
  defp resource_schema(:document, _company), do: {Document, []}
  defp resource_schema(:file, _company), do: {File, []}
  defp resource_schema(:link, _company), do: {Link, []}
  defp resource_schema(:folder, _company), do: {Folder, []}
  defp resource_schema(:discussion, _company), do: {Message, []}

  defp visible?(%Message{} = message, person), do: Helpers.check_draft_access(message, person) == {:ok, :allowed}
  defp visible?(_resource, _person), do: true
end
