defmodule Operately.People.DesktopSessionsTest do
  use Operately.DataCase, async: true

  alias Operately.People
  alias Operately.People.DesktopSessions
  alias Operately.Support.Factory

  test "lists an account once and picks a photo only from its active profiles" do
    ctx = Factory.setup(%{})
    ctx = Factory.add_company(ctx, :second_company, ctx.account)
    device = :crypto.strong_rand_bytes(32)
    DesktopSessions.approve(ctx.account, device, nil)

    second = People.get_person(ctx.account, ctx.second_company)
    {:ok, _} = People.update_person(second, %{avatar_url: "https://example.com/avatar.jpg"})
    assert [%{avatarUrl: "https://example.com/avatar.jpg"}] = DesktopSessions.accounts(device)

    {:ok, _} = People.update_person(second, %{suspended: true})
    assert [%{avatarUrl: nil}] = DesktopSessions.accounts(device)
  end
end
