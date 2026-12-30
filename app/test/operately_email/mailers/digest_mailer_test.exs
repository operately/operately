defmodule OperatelyEmail.Mailers.DigestMailerTest do
  use Operately.DataCase

  import Operately.CompaniesFixtures
  import Operately.PeopleFixtures

  alias Operately.Activities.Activity
  alias OperatelyWeb.{DesktopLinks, Paths}
  alias OperatelyEmail.Emails.GoalCheckInEmail
  alias OperatelyEmail.Mailers.DigestMailer

  setup do
    company = company_fixture()
    person = person_fixture_with_account(%{company_id: company.id})

    {:ok, batch} =
      Operately.Notifications.create_email_batch(%{
        person_id: person.id,
        status: :scheduled,
        window_minutes: 5,
        window_started_at: ~N[2026-04-02 10:00:00],
        send_at: ~N[2026-04-02 10:05:00]
      })

    {:ok, company: company, person: person, batch: batch}
  end

  test "sends digest email successfully", ctx do
    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      }
    ]

    assert {:ok, _} = DigestMailer.send(ctx.person, ctx.batch, digest_items)
  end

  test "groups digest items by parent resource", ctx do
    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      },
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 2",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-2",
        actor_name: "Jane D.",
        occurred_at: ~N[2026-04-02 10:02:00],
        coalesce_key: nil
      },
      %{
        parent_id: "project-1",
        parent_type: :project,
        parent_name: "Project Alpha",
        headline: "Activity 3",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/project-1/activity-3",
        actor_name: "Bob D.",
        occurred_at: ~N[2026-04-02 10:03:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_digest_email(ctx.person, ctx.batch, digest_items)

    assert email.html_body =~ "Goal 1"
    assert email.html_body =~ "Project Alpha"
    assert email.html_body =~ "Activity 1"
    assert email.html_body =~ "Activity 2"
    assert email.html_body =~ "Activity 3"
  end

  for {parent_type, label} <- [project: "Project", space: "Space", goal: "Goal"] do
    test "preserves the English #{label} label in buffered and daily digests", ctx do
      items = [
        %{
          parent_id: "parent-1",
          parent_type: unquote(parent_type),
          parent_name: "User-authored name",
          headline: "created the task \"Call leads\"",
          excerpt_html: nil,
          excerpt_text: nil,
          item_url: "https://example.com/task-1",
          actor_name: "John D.",
          occurred_at: ~N[2026-04-02 10:01:00],
          coalesce_key: nil
        }
      ]

      for email <- [DigestMailer.build_digest_email(ctx.person, ctx.batch, items), DigestMailer.build_daily_summary_email(ctx.person, items)] do
        assert email.html_body =~ ~r/>\s*#{unquote(label)}\s*</
        assert email.html_body =~ "User-authored name"
        assert email.text_body =~ "User-authored name (1 update)"
      end
    end
  end

  test "links parent group title when parent url is available", ctx do
    digest_items = [
      %{
        parent_id: "project-1",
        parent_type: :project,
        parent_name: "Project Alpha",
        parent_url: "https://example.com/project-1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/project-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_digest_email(ctx.person, ctx.batch, digest_items)

    assert email.html_body =~ ~s(<a href="https://example.com/project-1")
    assert email.text_body =~ "https://example.com/project-1"
  end

  test "renders parent group title without a link when parent url is unavailable", ctx do
    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_digest_email(ctx.person, ctx.batch, digest_items)

    assert email.html_body =~ "Goal 1"
  end

  test "orders items chronologically within parent groups", ctx do
    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 2",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-2",
        actor_name: "Jane D.",
        occurred_at: ~N[2026-04-02 10:02:00],
        coalesce_key: nil
      },
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_digest_email(ctx.person, ctx.batch, digest_items)

    activity_1_pos = :binary.match(email.html_body, "Activity 1") |> elem(0)
    activity_2_pos = :binary.match(email.html_body, "Activity 2") |> elem(0)

    assert activity_1_pos < activity_2_pos, "Activity 1 should appear before Activity 2 (chronological order)"
  end

  test "orders parent groups by earliest activity time", ctx do
    digest_items = [
      %{
        parent_id: "project-1",
        parent_type: :project,
        parent_name: "Project Alpha",
        headline: "Activity 3",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/project-1/activity-3",
        actor_name: "Bob D.",
        occurred_at: ~N[2026-04-02 10:03:00],
        coalesce_key: nil
      },
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_digest_email(ctx.person, ctx.batch, digest_items)

    goal_pos = :binary.match(email.html_body, "Goal 1") |> elem(0)
    project_pos = :binary.match(email.html_body, "Project Alpha") |> elem(0)

    assert goal_pos < project_pos, "Goal 1 should appear before Project Alpha (earliest activity first)"
  end

  test "describes one update using the activity and its place", ctx do
    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_digest_email(ctx.person, ctx.batch, digest_items)

    assert_digest_subject(email, "Goal 1: John D. Activity 1")
    assert email.html_body =~ "View update"
    assert email.text_body =~ "Goal 1 (1 update)"
  end

  test "keeps English digest copy for an English recipient", ctx do
    {:ok, person} = Operately.People.update_person(ctx.person, %{language: "en"})
    person = %{person | company: ctx.company}

    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "created the task \"Call leads\"",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      },
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "created the task \"Follow up\"",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-2",
        actor_name: "Jane D.",
        occurred_at: ~N[2026-04-02 10:02:00],
        coalesce_key: nil
      }
    ]

    email =
      Operately.I18n.EffectiveLanguage.with_locale(person, fn ->
        DigestMailer.build_digest_email(person, ctx.batch, digest_items)
      end)

    assert email.subject == "2 updates in Goal 1"
    assert email.html_body =~ "Manage email settings"
    assert email.text_body =~ "Goal 1 (2 updates)"
  end

  test "renders Portuguese digest copy for a pt-BR recipient", ctx do
    company = ctx.company
    {:ok, person} = Operately.People.update_person(ctx.person, %{language: "pt-BR"})
    person = %{person | company: company}

    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "criou a tarefa \"Call leads\"",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      },
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "criou a tarefa \"Follow up\"",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/goal-1/activity-2",
        actor_name: "Jane D.",
        occurred_at: ~N[2026-04-02 10:02:00],
        coalesce_key: nil
      }
    ]

    email =
      Operately.I18n.EffectiveLanguage.with_locale(person, fn ->
        DigestMailer.build_digest_email(person, ctx.batch, digest_items)
      end)

    assert_digest_subject(email, "2 atualizações em Goal 1")
    assert email.html_body =~ "Objetivo"
    assert email.html_body =~ "Gerenciar configurações de e-mail"
    assert email.html_body =~ "Ver atualização"
    assert email.text_body =~ "Goal 1 (2 atualizações)"
  end

  test "builds daily summary digest email with the same grouped rendering", ctx do
    digest_items = [
      %{
        parent_id: "goal-1",
        parent_type: :goal,
        parent_name: "Goal 1",
        headline: "Activity 1",
        excerpt_html: "<p>Hello</p>",
        excerpt_text: "Hello",
        item_url: "https://example.com/goal-1/activity-1",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      },
      %{
        parent_id: "project-1",
        parent_type: :project,
        parent_name: "Project Alpha",
        headline: "Activity 2",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/project-1/activity-2",
        actor_name: "Jane D.",
        occurred_at: ~N[2026-04-02 10:02:00],
        coalesce_key: nil
      }
    ]

    email = DigestMailer.build_daily_summary_email(ctx.person, digest_items)

    assert_digest_subject(email, "2 updates across Goal 1 and Project Alpha")
    assert email.html_body =~ "Goal 1"
    assert email.html_body =~ "Project Alpha"
  end

  test "goal check-in subjects and links reflect the recipient's pending reviews at send time", ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_space(:space)
      |> Factory.add_space_member(:reviewer, :space)
      |> Factory.add_goal(:activation, :space, name: "Activation", reviewer: :reviewer)
      |> Factory.add_goal(:retention, :space, name: "Retention", reviewer: :reviewer)
      |> Factory.add_goal_update(:first_check_in, :activation, :creator)
      |> Factory.add_goal_update(:second_check_in, :retention, :creator)

    items =
      for update <- [ctx.first_check_in, ctx.second_check_in] do
        activity = Repo.one!(from(a in Activity, where: a.action == "goal_check_in" and a.content["update_id"] == ^update.id))
        item = GoalCheckInEmail.buffered_item(ctx.reviewer, activity)
        assert item.item_url == Paths.to_url(Paths.goal_check_in_path(ctx.company, update))
        item
      end

    assert_goal_review_digest(ctx.reviewer, items, "2 goal check-ins need your review", ["Review check-in", "Review check-in"])
    assert_goal_review_digest(ctx.creator, items, "2 updates across Activation and Retention", ["View update", "View update"])

    Factory.acknowledge_goal_update(ctx, :second_check_in, :reviewer)
    assert_goal_review_digest(ctx.reviewer, items, "1 goal check-in needs your review", ["Review check-in", "View update"])

    Gettext.with_locale(OperatelyWeb.Gettext, "de", fn ->
      assert_goal_review_digest(ctx.reviewer, items, "Bitte prüfe 1 Ziel-Check-in", ["Check-in prüfen", "Update ansehen"])
    end)
  end

  test "names the two busiest places and counts the remaining places in both digests", ctx do
    places = [
      {:space, "People", 1},
      {:goal, "Growth & GTM", 2},
      {:project, "Website launch", 3},
      {:project, "Partners", 1}
    ]

    items =
      for {type, name, count} <- places, _ <- 1..count do
        digest_item(%{parent_type: type, parent_id: name, parent_name: name})
      end

    for email <- [DigestMailer.build_digest_email(ctx.person, ctx.batch, items), DigestMailer.build_daily_summary_email(ctx.person, items)] do
      assert_digest_subject(email, "7 updates across Website launch, Growth & GTM, and 2 others")
      assert email.text_body =~ "People (1 update)"
      assert email.text_body =~ "Partners (1 update)"
    end

    items = Enum.reject(items, &(&1.parent_name == "Partners"))
    email = DigestMailer.build_daily_summary_email(ctx.person, items)
    assert email.subject == "6 updates across Website launch, Growth & GTM, and 1 other"
  end

  test "uses the recipient locale for comment plurals and groups by document identity", ctx do
    item = digest_item(%{summary: {:document_comment, "document-1", "Launch & GTM"}})

    Gettext.with_locale(OperatelyWeb.Gettext, "ru", fn ->
      for {count, words} <- [{3, "новых комментария"}, {5, "новых комментариев"}, {21, "новый комментарий"}] do
        email = DigestMailer.build_daily_summary_email(ctx.person, List.duplicate(item, count))
        assert_digest_subject(email, "#{count} #{words} к документу «Launch & GTM»")
      end
    end)

    other_item = %{item | summary: {:document_comment, "document-2", "Launch & GTM"}}
    email = DigestMailer.build_daily_summary_email(ctx.person, [item, other_item])
    assert email.subject == "2 updates in Website launch"
  end

  test "empty buffered and daily digests use zero updates in translated languages and fallback", ctx do
    for {locale, subject, empty} <- [
          {"en", "You have 0 new updates", "No new updates."},
          {"pt_BR", "Você tem 0 novas atualizações", "Nenhuma atualização nova."},
          {"de", "Du hast 0 neue Updates", "Keine neuen Updates."},
          {"nl", "You have 0 new updates", "No new updates."}
        ] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        for email <- [DigestMailer.build_digest_email(ctx.person, ctx.batch, []), DigestMailer.build_daily_summary_email(ctx.person, [])] do
          assert email.subject == subject
          assert email.html_body =~ empty
          assert email.text_body =~ empty
        end
      end)
    end
  end

  test "localized single and grouped digest items escape names and retain links", ctx do
    for {locale, escaped_headline} <- [
          {"pt_BR", "moveu a tarefa &quot;Task &lt;script&gt; &amp; literal&quot;"},
          {"de", "hat die Aufgabe „Task &lt;script&gt; &amp; literal“ verschoben"}
        ] do
      Gettext.with_locale(OperatelyWeb.Gettext, locale, fn ->
        headline = Gettext.dgettext(OperatelyWeb.Gettext, "messages", "moved the task \"%{task_name}\"", task_name: "Task <script> & literal")
        item = %{
          parent_id: "project",
          parent_type: :project,
          parent_name: "Project <literal>",
          actor_name: "<Ana> S.",
          headline: headline,
          excerpt_html: "<p>Literal comment</p>",
          excerpt_text: "Literal comment",
          item_url: "https://example.com/task?literal=1",
          occurred_at: ~N[2026-04-02 10:00:00],
          coalesce_key: nil
        }

        for items <- [[item], [item, %{item | occurred_at: ~N[2026-04-02 10:01:00]}]],
            email <- [DigestMailer.build_digest_email(ctx.person, ctx.batch, items), DigestMailer.build_daily_summary_email(ctx.person, items)] do
          assert email.html_body =~ "&lt;Ana&gt; S."
          assert email.html_body =~ escaped_headline
          assert email.html_body =~ "Project &lt;literal&gt;"
          refute email.html_body =~ "<script>"
          assert email.html_body =~ item.item_url
          assert email.text_body =~ headline
          assert email.text_body =~ "<Ana> S."
          assert email.text_body =~ "Literal comment"
          assert email.text_body =~ item.item_url
        end
      end)
    end
  end

  defp assert_goal_review_digest(person, items, subject, labels) do
    for email <- [DigestMailer.build_digest_email(person, nil, items), DigestMailer.build_daily_summary_email(person, items)] do
      assert_digest_subject(email, subject)

      document = Floki.parse_document!(email.html_body)

      for {item, label} <- Enum.zip(items, labels) do
        [link] = Floki.find(document, "a[href^='#{item.item_url}?']")
        [url] = Floki.attribute(link, "href")
        uri = URI.parse(url)
        token = URI.decode_query(uri.query)["r"]
        assert {:ok, %{recipient_id: recipient_id}} = DesktopLinks.resolve(uri.path, token)
        assert recipient_id == person.account_id
        assert Floki.text(link) == label
        assert email.text_body =~ "#{label}: #{url}"
      end
    end
  end

  defp assert_digest_subject(email, subject) do
    escaped_subject = subject |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string() |> Regex.escape()

    assert email.subject == subject
    assert email.html_body =~ ~r{<td>\s*#{escaped_subject}\s*</td>}
    assert String.starts_with?(email.text_body, subject <> "\n")
  end

  defp digest_item(overrides) do
    Map.merge(
      %{
        parent_id: "project-1",
        parent_type: :project,
        parent_name: "Website launch",
        headline: "commented on a document",
        excerpt_html: nil,
        excerpt_text: nil,
        item_url: "https://example.com/activity",
        actor_name: "John D.",
        occurred_at: ~N[2026-04-02 10:01:00],
        coalesce_key: nil
      },
      overrides
    )
  end
end
