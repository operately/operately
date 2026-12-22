defmodule OperatelyWeb.Api.People.GetBinded do
  @moduledoc """
  Gets people bound to a resource.
  """

  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Query
  use OperatelyWeb.Api.Helpers

  inputs do
    field :resourse_type, :string, null: false
    field :resourse_id, :id, null: false
  end

  outputs do
    field :people, list_of(:person), null: false
  end

  def call(conn, inputs) do
    Action.new()
    |> Action.run(:access_context, fn -> load_access_context(inputs.resourse_type, inputs.resourse_id) end)
    |> Action.run(:people, fn ctx -> {:ok, Operately.Access.BindedPeopleLoader.load(ctx.access_context.id)} end)
    |> Action.run(:check_permissions, fn ctx -> check_permissions(ctx.people, me(conn)) end)
    |> Action.run(:serialized, fn ctx -> {:ok, %{people: Serializer.serialize(ctx.people, level: :essential)}} end)
    |> respond()
  end

  def load_access_context("project", id) do
    {:ok, Operately.Access.get_context!(project_id: id)}
  end

  def load_access_context("space", id) do
    {:ok, Operately.Access.get_context!(group_id: id)}
  end

  def load_access_context("goal", id) do
    {:ok, Operately.Access.get_context!(goal_id: id)}
  end

  def load_access_context(type, _) do
    {:error, {:bad_request, gettext("Unknown resourse type: %{type}", type: type)}}
  end

  def respond(ctx) do
    case ctx do
      {:ok, ctx} -> {:ok, ctx.serialized}
      {:error, :inputs, _} -> {:error, :bad_request}
      {:error, :not_found, _} -> {:error, :not_found}
      {:error, :access_context, %{error: {:bad_request, message}}} -> {:error, :bad_request, message}
      {:error, :check_permissions, _} -> {:error, :not_found}
      _ -> {:error, :internal_server_error}
    end
  end

  def check_permissions(people, me) do
    if Enum.any?(people, &(&1.id == me.id)) do
      {:ok, people}
    else
      {:error, :not_found}
    end
  end

end
