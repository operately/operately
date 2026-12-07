defmodule OperatelyWeb.Api.ExternalQueries.Queries.Kpis.ListCompanyKpis do
  use Operately.Support.ExternalApi.QuerySpec
  import Operately.KpisFixtures
  alias Operately.Support.Factory
  alias OperatelyWeb.Paths

  def query_name, do: "kpis/list_company_kpis"

  @impl true
  def setup(ctx) do
    ctx = ctx |> Factory.setup() |> Factory.add_space(:space)
    Map.put(ctx, :kpi, kpi_fixture(ctx.creator, space_id: ctx.space.id))
  end

  @impl true
  def inputs(_ctx), do: %{}

  @impl true
  def assert(response, ctx) do
    assert %{kpis: [%{kpi: kpi}], total_count: 1} = response
    assert kpi.id == Paths.kpi_id(ctx.kpi)
  end
end
