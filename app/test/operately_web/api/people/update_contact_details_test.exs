defmodule OperatelyWeb.Api.People.UpdateContactDetailsTest do
  use OperatelyWeb.TurboCase

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_company_member(:member)
    |> Factory.log_in_person(:creator)
  end

  test "the owner can add, edit, reorder, and remove contact methods", ctx do
    viewer_ids = [Operately.ShortUuid.encode!(ctx.member.id)]
    first = %{type: "phone", label: "Work mobile", value: "+1 555 0100", preferred: true, viewer_ids: viewer_ids}
    second = %{type: "phone", label: "Personal mobile", value: "+1 555 0101", preferred: true, viewer_ids: viewer_ids}

    assert {200, %{revision: 1, methods: [first_result, second_result]}} = save(ctx, 0, [first, second])
    assert first_result.preferred and second_result.preferred
    assert first_result.visibility == "selected_people"

    edited = Map.merge(second, %{id: second_result.id, label: "Mobile", visibility: "company"})
    assert {200, %{revision: 2, methods: [updated, %{id: first_id}]}} = save(ctx, 1, [edited, Map.put(first, :id, first_result.id)])
    assert first_id == first_result.id
    assert updated.id == second_result.id
    assert updated.label == "Mobile"
    assert updated.visibility == "company"

    assert {200, %{revision: 3, methods: [%{id: ^first_id}, %{id: second_id}]}} =
      save(ctx, 2, [Map.put(first, :id, first_id), edited])

    assert second_id == updated.id
    assert {200, %{revision: 4, methods: []}} = save(ctx, 3, [])
  end

  test "contact details update responses cannot be cached", ctx do
    conn = Phoenix.ConnTest.dispatch(ctx.conn, OperatelyWeb.Endpoint, :post, "/api/v2/people/update_contact_details", %{revision: 0, methods: []})

    assert conn.status == 200
    assert get_resp_header(conn, "cache-control") == ["private, no-store"]
  end

  test "the owner can add, edit, and remove a GitHub username", ctx do
    method = %{type: "github", label: "", value: "  @Alex-Dev  ", visibility: "company"}
    assert {200, %{revision: 1, methods: [%{id: id, type: "github", value: "Alex-Dev", visibility: "company"}]}} = save(ctx, 0, [method])

    username = String.duplicate("a", 38) <> "7"
    edited = Map.merge(method, %{id: id, value: username, label: "Work GitHub"})
    assert {200, %{revision: 2, methods: [%{id: ^id, value: ^username, label: "Work GitHub"}]}} = save(ctx, 1, [edited])

    assert {200, %{revision: 3, methods: []}} = save(ctx, 2, [])
  end

  test "invalid GitHub usernames do not replace a saved contact method", ctx do
    method = %{type: "github", label: "", value: "Alex-Dev", visibility: "company"}
    assert {200, %{revision: 1, methods: [%{id: id}]}} = save(ctx, 0, [method])

    invalid_usernames = [
      "",
      " @ ",
      "@@Alex",
      "https://github.com/Alex",
      "Alex/Dev",
      "Alex?tab=stars",
      "Alex--Dev",
      "-Alex",
      "Alex-",
      "Alex_Dev",
      "Álex",
      String.duplicate("a", 40)
    ]

    for value <- invalid_usernames do
      assert {400, _} = save(ctx, 1, [Map.merge(method, %{id: id, value: value})])
    end

    assert {200, %{revision: 1, methods: [%{id: ^id, value: "Alex-Dev"}]}} =
             query(ctx.conn, [:people, :get_contact_details], %{id: Paths.person_id(ctx.creator)})
  end

  test "the owner can save full LinkedIn and X profile URLs with surrounding whitespace", ctx do
    links = [
      {"linkedin", "https://LINKEDIN.COM/in/alex?trk=public_profile"},
      {"linkedin", "https://uk.linkedin.com/in/alex"},
      {"x", "https://X.COM/alex"},
      {"x", "http://www.x.com/alex"},
      {"x", "https://twitter.com/alex"},
      {"x", "https://www.TWITTER.COM/alex?lang=en"}
    ]

    methods = Enum.map(links, fn {type, value} -> %{type: type, label: "", value: "  #{value}  ", visibility: "company"} end)

    assert {200, %{revision: 1, methods: saved}} = save(ctx, 0, methods)
    assert Enum.map(saved, &{&1.type, &1.value}) == links
  end

  test "invalid social profile URLs do not replace saved contact methods or advance the revision", ctx do
    method = %{type: "linkedin", label: "", value: "https://www.linkedin.com/in/alex", visibility: "company"}
    assert {200, %{revision: 1, methods: [%{id: id}]}} = save(ctx, 0, [method])

    invalid_links = [
      {"linkedin", "linkedin.com/in/alex"},
      {"linkedin", "https:///linkedin.com/in/alex"},
      {"linkedin", "https://linkedin.com/in/al ex"},
      {"linkedin", "https://linkedin.com/in/alex%ZZ"},
      {"linkedin", "https://linkedin.com:99999/in/alex"},
      {"linkedin", "https://linkedin.com.evil.example/in/alex"},
      {"linkedin", "https://notlinkedin.com/in/alex"},
      {"linkedin", "https://jobs..linkedin.com/in/alex"},
      {"linkedin", "ftp://linkedin.com/in/alex"},
      {"linkedin", "https://linkedin.com?trk=public_profile"},
      {"linkedin", "https://linkedin.com/in/%2E%2E"},
      {"x", "https://x.com/"},
      {"x", "https://api.x.com/alex"},
      {"x", "https://linkedin.com/in/alex"},
      {"x", "https://user:password@twitter.com/alex"},
      {"x", "https://@x.com/alex"},
      {"x", "https://x.com/" <> String.duplicate("a", 2048)}
    ]

    for {type, value} <- invalid_links do
      assert {400, _} = save(ctx, 1, [Map.merge(method, %{id: id, type: type, value: value})])
    end

    assert {200, %{revision: 1, methods: [%{id: ^id, type: "linkedin", value: "https://www.linkedin.com/in/alex"}]}} =
             query(ctx.conn, [:people, :get_contact_details], %{id: Paths.person_id(ctx.creator)})
  end

  test "the owner can clear a custom label", ctx do
    method = %{type: "email", label: "Work", value: "mail@example.com", visibility: "company"}
    assert {200, %{revision: 1, methods: [%{id: id, label: "Work"}]}} = save(ctx, 0, [method])

    assert {200, %{methods: [%{id: ^id, label: ""}]}} = save(ctx, 1, [Map.merge(method, %{id: id, label: ""})])
  end

  test "a stale save cannot overwrite newer visibility settings", ctx do
    method = %{type: "email", label: "Work", value: "mail@example.com", viewer_ids: [Operately.ShortUuid.encode!(ctx.member.id)]}
    assert {200, %{revision: 1}} = save(ctx, 0, [method])
    assert {400, _} = save(ctx, 0, [Map.put(method, :visibility, "company")])
    assert {200, %{methods: [%{visibility: "selected_people"}]}} =
      query(ctx.conn, [:people, :get_contact_details], %{id: Paths.person_id(ctx.creator)})
  end

  test "selected visibility requires another person", ctx do
    method = %{type: "email", label: "Work", value: "mail@example.com"}
    assert {400, _} = save(ctx, 0, [method])
    assert {400, _} = save(ctx, 0, [Map.put(method, :viewer_ids, [Operately.ShortUuid.encode!(ctx.creator.id)])])
  end

  test "an owner cannot grant access to an unknown person or use another method's id", ctx do
    method = %{type: "email", label: "Work", value: "mail@example.com"}
    viewer_id = Operately.ShortUuid.encode!(Ecto.UUID.generate())
    assert {400, _} = save(ctx, 0, [Map.put(method, :viewer_ids, [viewer_id])])
    assert {400, _} = save(ctx, 0, [Map.merge(method, %{id: Ecto.UUID.generate(), visibility: "company"})])
  end

  test "a different person cannot update the owner's methods", ctx do
    method = %{type: "email", label: "Work", value: "mail@example.com", visibility: "company"}
    assert {200, %{revision: 1, methods: [saved]}} = save(ctx, 0, [method])

    viewer = Factory.log_in_person(ctx, :member)
    assert {400, _} = save(viewer, 0, [Map.put(method, :id, saved.id)])
    assert {200, %{revision: 1, methods: [%{id: id}]}} =
      query(ctx.conn, [:people, :get_contact_details], %{id: Paths.person_id(ctx.creator)})
    assert id == saved.id
  end

  defp save(ctx, revision, methods), do: mutation(ctx.conn, [:people, :update_contact_details], %{revision: revision, methods: methods})
end
