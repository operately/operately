defmodule OperatelyEmail.Emails.ReactionReceivedEmailTest do
  use Operately.DataCase

  import Swoosh.TestAssertions

  alias Operately.Notifications.{BufferedEmailWorker, Notification}
  alias Operately.Operations.ReactionAdding
  alias Operately.Support.QueryCounter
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

  test "a one-item batch shows distinct emoji from the grouped reactors and links to the message", ctx do
    ctx = Factory.add_space_member(ctx, :other_reactor, :space)

    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, _} = ReactionAdding.run(ctx.alicia_jones, ctx.message.id, :message, "👍")
      assert {:ok, _} = ReactionAdding.run(ctx.other_reactor, ctx.message.id, :message, "👍")
      assert {:ok, _} = ReactionAdding.run(ctx.other_reactor, ctx.message.id, :message, "🎉")
      assert {:ok, _} = ReactionAdding.run(ctx.creator, ctx.message.id, :message, "🤔")
    end)

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)
    url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]
      assert email.html_body =~ url
      assert email.text_body =~ url
      assert email.html_body =~ "Design &lt;review&gt;"
      assert email.text_body =~ "Design <review>"

      for body <- [email.html_body, email.text_body] do
        assert body =~ "Alicia J. and 1 other person"
        assert body =~ ~r/(?:👍 🎉|🎉 👍)/
        assert length(String.split(body, "👍")) == 2
        refute body =~ "🤔"
      end

      true
    end)
  end

  test "a reaction joins an existing batch as a digest item", ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)

    enqueue_reaction(ctx, :message, ctx.message, "👍")
    enqueue_reaction(ctx, :resource_hub_document, ctx.document, "🎉")

    flush_fixture_emails()
    assert {:ok, %{"reactions" => 1}} = QueryCounter.count_selects(["reactions"], fn -> deliver_reaction_batch(ctx.creator) end)

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]

      targets = [
        {"Reactions to your message", "👍", Paths.message_path(ctx.company, ctx.message)},
        {"Reactions to your document", "🎉", Paths.document_path(ctx.company, ctx.document)}
      ]

      for {headline, emoji, path} <- targets do
        url = path |> Paths.to_url() |> Regex.escape()
        tags = ~S|(?:\s*<[^>]+>)*\s*|

        assert email.html_body =~ ~r/#{headline}#{tags}#{emoji}#{tags}<a\b[^>]+href="#{url}[?"]/
        assert email.text_body =~ ~r/#{headline}\s+#{emoji}\s+[^\n]+: #{url}(?:\?|\s)/
      end

      true
    end)
  end

  test "a standalone email is skipped when its queued reaction is removed", ctx do
    reaction = enqueue_reaction(ctx, :message, ctx.message, "👍")
    assert {:ok, _} = Updates.delete_reaction(reaction)

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)
    refute_email_sent()
  end

  test "a digest omits a removed reaction and escapes the remaining reaction in HTML", ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)

    removed_reaction = enqueue_reaction(ctx, :message, ctx.message, "👍")
    enqueue_reaction(ctx, :resource_hub_document, ctx.document, "🎉 <b>&</b>")
    assert {:ok, _} = Updates.delete_reaction(removed_reaction)

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)
    message_url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()
    document_url = Paths.document_path(ctx.company, ctx.document) |> Paths.to_url()

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]
      assert email.html_body =~ "🎉 &lt;b&gt;&amp;&lt;/b&gt;"
      refute email.html_body =~ "🎉 <b>&</b>"
      assert email.text_body =~ "🎉 <b>&</b>"

      for body <- [email.html_body, email.text_body] do
        assert body =~ document_url
        refute body =~ message_url
      end

      true
    end)
  end

  test "a standalone email names the project check-in that received the reaction", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_check_in(:check_in, :project, :creator)

    enqueue_reaction(ctx, :project_check_in, ctx.check_in, "👍")

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)

    assert_email_sent(fn email ->
      assert email.subject == "Reactions to your project check-in"
      url = Paths.project_check_in_path(ctx.company, ctx.check_in) |> Paths.to_url()
      assert email.html_body =~ url
      assert email.text_body =~ url
      true
    end)
  end

  defp enqueue_reaction(ctx, type, target, emoji) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, reaction} = ReactionAdding.run(ctx.alicia_jones, target.id, type, emoji)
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
