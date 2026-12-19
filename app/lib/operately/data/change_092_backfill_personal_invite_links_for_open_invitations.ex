defmodule Operately.Data.Change092BackfillPersonalInviteLinksForOpenInvitations do
  import Ecto.Query, only: [from: 2]

  alias Operately.Repo
  alias __MODULE__.{InvitationToken, Invitation, Person, InviteLink}

  defmodule InvitationToken do
    use Operately.Schema

    schema "invitation_tokens" do
      field :invitation_id, :binary_id
      field :valid_until, :utc_datetime
    end
  end

  defmodule Invitation do
    use Operately.Schema

    schema "invitations" do
      field :admin_id, :binary_id
      field :member_id, :binary_id
    end
  end

  defmodule Person do
    use Operately.Schema

    schema "people" do
      field :company_id, :binary_id
      field :has_open_invitation, :boolean
    end
  end

  defmodule InviteLink do
    use Operately.Schema

    schema "invite_links" do
      field :token, :string
      field :type, Ecto.Enum, values: [:company_wide, :personal]
      field :company_id, :binary_id
      field :author_id, :binary_id
      field :person_id, :binary_id
      field :expires_at, :utc_datetime
      field :use_count, :integer
      field :is_active, :boolean
      field :allowed_domains, {:array, :string}

      timestamps()
    end
  end

  def run do
    from(t in InvitationToken,
      join: i in Invitation,
      on: i.id == t.invitation_id,
      join: p in Person,
      on: p.id == i.member_id,
      where: p.has_open_invitation == true,
      select: {t, i, p}
    )
    |> Repo.all()
    |> backfill_invite_links()
  end

  defp backfill_invite_links([]), do: :ok

  defp backfill_invite_links(rows) do
    person_ids =
      rows
      |> Enum.map(fn {_, _, person} -> person.id end)
      |> Enum.uniq()

    people_with_links =
      from(link in InviteLink, where: link.person_id in ^person_ids, select: link.person_id)
      |> Repo.all()
      |> MapSet.new()

    Enum.reduce(rows, people_with_links, &maybe_create_invite_link/2)
    :ok
  end

  defp maybe_create_invite_link({token, invitation, person}, people_with_links) do
    if MapSet.member?(people_with_links, person.id) do
      people_with_links
    else
      %InviteLink{
        token: Operately.InviteLinks.InviteLink.build_token(),
        type: :personal,
        company_id: person.company_id,
        author_id: invitation.admin_id,
        person_id: person.id,
        expires_at: token.valid_until,
        use_count: 0,
        is_active: true,
        allowed_domains: []
      }
      |> Repo.insert!()

      MapSet.put(people_with_links, person.id)
    end
  end
end
