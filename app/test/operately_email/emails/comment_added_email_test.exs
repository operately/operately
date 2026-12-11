defmodule OperatelyEmail.Emails.CommentAddedEmailTest do
  use Operately.DataCase

  import Swoosh.TestAssertions

  alias Operately.Activities.Activity
  alias OperatelyEmail.Emails.{CommentAddedEmail, DiscussionCommentSubmittedEmail, GoalDiscussionCreationEmail, ProjectDiscussionSubmittedEmail}
  alias OperatelyWeb.{DesktopLinks, Paths}

  test "all supported comment contexts use complete localized subjects and headings" do
    author = %{full_name: "Ana Silva"}
    for {context, english, portuguese} <- [
          {"goal_timeframe_editing", "commented on the goal timeframe change", "comentou na alteração do período do objetivo"},
          {"goal_closing", "commented on the goal closing", "comentou no encerramento do objetivo"},
          {"goal_reopening", "commented on the goal reopening", "comentou na reabertura do objetivo"},
          {"project_resuming", "commented on the project resumption", "comentou na retomada do projeto"},
          {"project_pausing", "commented on the project pausing", "comentou na pausa do projeto"}
        ], {locale, expected} <- [{"en", english}, {"pt_BR", portuguese}, {"nl", english}] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        assert CommentAddedEmail.subject_text(author, "Space <literal>", context) == "(Space <literal>) Ana S. #{expected}"
        assert CommentAddedEmail.heading(author, context) == "Ana S. #{expected}"
      end)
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

    recipient_id = ctx.creator.account_id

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
        expected_uri = URI.parse(url)
        base_url = URI.to_string(%{expected_uri | fragment: nil})
        [link] = sent.html_body |> Floki.parse_document!() |> Floki.attribute("a[href^='#{base_url}?']", "href")
        uri = URI.parse(link)
        assert %{uri | query: nil} == expected_uri
        assert %{"desktop_recipient" => token} = URI.decode_query(uri.query)
        assert {:ok, %{recipient_id: ^recipient_id}} = DesktopLinks.resolve(path, token)
        assert sent.text_body =~ link
        true
      end)

      assert %{parent_type: ^owner_type, parent_id: owner_id, item_url: ^url} = email.buffered_item(ctx.creator, activity)
      assert owner_id == owner.id
    end
  end

  defp reply_activity(comment) do
    Repo.one!(from a in Activity, where: a.action == "discussion_comment_submitted" and a.content["comment_id"] == ^comment.id)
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
