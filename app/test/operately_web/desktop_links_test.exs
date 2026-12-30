defmodule OperatelyWeb.DesktopLinksTest do
  use ExUnit.Case, async: true

  alias OperatelyWeb.DesktopLinks

  test "each token authenticates the exact URL, including its query and comment" do
    id = Ecto.UUID.generate()
    path = "/company/tasks/task?search=one%20two#comment"
    token = DesktopLinks.recipient_token(id, path)

    refute token == DesktopLinks.recipient_token(id, path)
    assert {:ok, %{recipient_id: ^id}} = DesktopLinks.resolve(path, token)
    assert :error = DesktopLinks.resolve("/company/tasks/task?search=one+two#comment", token)
    assert :error = DesktopLinks.resolve("/company/tasks/task?search=one%20two#other", token)
  end

  test "rejects modified and malformed recipient tokens" do
    path = "/company/tasks/task"
    token = DesktopLinks.recipient_token(Ecto.UUID.generate(), path)
    <<prefix::binary-size(59), last>> = token
    tampered = prefix <> if(last == ?A, do: "B", else: "A")

    for invalid <- [tampered, prefix, "invalid", String.duplicate("A", 60), %{}] do
      assert :error = DesktopLinks.resolve(path, invalid)
    end
  end
end
