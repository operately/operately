defmodule OperatelyEmail.Emails.ProjectMilestoneCommentedEmailTest do
  use Operately.DataCase

  import Operately.ActivitiesFixtures
  import Operately.CommentsFixtures
  import Operately.CompaniesFixtures
  import Operately.GroupsFixtures
  import Operately.NotificationsFixtures
  import Operately.PeopleFixtures
  import Operately.ProjectsFixtures
  import Swoosh.TestAssertions

  alias Operately.Notifications.EmailWorker
  alias Operately.Updates
  alias OperatelyEmail.Emails.ProjectMilestoneCommentedEmail

  setup do
    company = company_fixture()
    author = person_fixture_with_account(%{company_id: company.id, full_name: "Michael Scott"})
    recipient = person_fixture_with_account(%{company_id: company.id, full_name: "Dwight Schrute"})
    group = group_fixture(author, %{company_id: company.id})

    project =
      project_fixture(%{
        company_id: company.id,
        creator_id: author.id,
        champion_id: author.id,
        reviewer_id: recipient.id,
        group_id: group.id,
        name: "Release Dunder Mifflin Infinity"
      })

    milestone = milestone_fixture(%{project_id: project.id, title: "Important Work"})

    {:ok, company: company, author: author, recipient: recipient, group: group, project: project, milestone: milestone}
  end

  test "status changes skip rich text rendering when the stored comment content is empty", ctx do
    comment = comment_fixture(ctx.author, %{content: %{}})
    activity = milestone_comment_activity(ctx, comment, "complete")

    flush_emails()
    ProjectMilestoneCommentedEmail.send(ctx.recipient, activity)

    assert_email_sent(fn email ->
      assert email.subject =~ "completed the Important Work milestone"
      assert email.html_body =~ "View Milestone"
      assert email.text_body =~ "Link:"
      true
    end)
  end

  test "skips individual delivery when a queued milestone comment is deleted", ctx do
    comment = milestone_comment(ctx)
    activity = milestone_comment_activity(ctx, comment, "none")
    notification = notification_fixture(activity_id: activity.id, person_id: ctx.recipient.id, email_sent: false, email_sent_at: nil)
    {:ok, _} = Updates.delete_comment(comment)
    flush_emails()

    assert {:ok, :skipped} = EmailWorker.deliver(notification)
    refute_email_sent()
  end

  test "skips the digest item when a queued milestone comment is deleted", ctx do
    comment = milestone_comment(ctx)
    activity = milestone_comment_activity(ctx, comment, "none")
    {:ok, _} = Updates.delete_comment(comment)

    assert :skip = ProjectMilestoneCommentedEmail.buffered_item(ctx.recipient, activity)
  end

  test "comment and status-change subjects translate with unchanged action identifiers", ctx do
    for {action, english, portuguese} <- [
          {"none", "commented on the Important Work milestone", "comentou no marco Important Work"},
          {"complete", "completed the Important Work milestone", "concluiu o marco Important Work"},
          {"reopen", "re-opened the Important Work milestone", "reabriu o marco Important Work"}
        ], {locale, expected} <- [{"en", english}, {"pt_BR", portuguese}, {"nl", english}] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        assert ProjectMilestoneCommentedEmail.subject_text(ctx.author, ctx.project, ctx.milestone, action) ==
          "(#{ctx.project.name}) Michael S. #{expected}"
      end)
    end
  end

  defp milestone_comment(ctx) do
    comment_fixture(ctx.author, %{entity_type: :project_milestone, entity_id: ctx.milestone.id})
  end

  defp milestone_comment_activity(ctx, comment, action) do
    activity_fixture(%{
      author_id: ctx.author.id,
      action: "project_milestone_commented",
      content: %{
        "company_id" => ctx.company.id,
        "space_id" => ctx.group.id,
        "project_id" => ctx.project.id,
        "milestone_id" => ctx.milestone.id,
        "comment_id" => comment.id,
        "comment_action" => action
      }
    })
  end

  defp flush_emails do
    receive do
      {:email, _email} -> flush_emails()
      {:emails, _emails} -> flush_emails()
    after
      0 -> :ok
    end
  end
end
