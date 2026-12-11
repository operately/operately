defmodule OperatelyWeb.Api.People.GetContactDetailsTest do
  use OperatelyWeb.TurboCase

  alias Operately.People.ContactDetails

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:selected)
    |> Factory.add_company_admin(:admin)
    |> Factory.add_company_member(:guest, type: :guest)
  end

  test "only the owner receives audience settings and viewers see the methods shared with them", ctx do
    save_methods(ctx)
    id = Paths.person_id(ctx.creator)

    owner = Factory.log_in_person(ctx, :creator)
    assert {200, %{revision: 1, methods: [selected, company]}} = get_details(owner, id)
    assert selected.viewer_ids == [Operately.ShortUuid.encode!(ctx.selected.id)]
    assert company.visibility == "company"

    viewer = Factory.log_in_person(ctx, :selected)
    assert {200, %{revision: nil, methods: [selected, company]}} = get_details(viewer, id)
    assert selected.type == "linkedin"
    assert selected.value == "https://www.linkedin.com/in/alex-personal"
    assert selected[:viewer_ids] == nil
    assert selected[:visibility] == nil
    assert company.type == "linkedin"
    assert company.value == "https://www.linkedin.com/in/alex-dev"

    admin = Factory.log_in_person(ctx, :admin)
    assert {200, %{methods: [%{type: "linkedin", value: "https://www.linkedin.com/in/alex-dev"}]}} = get_details(admin, id)
  end

  test "company-wide methods exclude outside collaborators", ctx do
    {:ok, owner} = save_methods(ctx)
    assert ContactDetails.visible_methods(owner, ctx.guest) == []
  end

  test "contact details responses cannot be cached", ctx do
    ctx = Factory.log_in_person(ctx, :creator)
    conn = Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :get, "/api/v2/people/get_contact_details", %{id: Paths.person_id(ctx.creator)})

    assert conn.status == 200
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
  end

  test "a signed-out viewer cannot access contact details", ctx do
    assert {401, _} = get_details(ctx, Paths.person_id(ctx.creator))
  end

  defp get_details(ctx, id), do: query(ctx.conn, [:people, :get_contact_details], %{id: id})

  defp save_methods(ctx) do
    ContactDetails.replace(ctx.creator, 0, [
      %{type: :linkedin, label: "Selected", value: "https://www.linkedin.com/in/alex-personal", viewer_ids: [ctx.selected.id]},
      %{type: :linkedin, label: "Company", value: "https://www.linkedin.com/in/alex-dev", visibility: :company}
    ])
  end
end
