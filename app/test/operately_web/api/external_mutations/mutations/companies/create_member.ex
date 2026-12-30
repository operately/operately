defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Companies.CreateMember do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "companies/create_member"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
  end

  @impl true
  def inputs(_) do
    %{
      full_name: "External Member",
      email: "member@example.com"
    }
  end

  @impl true
  def assert(response, _ctx) do
    refute Map.has_key?(response, :new_account)
    assert response.person_id
    refute response.invite_link.token
    refute Map.has_key?(response, :error)
  end
end
