defmodule Operately.Data.Change092BackfillPersonalInviteLinksForOpenInvitationsTest do
  use Operately.DataCase, async: true

  alias Operately.Data.Change092BackfillPersonalInviteLinksForOpenInvitations, as: Backfill
  alias Backfill.{Invitation, InvitationToken, Person}
  alias Operately.InviteLinks.InviteLink
  alias Operately.Support.QueryCounter

  test "bounds SELECTs and creates one personal link per eligible person" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_company_admin(:other_admin)
      |> Factory.add_company_member(:first)
      |> Factory.add_company_member(:repeated)
      |> Factory.add_company_member(:another)
      |> Factory.add_company_member(:with_existing_link)
      |> Factory.add_company_member(:closed)

    create_legacy_tables()

    Repo.insert_all(Person, [
      historical_person(ctx.first, true),
      historical_person(ctx.repeated, true),
      historical_person(ctx.another, true),
      historical_person(ctx.with_existing_link, true),
      historical_person(ctx.closed, false)
    ])

    first_expiry = ~U[2026-02-01 10:00:00Z]
    add_legacy_invitation(ctx.first, ctx.creator, first_expiry)

    single_row_selects = count_backfill_selects()
    assert single_row_selects <= 2
    assert [first_link] = company_links(ctx.company)
    assert_personal_link(first_link, ctx.first, ctx.creator, first_expiry)

    repeated_expiry = ~U[2026-02-03 10:00:00Z]
    another_expiry = ~U[2026-02-05 10:00:00Z]
    add_legacy_invitation(ctx.repeated, ctx.other_admin, repeated_expiry)
    add_legacy_invitation(ctx.repeated, ctx.other_admin, repeated_expiry)
    add_legacy_invitation(ctx.another, ctx.creator, another_expiry)
    add_legacy_invitation(ctx.with_existing_link, ctx.creator, first_expiry)
    add_legacy_invitation(ctx.closed, ctx.creator, first_expiry)

    existing_link =
      Repo.insert!(%InviteLink{
        token: InviteLink.build_token(),
        type: :personal,
        company_id: ctx.company.id,
        author_id: ctx.other_admin.id,
        person_id: ctx.with_existing_link.id,
        expires_at: ~U[2026-01-01 10:00:00Z],
        use_count: 4,
        is_active: false,
        allowed_domains: ["example.com"]
      })

    many_row_selects = count_backfill_selects()
    assert many_row_selects <= 2
    assert many_row_selects == single_row_selects

    links = company_links(ctx.company)
    links_by_person = Enum.group_by(links, & &1.person_id)

    assert map_size(links_by_person) == 4
    refute Map.has_key?(links_by_person, ctx.closed.id)
    assert [^first_link] = links_by_person[ctx.first.id]
    assert [^existing_link] = links_by_person[ctx.with_existing_link.id]
    assert [repeated_link] = links_by_person[ctx.repeated.id]
    assert [another_link] = links_by_person[ctx.another.id]
    assert_personal_link(repeated_link, ctx.repeated, ctx.other_admin, repeated_expiry)
    assert_personal_link(another_link, ctx.another, ctx.creator, another_expiry)

    assert count_backfill_selects() <= 2
    assert company_links(ctx.company) == links
  end

  defp create_legacy_tables do
    # The cleanup migration removed these tables and the historical flag.
    # The sandbox rolls back these temporary tables, and invite links still reference public.people.
    Repo.query!("CREATE TEMP TABLE people (id uuid PRIMARY KEY, company_id uuid, has_open_invitation boolean) ON COMMIT DROP")
    Repo.query!("CREATE TEMP TABLE invitations (id uuid PRIMARY KEY, admin_id uuid, member_id uuid) ON COMMIT DROP")

    Repo.query!("""
    CREATE TEMP TABLE invitation_tokens (
      id uuid PRIMARY KEY,
      invitation_id uuid UNIQUE REFERENCES invitations(id),
      valid_until timestamp without time zone
    ) ON COMMIT DROP
    """)
  end

  defp historical_person(person, open?) do
    %{id: person.id, company_id: person.company_id, has_open_invitation: open?}
  end

  defp add_legacy_invitation(person, author, expires_at) do
    invitation = Repo.insert!(%Invitation{member_id: person.id, admin_id: author.id})
    Repo.insert!(%InvitationToken{invitation_id: invitation.id, valid_until: expires_at})
  end

  defp count_backfill_selects do
    assert {:ok, counts} = QueryCounter.count_selects(&Backfill.run/0)
    counts |> Map.values() |> Enum.sum()
  end

  defp company_links(company) do
    Repo.all(from l in InviteLink, where: l.company_id == ^company.id, order_by: l.id)
  end

  defp assert_personal_link(link, person, author, expires_at) do
    assert link.type == :personal
    assert link.company_id == person.company_id
    assert link.person_id == person.id
    assert link.author_id == author.id
    assert link.expires_at == expires_at
    assert link.token =~ ~r/\A[A-Za-z0-9_-]{32}\z/
    assert link.use_count == 0
    assert link.is_active
    assert link.allowed_domains == []
  end
end
