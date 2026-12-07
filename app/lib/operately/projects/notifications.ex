defmodule Operately.Projects.Notifications do
  @moduledoc """
  Helpers for loading subscribers for project-scoped resources.
  """
  import Ecto.Query, only: [from: 2]

  alias Operately.Access.Binding
  alias Operately.Notifications.SubscribersLoader
  alias Operately.People.Person
  alias Operately.Repo

  def get_check_in_subscribers(check_in_id, opts \\ []) do
    ignore = Keyword.get(opts, :ignore, [])

    check_in =
      from(c in Operately.Projects.CheckIn, where: c.id == ^check_in_id)
      |> preload_project_resources()
      |> Repo.one()

    people = eligible_check_in_contributors(check_in)

    SubscribersLoader.load_for_notifications(check_in, people, ignore)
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

  defp eligible_check_in_contributors(check_in) do
    people = Enum.map(check_in.project.contributors, & &1.person)
    person_ids = Enum.map(people, & &1.id)

    eligible_ids =
      from(p in Person,
        join: membership in assoc(p, :access_group_memberships),
        join: group in assoc(membership, :group),
        join: binding in Binding,
        on: binding.group_id == group.id and binding.context_id == ^check_in.access_context.id and binding.access_level >= ^Binding.view_access(),
        where: p.id in ^person_ids and p.suspended == false and is_nil(p.suspended_at),
        distinct: true,
        select: p.id
      )
      |> Repo.all()
      |> MapSet.new()

    Enum.filter(people, &MapSet.member?(eligible_ids, &1.id))
  end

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
