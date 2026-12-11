defmodule OperatelyWeb.Api.Companies.GetProfilePolicySettingsTest do
  use OperatelyWeb.TurboCase

  alias Operately.Companies.ProfilePolicy

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_admin(:admin)
    |> Factory.add_company_member(:member)
    |> Factory.add_company_member(:suspended, suspended: true)
  end

  test "reports missing details for active members and recognizes a picture and an active manager", ctx do
    assert {:ok, _} = ProfilePolicy.update(ctx.company, %{require_manager: true, require_profile_picture: true, top_level_member_ids: []})
    assert {:ok, _} = Operately.People.update_person(ctx.member, %{manager_id: ctx.admin.id, avatar_url: "https://example.test/avatar.png"})

    admin = Factory.log_in_person(ctx, :admin)
    assert {200, %{require_manager: true, require_profile_picture: true, members: members}} = get_settings(admin)
    statuses = Map.new(members, &{&1.id, &1.missing_requirements})
    assert statuses[Paths.person_id(ctx.member)] == []
    assert statuses[Paths.person_id(ctx.admin)] == ["manager", "profile_picture"]
    refute Map.has_key?(statuses, Paths.person_id(ctx.suspended))
  end

  test "members cannot view other people's results", ctx do
    assert {403, _} = ctx |> Factory.log_in_person(:member) |> get_settings()
  end

  defp get_settings(ctx), do: query(ctx.conn, [:companies, :get_profile_policy_settings], %{})
end
