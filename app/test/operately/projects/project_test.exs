defmodule Operately.Projects.ProjectTest do
  use Operately.DataCase

  alias Operately.Access.{AccessLevels, Binding}
  alias Operately.Projects.Project
  alias Operately.Support.Factory

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_project(:internal, :space, company_access_level: Binding.view_access(), space_access_level: Binding.no_access())
    |> Factory.add_project(:confidential, :space, company_access_level: Binding.no_access(), space_access_level: Binding.view_access())
    |> Factory.add_project(:secret, :space, company_access_level: Binding.no_access(), space_access_level: Binding.no_access())
  end

  test "loads missing levels in the original order and preserves populated levels", ctx do
    supplied_levels = %AccessLevels{public: Binding.view_access(), company: Binding.no_access(), space: Binding.no_access()}
    populated = %{ctx.internal | access_levels: supplied_levels}

    loaded = Project.load_privacy([ctx.secret, populated, ctx.confidential])

    assert Enum.map(loaded, & &1.id) == [ctx.secret.id, ctx.internal.id, ctx.confidential.id]
    assert Enum.map(loaded, & &1.privacy) == [:secret, :public, :confidential]
    assert Enum.at(loaded, 1).access_levels == supplied_levels
  end

  test "empty and fully populated lists do not query the database", ctx do
    levels = %AccessLevels{public: Binding.no_access(), company: Binding.view_access(), space: Binding.no_access()}
    populated = %{ctx.internal | access_levels: levels}

    assert {[], 0} = count_queries(fn -> Project.load_privacy([]) end)
    assert {[loaded], 0} = count_queries(fn -> Project.load_privacy([populated]) end)
    assert loaded.privacy == :internal
    assert loaded.access_levels == levels
  end

  test "raises when a project has no access context", ctx do
    missing = %Project{id: Ecto.UUID.generate(), company_id: ctx.company.id, group_id: ctx.space.id}

    assert_raise Ecto.NoResultsError, fn -> Project.load_privacy([ctx.internal, missing]) end
  end

  test "single-project loading retains its result", ctx do
    project = Project.load_privacy(ctx.internal)

    assert project.privacy == :internal
    assert project.access_levels == %AccessLevels{public: Binding.no_access(), company: Binding.view_access(), space: Binding.no_access()}
  end

  defp count_queries(action) do
    handler_id = {__MODULE__, make_ref()}
    caller = self()

    :telemetry.attach(
      handler_id,
      [:operately, :repo, :query],
      fn _, _, _, _ ->
        if self() == caller, do: send(caller, {:project_query, handler_id})
      end,
      nil
    )

    try do
      result = action.()
      {result, collect_queries(handler_id)}
    after
      :telemetry.detach(handler_id)
    end
  end

  defp collect_queries(handler_id, count \\ 0) do
    receive do
      {:project_query, ^handler_id} -> collect_queries(handler_id, count + 1)
    after
      0 -> count
    end
  end
end
