defmodule OperatelyWeb.Api.ExternalMutations.Mutations.Companies.InviteGuest do
  use Operately.Support.ExternalApi.MutationSpec
  use OperatelyWeb.TurboCase

  @impl true
  def mutation_name, do: "companies/invite_guest"

  @impl true
  def setup(ctx) do
    ctx
    |> Factory.setup()
  end

  @impl true
  def inputs(_) do
    %{
      full_name: "External Member",
      email: "member@example.com",
      title: "Updated Title"
    }
  end

  @impl true
  def assert(response, _ctx) do
    refute Map.has_key?(response, :new_account)
    refute response.invite_link.token
    assert response.person_id
    refute Map.has_key?(response, :error)
  end
end
