defmodule Operately.RichContent.ResourceLinks do
  @moduledoc """
  Parses Operately resource URLs on the current instance, including named sections and selected items.
  """

  alias OperatelyWeb.Api.Helpers

  @path_types %{
    "tasks" => :task,
    "projects" => :project,
    "project-templates" => :project_template,
    "goals" => :goal,
    "milestones" => :milestone,
    "discussions" => :discussion,
    "documents" => :document,
    "links" => :link,
    "files" => :file,
    "folders" => :folder,
    "people" => :person,
    "spaces" => :space
  }

  @tabs %{
    project: ~w(tasks check-ins discussions docs-and-files activity),
    goal: ~w(check-ins discussions docs-and-files activity),
    project_template: ~w(tasks discussions docs-and-files),
    person: ~w(assigned reviewing paused completed activity about)
  }

  def types, do: Map.values(@path_types) ++ [:template_task, :template_milestone, :template_folder]

  def decode_ref(%{id: id} = ref) do
    with {:ok, id} <- decode_id(id),
         {:ok, scope} <- decode_scope(Map.get(ref, :scope, %{})) do
      decoded = Map.put(ref, :id, id)
      {:ok, if(map_size(scope) == 0, do: decoded, else: Map.put(decoded, :scope, scope))}
    end
  end

  defp decode_scope(scope) when is_map(scope) do
    Enum.reduce_while(scope, {:ok, %{}}, fn {key, id}, {:ok, decoded} ->
      case decode_id(id) do
        {:ok, id} -> {:cont, {:ok, Map.put(decoded, key, id)}}
        :error -> {:halt, :error}
      end
    end)
  end

  defp decode_scope(_), do: :error

  defp decode_id(id) do
    case Helpers.decode_id(id) do
      {:ok, decoded} when is_binary(decoded) -> {:ok, decoded}
      _ -> :error
    end
  rescue
    ArgumentError -> :error
  end

  @doc "Whether the link label is still a URL rather than a custom label."
  def url_label?(text, href) when is_binary(text) and is_binary(href) do
    normalized_text = normalize_label(text)
    normalized_href = normalize_label(href)
    uri = URI.merge("https://resource-link.invalid", href)
    without_query = uri |> Map.put(:query, nil) |> Map.put(:fragment, nil) |> URI.to_string() |> String.trim_trailing("/")

    normalized_text == normalized_href || normalized_text == without_query || normalized_text == String.trim_trailing(uri.path || "", "/")
  rescue
    ArgumentError -> String.trim(text) == String.trim(href)
  end

  def url_label?(_, _), do: false

  defp normalize_label(value) do
    "https://resource-link.invalid"
    |> URI.merge(String.trim(value))
    |> Map.put(:fragment, nil)
    |> URI.to_string()
    |> String.trim_trailing("/")
  end

  def parse(url, origin) when is_binary(url) and is_binary(origin) do
    with {:ok, uri} <- parse_uri(url),
         :ok <- validate_origin(uri, origin),
         {:ok, ref} <- parse_route(uri) do
      {:ok, ref}
    else
      _ -> :error
    end
  end

  def parse(_, _), do: :error

  defp parse_uri(url) do
    case URI.parse(url) do
      %URI{path: path} = uri when is_binary(path) and path != "" -> {:ok, uri}
      _ -> :error
    end
  end

  defp validate_origin(%URI{host: host} = uri, origin) when is_binary(host) do
    canonical = URI.parse(origin)

    if origin_key(%{uri | scheme: uri.scheme || canonical.scheme}) == origin_key(canonical) do
      :ok
    else
      :error
    end
  end

  defp validate_origin(%URI{scheme: nil, host: nil, path: path}, _origin) when is_binary(path) do
    if String.starts_with?(path, "/") do
      :ok
    else
      :error
    end
  end

  defp validate_origin(_, _), do: :error

  defp origin_key(%URI{scheme: scheme, host: host, port: port}) do
    {scheme, host, port || default_port(scheme)}
  end

  defp default_port("https"), do: 443
  defp default_port("http"), do: 80
  defp default_port(_), do: nil

  defp parse_route(uri) do
    query = query_parameters(uri.query)

    case path_segments(uri.path) do
      [company_id, "spaces", space_id, "boards", board_id] ->
        selected_board_task(company_id, query, %{space_id: space_id, board_id: board_id})

      [company_id, "spaces", space_id, "kanban"] ->
        selected_board_task(company_id, query, %{default_board_space_id: space_id})

      [company_id, "spaces", space_id, section] when section in ["discussions", "work-map"] ->
        {:ok, section_ref(company_id, :space, space_id, section)}

      [company_id, "spaces", space_id, "work-map", "v2"] ->
        {:ok, section_ref(company_id, :space, space_id, "work-map")}

      [company_id, "project-templates", template_id, "milestones", milestone_id] ->
        case query do
          %{"taskId" => task_id} -> {:ok, scoped_ref(company_id, :template_task, task_id, %{template_id: template_id, template_milestone_id: milestone_id})}
          _ -> {:ok, scoped_ref(company_id, :template_milestone, milestone_id, %{template_id: template_id})}
        end

      [company_id, type, resource_id] ->
        with {:ok, resource_type} <- Map.fetch(@path_types, type) do
          {:ok, resource_ref(company_id, resource_type, resource_id, query)}
        end

      _ ->
        :error
    end
  rescue
    ArgumentError -> :error
  end

  defp selected_board_task(company_id, %{"taskId" => task_id}, scope), do: {:ok, scoped_ref(company_id, :task, task_id, scope)}
  defp selected_board_task(_company_id, _query, _scope), do: :error

  defp resource_ref(company_id, :project, project_id, %{"tab" => "tasks", "taskId" => task_id}),
    do: scoped_ref(company_id, :task, task_id, %{project_id: project_id})

  defp resource_ref(company_id, :milestone, milestone_id, %{"taskId" => task_id}),
    do: scoped_ref(company_id, :task, task_id, %{milestone_id: milestone_id})

  defp resource_ref(company_id, :person, person_id, %{"taskId" => task_id} = query) do
    case Map.get(query, "tab", "tasks") do
      "tasks" -> scoped_ref(company_id, :task, task_id, %{person_id: person_id})
      tab -> tab_ref(company_id, :person, person_id, tab)
    end
  end

  defp resource_ref(company_id, :project_template, template_id, %{"tab" => "tasks", "taskId" => task_id}),
    do: scoped_ref(company_id, :template_task, task_id, %{template_id: template_id})

  defp resource_ref(company_id, :project_template, template_id, %{"tab" => "docs-and-files", "folderId" => folder_id}),
    do: scoped_ref(company_id, :template_folder, folder_id, %{template_id: template_id})

  defp resource_ref(company_id, type, id, query), do: tab_ref(company_id, type, id, Map.get(query, "tab"))

  defp tab_ref(company_id, type, id, tab) do
    if tab in Map.get(@tabs, type, []) do
      section_ref(company_id, type, id, tab)
    else
      ref(company_id, type, id)
    end
  end

  defp section_ref(company_id, type, id, section), do: Map.put(ref(company_id, type, id), :section, section)
  defp scoped_ref(company_id, type, id, scope), do: Map.put(ref(company_id, type, id), :scope, scope)

  defp ref(company_id, type, id) do
    %{company_id: company_id, type: type, id: strip_fragment(id)}
  end

  defp path_segments(path) do
    path
    |> String.split("/", trim: true)
    |> Enum.map(&strip_fragment/1)
  end

  defp strip_fragment(value) do
    value
    |> String.split("#", parts: 2)
    |> hd()
  end

  defp query_parameters(nil), do: %{}

  defp query_parameters(query) do
    query
    |> URI.query_decoder()
    |> Enum.reduce(%{}, fn {key, value}, parsed -> Map.put_new(parsed, key, value) end)
    |> Map.reject(fn {_key, value} -> value == "" end)
  end
end
