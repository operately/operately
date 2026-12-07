defmodule Operately.Projects.Notifications do
  @moduledoc """
  Helpers for loading subscribers for project-scoped resources.
  """
  import Ecto.Query, only: [from: 2]

  alias Operately.Access.Binding
  alias Operately.Notifications.SubscribersLoader
  alias Operately.Projects.{CheckIn, Project}
  alias Operately.Repo

  def get_check_in_subscribers(check_in_id, opts \\ []) do
    ignore = Keyword.get(opts, :ignore, [])

    check_in = CheckIn.get!(:system, id: check_in_id, opts: [preload: :access_context])
    people = eligible_check_in_contributors(check_in.project_id)

    SubscribersLoader.load_for_notifications(check_in, people, ignore)
  end

  def eligible_check_in_contributors(project_id) do
    from(project in Project,
      join: context in assoc(project, :access_context),
      join: contributor in assoc(project, :contributors),
      join: person in assoc(contributor, :person),
      join: membership in assoc(person, :access_group_memberships),
      join: group in assoc(membership, :group),
      join: binding in assoc(group, :bindings),
      on: binding.context_id == context.id and binding.access_level >= ^Binding.view_access(),
      where: project.id == ^project_id and person.suspended == false and is_nil(person.suspended_at),
      distinct: true,
      select: %{id: person.id}
    )
    |> Repo.all()
  end

  def get_retrospective_subscribers(retrospective_id, opts \\ []) do
    ignore = Keyword.get(opts, :ignore, [])

    retrospective =
      from(r in Operately.Projects.Retrospective, where: r.id == ^retrospective_id)
      |> preload_project_resources()
      |> Repo.one()

    people = Enum.map(retrospective.project.contributors, & &1.person)

    SubscribersLoader.load_for_notifications(retrospective, people, ignore)
  end

  def get_discussion_subscribers(discussion_id, opts \\ []) do
    ignore = Keyword.get(opts, :ignore, [])

    {:ok, discussion} = Operately.Comments.CommentThread.get(:system, id: discussion_id, opts: [preload: :access_context])

    SubscribersLoader.load_for_notifications(discussion, [], ignore)
  end

  def get_milestone_subscribers(milestone, opts \\ []) do
    ignore = Keyword.get(opts, :ignore, [])
    milestone = Operately.Repo.preload(milestone, :access_context)

    SubscribersLoader.load_for_notifications(milestone, [], ignore)
  end

  def get_project_subscribers(project, opts \\ []) do
    ignore = Keyword.get(opts, :ignore, [])
    project = Operately.Repo.preload(project, :access_context)

    SubscribersLoader.load_for_notifications(project, [], ignore)
  end

  #
  # Helpers
  #

  defp preload_project_resources(query) do
    from(resource in query,
      join: project in assoc(resource, :project),
      join: context in assoc(project, :access_context),
      join: contribs in assoc(project, :contributors),
      join: person in assoc(contribs, :person),
      preload: [project: {project, [contributors: {contribs, person: person}]}, access_context: context]
    )
  end
end
