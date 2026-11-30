defmodule OperatelyWeb.Api.People.UpdateTest do
  use OperatelyWeb.TurboCase

  import Operately.PeopleFixtures

  alias Operately.Billing
  alias Operately.Support.RichText

  describe "security" do
    test "it requires authentication", ctx do
      assert {401, _} = mutation(ctx.conn, [:people, :update], %{})
    end

    test "if extra fields are provided, it is an error and won't update the profile", ctx do
      assert {400, %{message: "Unknown input field: password"}} = mutation(ctx.conn, [:people, :update], %{password: "hack"})
    end
  end

  describe "updating someone else's profile" do
    setup :register_and_log_in_account

    setup ctx do
      person =
        person_fixture(%{
          company_id: ctx.company.id,
          full_name: "Jane Doe",
          title: "Software Engineer",
          timezone: "America/New_York",
          theme: "light"
        })

      Map.put(ctx, :company_member, person)
    end

    test "when I'm an admin, it updates the profile", ctx do
      promote_me_to_admin(ctx)
      {:ok, _} = Operately.People.update_person(ctx.company_member, %{title_setup_pending: true})

      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.company_member),
                 full_name: "John Doe",
                 title: "Software Developer",
                 timezone: "America/New_Jersey"
               })

      person = Operately.People.get_person!(ctx.company_member.id)

      assert person.full_name == "John Doe"
      assert person.title == "Software Developer"
      refute person.title_setup_pending
      assert person.timezone == "America/New_Jersey"
    end

    test "an admin cannot dismiss another member's role setup", ctx do
      promote_me_to_admin(ctx)
      {:ok, _} = Operately.People.update_person(ctx.company_member, %{title_setup_pending: true})

      assert {200, _} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.company_member), title_setup_pending: false
               })

      assert Repo.reload!(ctx.company_member).title_setup_pending
    end

    test "when I'm an admin, it ignores language changes for someone else", ctx do
      promote_me_to_admin(ctx)

      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.company_member),
                 language: "pt-BR"
               })

      person = Operately.People.get_person!(ctx.company_member.id)

      assert person.language == nil
    end

    test "when I'm an admin, it ignores description changes", ctx do
      promote_me_to_admin(ctx)

      {:ok, _} = Operately.People.update_person(ctx.company_member, %{description: RichText.rich_text("Original description")})

      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.company_member),
                 description: RichText.rich_text("New description", :as_string)
               })

      person = Operately.People.get_person!(ctx.company_member.id)

      assert person.description == RichText.rich_text("Original description")
    end

    test "when I'm not an admin, it doesn't update the profile", ctx do
      assert {403, %{}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.company_member),
                 full_name: "John Doe",
                 title: "Software Developer",
                 timezone: "America/New_Jersey"
               })

      person = Operately.People.get_person!(ctx.company_member.id)

      assert person.full_name == "Jane Doe"
      assert person.title == "Software Engineer"
      assert person.timezone == "America/New_York"
    end
  end

  describe "updating my own profile" do
    setup :register_and_log_in_account

    test "saving a role completes setup atomically", ctx do
      {:ok, _} = Operately.People.update_person(ctx.person, %{title_setup_pending: true})

      assert {200, _} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person), title: "Designer"
               })

      person = Repo.reload!(ctx.person)
      assert person.title == "Designer"
      refute person.title_setup_pending
    end

    test "clearing an existing title keeps setup complete", ctx do
      {:ok, person} = Operately.People.update_person(ctx.person, %{title: "Designer", title_setup_pending: false})

      assert {200, _} = mutation(ctx.conn, [:people, :update], %{id: Paths.person_id(person), title: ""})

      person = Repo.reload!(person)
      assert is_nil(person.title)
      refute person.title_setup_pending
    end

    test "role setup is independent for each company membership", ctx do
      ctx = Factory.add_company(ctx, :other_company, ctx.account)
      other_member = Operately.People.get_person(ctx.account, ctx.other_company)
      {:ok, _} = Operately.People.update_person(ctx.person, %{title_setup_pending: true})
      {:ok, _} = Operately.People.update_person(other_member, %{title_setup_pending: true})

      assert {200, _} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person), title_setup_pending: false
               })

      refute Repo.reload!(ctx.person).title_setup_pending
      assert Repo.reload!(other_member).title_setup_pending
    end

    test "skipping role setup preserves the profile", ctx do
      {:ok, _} = Operately.People.update_person(ctx.person, %{title_setup_pending: true})

      assert {200, _} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person), title_setup_pending: false
               })

      person = Repo.reload!(ctx.person)
      assert person.title == ctx.person.title
      refute person.title_setup_pending
    end

    test "a failed profile update leaves role setup pending", ctx do
      {:ok, _} = Operately.People.update_person(ctx.person, %{title_setup_pending: true})

      assert {400, _} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person), full_name: "", title_setup_pending: false
               })

      assert Repo.reload!(ctx.person).title_setup_pending
    end

    test "it updates the profile", ctx do
      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 full_name: "John Doe",
                 title: "Software Engineer",
                 timezone: "America/New_York"
               })

      person = Operately.People.get_person!(ctx.person.id)

      assert person.full_name == "John Doe"
      assert person.title == "Software Engineer"
      assert person.timezone == "America/New_York"
    end

    test "it updates the description", ctx do
      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 description: RichText.rich_text("Bio goes here", :as_string)
               })

      person = Operately.People.get_person!(ctx.person.id)

      assert person.description == RichText.rich_text("Bio goes here")
    end

    test "inputs that are not provided are not updated", ctx do
      {:ok, person} = Operately.People.update_person(ctx.person, %{title_setup_pending: true})

      assert {200, %{person: %{}}} = mutation(ctx.conn, [:people, :update], %{id: Paths.person_id(person), full_name: "John Doe"})

      person = Operately.People.get_person!(person.id)

      assert person.full_name == "John Doe"
      assert person.title == ctx.person.title
      assert person.title_setup_pending
      assert person.timezone == ctx.person.timezone
    end

    test "it updates notification preferences", ctx do
      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 notify_about_assignments: false,
                 notify_on_mention: false,
                 send_daily_summary: false,
                 email_window_minutes: 30,
                 daily_summary_delivery_time: "09:00"
               })

      person = Operately.People.get_person!(ctx.person.id)

      assert Operately.People.Person.email_preference(person) == :buffered
      assert Operately.People.Person.email_window_minutes(person) == 30
      refute Operately.People.Person.notify_about_assignments?(person)
      refute Operately.People.Person.notify_on_mention?(person)
      refute Operately.People.Person.send_daily_summary?(person)
      assert Operately.People.Person.daily_summary_delivery_time(person) == "09:00"
    end

    test "it rejects updates when the company is read-only", ctx do
      put_company_in_read_only(ctx.company)

      assert {403, %{}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 full_name: "John Doe"
               })

      person = Operately.People.get_person!(ctx.person.id)
      assert person.full_name == ctx.person.full_name
    end

    test "it updates display preferences", ctx do
      assert {200, %{person: %{}}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 time_format: "hour_24"
               })

      person = Operately.People.get_person!(ctx.person.id)

      assert Operately.People.Person.time_format(person) == :hour_24
    end

    for language <- ["pt-BR", "de", "ru", "fr", "es"] do
      test "it persists #{language} independently of timezone and time format", ctx do
        assert {200, %{person: %{}}} =
                 mutation(ctx.conn, [:people, :update], %{
                   id: Paths.person_id(ctx.person),
                   language: unquote(language),
                   timezone: "America/Sao_Paulo",
                   time_format: "hour_24"
                 })

        person = Operately.People.get_person!(ctx.person.id)

        assert person.language == unquote(language)
        assert person.timezone == "America/Sao_Paulo"
        assert Operately.People.Person.time_format(person) == :hour_24
      end

      test "it keeps saved #{language} for every company", ctx do
        assert {200, %{person: %{}}} =
                 mutation(ctx.conn, [:people, :update], %{
                   id: Paths.person_id(ctx.person),
                   language: unquote(language)
                 })

        person = Operately.People.get_person!(ctx.person.id)

        assert person.language == unquote(language)
      end
    end

    test "it rejects unsupported languages", ctx do
      assert {400, %{}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 language: "nl"
               })
    end

    test "it rejects invalid display preferences", ctx do
      assert {400, %{}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 time_format: "military"
               })
    end

    test "it rejects invalid notification preferences", ctx do
      assert {400, %{}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 email_window_minutes: 7
               })
    end

    test "it rejects invalid daily summary delivery time", ctx do
      assert {400, %{}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 daily_summary_delivery_time: "18:45"
               })
    end

    test "it rejects a manager from another company", ctx do
      other = Factory.setup(%{})
      inputs = %{id: Paths.person_id(ctx.person), manager_id: Paths.person_id(other.creator)}

      assert {400, _} = mutation(ctx.conn, [:people, :update], inputs)
      assert is_nil(Repo.reload!(ctx.person).manager_id)
    end

    test "it rejects a manager that would create a reporting cycle", ctx do
      report = person_fixture(%{company_id: ctx.company.id, full_name: "Report Person", manager_id: ctx.person.id})

      assert {400, %{message: "This would create a circular reporting relationship"}} =
               mutation(ctx.conn, [:people, :update], %{
                 id: Paths.person_id(ctx.person),
                 manager_id: Paths.person_id(report)
               })
    end
  end

  defp promote_me_to_admin(ctx) do
    group = Operately.Access.get_group!(company_id: ctx.company.id, tag: :full_access)
    cs = Operately.Access.GroupMembership.changeset(%{group_id: group.id, person_id: ctx.person.id})
    Operately.Repo.insert(cs)
  end

  defp put_company_in_read_only(company) do
    {:ok, account} = Billing.get_or_create_billing_account(company)

    {:ok, _account} =
      Billing.update_billing_account(account, %{
        access_state: :read_only,
        access_state_reason: :past_due,
        access_state_started_at: DateTime.utc_now(),
        access_state_ends_at: nil
      })
  end
end
