defmodule OperatelyEmail.Emails.CommentAddedEmailTest do
  use Operately.DataCase

  import Swoosh.TestAssertions

  alias Operately.Activities.Activity
  alias OperatelyEmail.Emails.{CommentAddedEmail, DiscussionCommentSubmittedEmail, GoalDiscussionCreationEmail, ProjectDiscussionSubmittedEmail}
  alias OperatelyWeb.Paths

  test "all supported comment contexts use complete localized subjects and headings" do
    author = %{full_name: "Ana Silva"}
    for {context, english, portuguese} <- [
          {{:goal_timeframe_editing, nil}, "commented on the goal timeframe change", "comentou na alteração do período do objetivo"},
          {{:goal_closing, nil}, "commented on the goal closing", "comentou no encerramento do objetivo"},
          {{:goal_reopening, nil}, "commented on the goal reopening", "comentou na reabertura do objetivo"},
          {{:project_resuming, nil}, "commented on the project resumption", "comentou na retomada do projeto"},
          {{:project_pausing, nil}, "commented on the project pausing", "comentou na pausa do projeto"},
          {{:discussion, "Title <literal>"}, "commented on: Title <literal>", "comentou em: Title <literal>"}
        ], {locale, expected} <- [{"en", english}, {"pt_BR", portuguese}, {"nl", english}] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        assert CommentAddedEmail.subject_text(author, "Space <literal>", context) == "(Space <literal>) Ana S. #{expected}"
        assert CommentAddedEmail.heading(author, context) == "Ana S. #{expected}"
      end)
    end
  end

  test "goal and project discussion comments preserve context, content and destinations" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_goal_discussion(:goal_discussion, :goal, title: "Goal <literal>")
      |> Factory.add_project_discussion(:project_discussion, :project, title: "Project <literal>")

    for discussion <- [:goal_discussion, :project_discussion] do
      ctx = Factory.add_comment(ctx, :comment, discussion, content: Operately.Support.RichText.rich_text("Literal comment"))
      discussion = Map.fetch!(ctx, discussion)
      {activity, path} = historical_reply(ctx, discussion)
      title = discussion.title
      link = Paths.to_url(path)

      for {locale, expected} <- [{"en", "commented on:"}, {"pt_BR", "comentou em:"}, {"nl", "commented on:"}] do
        flush_emails()
        Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
          CommentAddedEmail.send(ctx.creator, activity)
          item = CommentAddedEmail.buffered_item(ctx.creator, activity)
          assert item.headline == "#{expected} #{title}"
          assert item.item_url == link
        end)

        assert_email_sent(fn email ->
          assert email.subject =~ "#{expected} #{title}"
          assert email.text_body =~ "#{expected} #{title}"
          assert email.text_body =~ link
          assert email.html_body =~ "Literal comment"
          assert email.html_body =~ "&lt;literal&gt;"
          refute email.html_body =~ "<literal>"
          true
        end)
      end
    end
  end

  test "publication and reply emails link to the discussion and group under its owner" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_goal(:goal, :space)
      |> Factory.add_project_discussion(:project_discussion, :project)
      |> Factory.add_goal_discussion(:goal_discussion, :goal)
      |> Factory.add_comment(:project_reply, :project_discussion)
      |> Factory.add_comment(:goal_reply, :goal_discussion)

    for {owner_type, owner, email, activity, path} <- [
          {:project, ctx.project, ProjectDiscussionSubmittedEmail, Repo.get_by!(Activity, action: "project_discussion_submitted"), Paths.project_discussion_path(ctx.company, ctx.project_discussion)},
          {:project, ctx.project, DiscussionCommentSubmittedEmail, reply_activity(ctx.project_reply), Paths.project_discussion_path(ctx.company, ctx.project_discussion, ctx.project_reply)},
          {:goal, ctx.goal, GoalDiscussionCreationEmail, Repo.get_by!(Activity, action: "goal_discussion_creation"), Paths.goal_discussion_path(ctx.company, ctx.goal_discussion)},
          {:goal, ctx.goal, DiscussionCommentSubmittedEmail, reply_activity(ctx.goal_reply), Paths.goal_discussion_path(ctx.company, ctx.goal_discussion, ctx.goal_reply)}
        ] do
      flush_emails()
      url = Paths.to_url(path)
      email.send(ctx.creator, activity)

      assert_email_sent(fn sent ->
        assert sent.subject =~ owner.name
        assert sent.text_body =~ url
        assert sent.html_body =~ url
        true
      end)

      assert %{parent_type: ^owner_type, parent_id: owner_id, item_url: ^url} = email.buffered_item(ctx.creator, activity)
      assert owner_id == owner.id
    end
  end

  defp reply_activity(comment) do
    Repo.one!(from a in Activity, where: a.action == "discussion_comment_submitted" and a.content["comment_id"] == ^comment.id)
  end

  defp historical_reply(ctx, discussion) do
    {action, owner, path} =
      if discussion.goal_id do
        {"goal_discussion_creation", %{"goal_id" => discussion.goal_id}, Paths.goal_discussion_path(ctx.company, discussion, ctx.comment)}
      else
        {"project_discussion_submitted", %{"project_id" => discussion.project_id}, Paths.project_discussion_path(ctx.company, discussion, ctx.comment)}
      end

    creation = Repo.one!(from a in Activity, where: a.action == ^action and a.content["discussion_id"] == ^discussion.id)
    content = Map.merge(owner, %{"activity_id" => creation.id, "comment_thread_id" => discussion.id, "comment_id" => ctx.comment.id})
    reply = Operately.ActivitiesFixtures.activity_fixture(author_id: ctx.creator.id, action: "comment_added", content: content)
    {reply, path}
  end

  defp flush_emails do
    receive do
      {:email, _} -> flush_emails()
      {:emails, _} -> flush_emails()
    after
      0 -> :ok
    end
  end
end
