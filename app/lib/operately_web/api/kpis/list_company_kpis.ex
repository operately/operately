defmodule OperatelyWeb.Api.Kpis.ListCompanyKpis do
  @moduledoc "Lists visible company KPIs by space and name, with recent readings, active measured goals and explicit company Work Map pins. Counts cover all matching KPIs before pagination."

  use TurboConnect.Query
  use OperatelyWeb.Api.EndpointHelpers

  alias Operately.Kpis.CompanyIndex

  inputs do
    field? :query, :string, null: false
    field? :space_id, :id, null: false
    field? :active_goal_id, :id, null: false
    field? :has_active_goals, :boolean, null: false
    field? :limit, :integer, null: false
    field? :offset, :integer, null: false
  end

  outputs do
    field :kpis, list_of(:company_kpi_row), null: false
    field :total_count, :integer, null: false
    field :space_count, :integer, null: false
    field :pinned_count, :integer, null: false
  end

  def call(conn, inputs) do
    limit = Map.get(inputs, :limit, 50)
    offset = Map.get(inputs, :offset, 0)

    if limit in 1..100 and offset >= 0 do
      with {:ok, person} <- find_me(conn) do
        result = CompanyIndex.list(person, Map.merge(inputs, %{limit: limit, offset: offset}))
        {:ok, %{result | kpis: Serializer.serialize(result.kpis)}}
      end
    else
      {:error, :bad_request}
    end
  end
end
