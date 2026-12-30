defmodule OperatelyWeb.Api.Projects.ListCheckIns do
  @moduledoc """
  Lists all project check-ins for a given project with optional related data.
  """

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  import Operately.Access.Filters, only: [filter_by_view_access: 2, filter_by_view_access: 3]

  alias Operately.Projects.{CheckIn, Project}
  alias Operately.Drafts

  inputs do
    field :project_id, :id
    field? :include_author, :boolean
    field? :include_project, :boolean
    field? :include_reactions, :boolean
  end

  outputs do
    field :project_check_ins, list_of(:project_check_in), null: false
  end

  def call(conn, inputs) do
    project_check_ins = load(me(conn), inputs.project_id, inputs)
    {:ok, %{project_check_ins: Serializer.serialize(project_check_ins, level: :essential)}}
  end

  defp load(person, id, inputs) do
    requested = extract_include_filters(inputs)

    published =
      from(p in CheckIn,
        where: p.project_id == ^id and p.state == :published,
        preload: [:acknowledged_by]
      )
      |> include_requested(requested, person)
      |> filter_by_view_access(person.id, join_parent: :project)
      |> Repo.all()

    drafts =
      from(p in CheckIn,
        where: p.project_id == ^id and p.state in [:draft, :scheduled] and p.author_id == ^person.id,
        preload: [:acknowledged_by]
      )
      |> include_requested(requested, person)
      |> Repo.all()

    (published ++ drafts)
    |> Drafts.sort_by_display_date_desc()
    |> CheckIn.preload_comment_count()
  end

  defp include_requested(query, requested, person) do
    Enum.reduce(requested, query, fn include, q ->
      case include do
        :include_author ->
          from p in q, preload: [:author]

        :include_project ->
          projects = filter_by_view_access(Project, person.id)
          from p in q, preload: [project: ^projects]

        :include_reactions ->
          from p in q, preload: [reactions: :person]

        _ ->
          raise ArgumentError, "Unknown include filter: #{inspect(include)}"
      end
    end)
  end
end
