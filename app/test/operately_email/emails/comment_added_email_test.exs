defmodule OperatelyEmail.Emails.CommentAddedEmailTest do
  use Operately.DataCase

  import Swoosh.TestAssertions

  alias Operately.Activities.Activity
  alias OperatelyEmail.Emails.{CommentAddedEmail, DiscussionCommentSubmittedEmail, ProjectDiscussionSubmittedEmail}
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

  test "project publication and reply emails link to their project discussion" do
    ctx =
      %{}
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_project(:project, :space)
      |> Factory.add_project_discussion(:discussion, :project)
      |> Factory.add_comment(:reply, :discussion)

    creation = Repo.one!(from a in Activity, where: a.action == "project_discussion_submitted" and a.content["discussion_id"] == ^ctx.discussion.id)
    reply = Repo.one!(from a in Activity, where: a.action == "discussion_comment_submitted" and a.content["comment_id"] == ^ctx.reply.id)

    for {email, activity, path} <- [
          {ProjectDiscussionSubmittedEmail, creation, Paths.project_discussion_path(ctx.company, ctx.discussion)},
          {DiscussionCommentSubmittedEmail, reply, Paths.project_discussion_path(ctx.company, ctx.discussion, ctx.reply)}
        ] do
      flush_emails()
      url = Paths.to_url(path)
      email.send(ctx.creator, activity)

      assert_email_sent(fn sent ->
        assert sent.subject =~ ctx.project.name
        assert sent.text_body =~ url
        true
      end)

      assert %{parent_type: :project, parent_id: project_id, item_url: ^url} = email.buffered_item(ctx.creator, activity)
      assert project_id == ctx.project.id
    end
  end

  defp historical_reply(ctx, %Operately.Messages.Message{} = discussion) do
    creation = Repo.one!(from a in Activity, where: a.action == "project_discussion_submitted" and a.content["discussion_id"] == ^discussion.id)

    reply =
      Operately.ActivitiesFixtures.activity_fixture(
        author_id: ctx.creator.id,
        action: "comment_added",
        content: %{
          "activity_id" => creation.id,
          "project_id" => ctx.project.id,
          "comment_thread_id" => discussion.id,
          "comment_id" => ctx.comment.id
        }
      )

    {reply, Paths.project_discussion_path(ctx.company, discussion, ctx.comment)}
  end

  defp historical_reply(ctx, _thread) do
    reply = Repo.one!(from a in Activity, where: a.action == "comment_added" and a.content["comment_id"] == ^ctx.comment.id)
    parent = Repo.get!(Activity, reply.content["activity_id"]) |> Repo.preload(:comment_thread)
    {reply, Paths.goal_activity_path(ctx.company, parent, ctx.comment)}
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
