defmodule OperatelyEmail.Emails.ReactionReceivedEmailTest do
  use Operately.DataCase

  import Swoosh.TestAssertions

  alias Operately.Notifications.{BufferedEmailWorker, Notification}
  alias Operately.Operations.ReactionAdding
  alias Operately.Updates
  alias OperatelyWeb.Paths

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_messages_board(:board, :space)
    |> Factory.add_message(:message, :board, title: "Design <review>")
    |> Factory.add_space_member(:alicia_jones, :space, name: "Alicia Jones")
  end

  test "a standalone message email shows distinct emoji from the recorded reactors", ctx do
    ctx =
      ctx
      |> Factory.add_space_member(:beth, :space)
      |> Factory.add_space_member(:cole, :space)

    add_reaction(ctx.alicia_jones, :message, ctx.message, "👍")
    add_reaction(ctx.beth, :message, ctx.message, "👍")
    add_reaction(ctx.cole, :message, ctx.message, "🚀")
    add_reaction(ctx.creator, :message, ctx.message, "🎉")

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)
    url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]
      assert email.html_body =~ "Design &lt;review&gt;"
      assert email.text_body =~ "Design <review>"

      for body <- [email.html_body, email.text_body] do
        assert body =~ url
        assert body =~ "Alicia J. and 2 other people"
        assert length(:binary.matches(body, "👍")) == 1
        assert length(:binary.matches(body, "🚀")) == 1
        refute body =~ "🎉"
      end

      true
    end)
  end

  test "each buffered digest item pairs its emoji with its target link", ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)

    add_reaction(ctx.alicia_jones, :message, ctx.message, "👍")
    add_reaction(ctx.alicia_jones, :resource_hub_document, ctx.document, "<b>🚀</b>")

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]

      message_url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()
      document_url = Paths.document_path(ctx.company, ctx.document) |> Paths.to_url()

      for body <- [email.html_body, email.text_body] do
        assert body =~ "Reactions to your message"
        assert body =~ "Reactions to your document"
      end

      assert_digest_reactions(email.html_body, [{"👍", message_url}, {"&lt;b&gt;🚀&lt;/b&gt;", document_url}])
      assert_digest_reactions(email.text_body, [{"👍", message_url}, {"<b>🚀</b>", document_url}])
      refute email.html_body =~ "<b>🚀</b>"
      true
    end)
  end

  test "skips a standalone email when its queued reaction was removed and no usable emoji remain", ctx do
    reaction = add_reaction(ctx.alicia_jones, :message, ctx.message, "👍")
    assert {:ok, _} = Updates.delete_reaction(reaction)

    for emoji <- [nil, " \t"] do
      Repo.insert!(%Updates.Reaction{person_id: ctx.alicia_jones.id, entity_id: ctx.message.id, entity_type: :message, emoji: emoji})
    end

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)
    refute_email_sent()
  end

  test "a buffered digest still delivers other items when a queued reaction was removed", ctx do
    ctx = Factory.add_message(ctx, :other_message, :board)
    reaction = add_reaction(ctx.alicia_jones, :message, ctx.message, "👍")
    add_reaction(ctx.alicia_jones, :message, ctx.other_message, "🚀")
    assert {:ok, _} = Updates.delete_reaction(reaction)

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)

    assert_email_sent(fn email ->
      removed_url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()
      remaining_url = Paths.message_path(ctx.company, ctx.other_message) |> Paths.to_url()

      for body <- [email.html_body, email.text_body] do
        refute body =~ removed_url
        assert_digest_reactions(body, [{"🚀", remaining_url}])
      end

      true
    end)
  end

  test "a standalone email names the project check-in that received the reaction", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_check_in(:check_in, :project, :creator)

    add_reaction(ctx.alicia_jones, :project_check_in, ctx.check_in, "👍")

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)

    assert_email_sent(fn email ->
      assert email.subject == "Reactions to your project check-in"
      url = Paths.project_check_in_path(ctx.company, ctx.check_in) |> Paths.to_url()
      assert email.html_body =~ url
      assert email.text_body =~ url
      assert email.html_body =~ "👍"
      assert email.text_body =~ "👍"
      true
    end)
  end

  defp assert_digest_reactions(body, reactions) do
    expected = for {emoji, url} <- reactions, do: [emoji, url]
    pattern = expected |> List.flatten() |> Enum.map_join("|", &Regex.escape/1) |> Regex.compile!("u")
    actual = Regex.scan(pattern, body, capture: :first) |> List.flatten() |> Enum.chunk_every(2)

    assert Enum.sort(actual) == Enum.sort(expected)
  end

  defp add_reaction(reactor, type, target, emoji) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, reaction} = ReactionAdding.run(reactor, target.id, type, emoji)
      reaction
    end)
  end

  defp flush_fixture_emails do
    receive do
      {:email, _} -> flush_fixture_emails()
    after
      0 -> :ok
    end
  end

  defp deliver_reaction_batch(person) do
    from(n in Notification,
      join: a in assoc(n, :activity),
      where: n.person_id == ^person.id and a.action == "reaction_received",
      distinct: true,
      select: n.email_batch_id
    )
    |> Repo.one!()
    |> then(fn id -> BufferedEmailWorker.perform(%{args: %{"email_batch_id" => id}}) end)
  end
end
