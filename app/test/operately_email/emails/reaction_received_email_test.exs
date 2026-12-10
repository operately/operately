defmodule OperatelyEmail.Emails.ReactionReceivedEmailTest do
  use Operately.DataCase

  import Swoosh.TestAssertions

  alias Operately.Notifications.{BufferedEmailWorker, Notification}
  alias Operately.Operations.ReactionAdding
  alias OperatelyWeb.Paths

  setup ctx do
    ctx
    |> Factory.setup()
    |> Factory.add_space(:space)
    |> Factory.add_messages_board(:board, :space)
    |> Factory.add_message(:message, :board, title: "Design <review>")
    |> Factory.add_space_member(:alicia_jones, :space)
  end

  test "a one-item batch emails the message author and links to the message", ctx do
    enqueue_reactions(ctx, [{:message, ctx.message}])

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)
    url = Paths.message_path(ctx.company, ctx.message) |> Paths.to_url()

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]
      assert email.html_body =~ url
      assert email.text_body =~ url
      assert email.html_body =~ "Design &lt;review&gt;"
      assert email.text_body =~ "Design <review>"
      true
    end)
  end

  test "a reaction joins an existing batch as a digest item", ctx do
    ctx =
      ctx
      |> Factory.add_resource_hub(:hub, :space, :creator)
      |> Factory.add_document(:document, :hub)

    enqueue_reactions(ctx, [{:message, ctx.message}, {:resource_hub_document, ctx.document}])

    flush_fixture_emails()
    assert :ok = deliver_reaction_batch(ctx.creator)

    assert_email_sent(fn email ->
      assert email.to == [{"", ctx.creator.email}]

      targets = [
        {"Reactions to your message", Paths.message_path(ctx.company, ctx.message)},
        {"Reactions to your document", Paths.document_path(ctx.company, ctx.document)}
      ]

      for {headline, path} <- targets do
        assert email.html_body =~ headline
        assert email.text_body =~ headline
        assert email.html_body =~ Paths.to_url(path)
        assert email.text_body =~ Paths.to_url(path)
      end

      true
    end)
  end

  test "a standalone email names the project check-in that received the reaction", ctx do
    ctx =
      ctx
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_check_in(:check_in, :project, :creator)

    enqueue_reactions(ctx, [{:project_check_in, ctx.check_in}])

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

  defp enqueue_reactions(ctx, targets) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      for {type, target} <- targets do
        assert {:ok, _} = ReactionAdding.run(ctx.alicia_jones, target.id, type, "👍")
      end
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
