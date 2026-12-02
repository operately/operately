defmodule Operately.PeopleTest do
  use Operately.DataCase
  use Oban.Testing, repo: Operately.Repo

  alias Operately.People
  alias Operately.People.Person
  alias Operately.Blobs.Blob
  alias Operately.Billing.NearLimitAlertEmailWorker
  alias Operately.Companies.Company
  alias Operately.Groups.Member
  alias Operately.Access

  describe "validate_active_company_members/2" do
    setup ctx do
      ctx |> Factory.setup() |> Factory.add_company_member(:member)
    end

    test "accepts active company members and ignores nil and duplicate IDs", ctx do
      assert :ok = People.validate_active_company_members(ctx.company.id, [ctx.creator.id, nil, ctx.member.id, ctx.member.id])
      assert :ok = People.validate_active_company_members(ctx.company.id, [])
      assert :ok = People.validate_active_company_members(ctx.company.id, [nil])
    end

    test "accepts active guests without company-wide visibility", ctx do
      {:ok, guest} = Operately.Operations.CompanyMemberConvertingToGuest.run(ctx.creator, ctx.member)
      assert {:error, :not_found} = Person.get(guest, id: guest.id)
      assert :ok = People.validate_active_company_members(ctx.company.id, [guest.id])
    end

    test "rejects a list containing a person from another company", ctx do
      other = Factory.setup(%{})
      assert {:error, :invalid_company_member} = People.validate_active_company_members(ctx.company.id, [ctx.member.id, other.creator.id])
    end

    test "rejects a list containing a missing person", ctx do
      assert {:error, :invalid_company_member} = People.validate_active_company_members(ctx.company.id, [ctx.member.id, Ecto.UUID.generate()])
    end

    test "rejects a person flagged as suspended", ctx do
      ctx.member |> Ecto.Changeset.change(suspended: true) |> Repo.update!()
      assert {:error, :invalid_company_member} = People.validate_active_company_members(ctx.company.id, [ctx.creator.id, ctx.member.id])
    end

    test "rejects a person with a suspension timestamp", ctx do
      ctx.member |> Ecto.Changeset.change(suspended_at: DateTime.utc_now() |> DateTime.truncate(:second)) |> Repo.update!()
      assert {:error, :invalid_company_member} = People.validate_active_company_members(ctx.company.id, [ctx.creator.id, ctx.member.id])
    end
  end

  describe "people" do
    import Operately.PeopleFixtures
    import Operately.CompaniesFixtures

    @invalid_attrs %{full_name: nil, title: nil}

    setup do
      company = company_fixture()
      person = person_fixture(company_id: company.id)

      {:ok, %{person: person}}
    end

    test "get_person!/1 returns the person with given id", ctx do
      assert People.get_person!(ctx.person.id) == ctx.person
    end

    @valid_company_attrs %{
      name: "some company"
    }

    @valid_person_attrs %{
      full_name: "some full_name",
      title: "some title",
      suspended: false
    }

    @valid_blob_attrs %{
      filename: "some_file.png",
      status: :uploaded,
      storage_type: :s3,
      content_type: "image/png",
      size: 1234
    }

    setup do
      {:ok, company} =
        %Company{}
        |> Company.changeset(@valid_company_attrs)
        |> Repo.insert()

      valid_person_attrs = Map.put(@valid_person_attrs, :company_id, company.id)

      {:ok, person} =
        %Person{}
        |> Person.changeset(valid_person_attrs)
        |> Repo.insert()

      valid_blob_attrs =
        Map.merge(@valid_blob_attrs, %{
          author_id: person.id,
          company_id: company.id
        })

      {:ok, blob} =
        %Blob{}
        |> Blob.changeset(valid_blob_attrs)
        |> Repo.insert()

      %{blob: blob}
    end

    test "create_person/1 with valid data creates a person", ctx do
      valid_attrs = %{
        full_name: "some full_name",
        title: "some title",
        company_id: ctx.person.company_id,
        avatar_blob_id: ctx.blob.id
      }

      assert {:ok, %Person{} = person} = People.create_person(valid_attrs)
      assert person.full_name == "some full_name"
      assert person.title == "some title"
    end

    test "create_person/1 enqueues a near-limit warning email when the company reaches 90 percent of the member limit", ctx do
      enable_billing(ctx.person.company_id)
      fill_company_to_member_count(ctx.person.company_id, 17)

      valid_attrs = %{
        full_name: "near threshold person",
        title: "some title",
        company_id: ctx.person.company_id
      }

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, %Person{}} = People.create_person(valid_attrs)
        assert length(all_enqueued(worker: NearLimitAlertEmailWorker)) == 1
      end)
    end

    test "create_person/1 enqueues a limit-reached email when the company hits the member limit", ctx do
      enable_billing(ctx.person.company_id)
      fill_company_to_one_below_member_limit(ctx.person.company_id)

      valid_attrs = %{
        full_name: "threshold person",
        title: "some title",
        company_id: ctx.person.company_id
      }

      Oban.Testing.with_testing_mode(:manual, fn ->
        assert {:ok, %Person{}} = People.create_person(valid_attrs)
        assert length(all_enqueued(worker: Operately.Billing.LimitBreachAlertEmailWorker)) == 1
      end)
    end

    test "person changeset populates default notification preferences when creating a person", ctx do
      changeset =
        Person.changeset(%Person{}, %{
          full_name: "some full_name",
          title: "some title",
          company_id: ctx.person.company_id
        })

      person = Ecto.Changeset.apply_changes(changeset)

      assert person.preferences.notifications.notify_about_assignments
      assert person.preferences.notifications.notify_on_mention
      refute person.preferences.notifications.send_daily_summary
      assert person.preferences.notifications.daily_summary_delivery_time == "18:00"
    end

    test "create_person/1 persists default notification preferences", ctx do
      valid_attrs = %{
        full_name: "with defaults",
        title: "some title",
        company_id: ctx.person.company_id
      }

      assert {:ok, %Person{} = person} = People.create_person(valid_attrs)

      assert person.preferences.notifications.notify_about_assignments
      assert person.preferences.notifications.notify_on_mention
      refute person.preferences.notifications.send_daily_summary
      assert person.preferences.notifications.daily_summary_delivery_time == "18:00"
    end

    test "create_person/1 with invalid data returns error changeset" do
      assert {:error, %Ecto.Changeset{}} = People.create_person(@invalid_attrs)
    end

    test "create_person/1 skips general space operations when the company's general space is missing", ctx do
      company = Operately.Companies.get_company!(ctx.person.company_id)
      general_space_id = company.company_space_id

      assert general_space_id

      {:ok, _} =
        company
        |> Company.changeset(%{company_space_id: nil})
        |> Repo.update()

      valid_attrs = %{
        full_name: "general space missing",
        title: "some title",
        company_id: company.id,
        avatar_blob_id: ctx.blob.id
      }

      assert {:ok, %Person{} = person} = People.create_person(valid_attrs)
      refute Repo.get_by(Member, group_id: general_space_id, person_id: person.id)

      context = Access.get_context(group_id: general_space_id)
      person_group = Access.get_group(person_id: person.id)

      refute Access.get_binding(context_id: context.id, group_id: person_group.id)
    end

    test "update_person/2 with valid data updates the person", ctx do
      update_attrs = %{
        full_name: "some updated full_name",
        title: "some updated title"
      }

      assert {:ok, %Person{} = person} = People.update_person(ctx.person, update_attrs)
      assert person.full_name == "some updated full_name"
      assert person.title == "some updated title"
    end

    test "update_person/2 merges nested preferences from a stale person", ctx do
      assert {:ok, _} = People.update_person(ctx.person, %{preferences: %{notifications: %{notify_on_mention: false}}})

      assert {:ok, person} = People.update_person(ctx.person, %{preferences: %{notifications: %{send_daily_summary: true}}})

      refute person.preferences.notifications.notify_on_mention
      assert person.preferences.notifications.send_daily_summary
      assert Repo.reload!(ctx.person).preferences == person.preferences
    end

    test "update_person/2 preserves newer preferences with string-keyed attributes", ctx do
      assert {:ok, _} = People.update_person(ctx.person, %{preferences: %{time_format: :hour_24}})

      assert {:ok, person} = People.update_person(ctx.person, %{"preferences" => %{"dismissed_product_release_id" => "v1.8"}})

      assert person.preferences.time_format == :hour_24
      assert person.preferences.dismissed_product_release_id == "v1.8"
      assert Repo.reload!(ctx.person).preferences == person.preferences
    end

    test "update_person/2 rejects invalid preferences without overwriting newer values", ctx do
      assert {:ok, current} = People.update_person(ctx.person, %{preferences: %{time_format: :hour_24}})

      assert {:error, %Ecto.Changeset{}} = People.update_person(ctx.person, %{preferences: %{time_format: :invalid}})
      assert Repo.reload!(ctx.person).preferences == current.preferences
    end

    test "update_person/2 with invalid data returns error changeset", ctx do
      assert {:error, %Ecto.Changeset{}} = People.update_person(ctx.person, @invalid_attrs)
      assert ctx.person == People.get_person!(ctx.person.id)
    end

    test "update_person/3 with valid avatar_blob_id updates the person", %{person: person, blob: blob} do
      update_attrs = %{
        full_name: "some updated full_name",
        title: "some updated title",
        avatar_blob_id: blob.id
      }

      assert {:ok, %Person{} = updated_person} = People.update_person(person, update_attrs)
      assert updated_person.full_name == "some updated full_name"
      assert updated_person.title == "some updated title"
      assert updated_person.avatar_blob_id == blob.id
    end

    test "change_person/1 returns a person changeset", ctx do
      assert %Ecto.Changeset{} = People.change_person(ctx.person)
    end
  end

  import Operately.PeopleFixtures
  alias Operately.People.{Account, AccountToken}

  describe "get_account_by_email/1" do
    test "does not return the account if the email does not exist" do
      refute People.get_account_by_email("unknown@example.com")
    end

    test "returns the account if the email exists" do
      %{id: id} = account = account_fixture()
      assert %Account{id: ^id} = People.get_account_by_email(account.email)
    end
  end

  describe "get_account_by_email_and_password/2" do
    test "does not return the account if the email does not exist" do
      refute People.get_account_by_email_and_password("unknown@example.com", "hello world!")
    end

    test "does not return the account if the password is not valid" do
      account = account_fixture()
      refute People.get_account_by_email_and_password(account.email, "invalid")
    end

    test "returns the account if the email and password are valid" do
      %{id: id} = account = account_fixture()

      assert %Account{id: ^id} =
               People.get_account_by_email_and_password(account.email, valid_account_password())
    end
  end

  describe "get_account!/1" do
    test "raises if id is invalid" do
      assert_raise Ecto.NoResultsError, fn ->
        People.get_account!("11111111-1111-1111-1111-111111111111")
      end
    end

    test "returns the account with the given id" do
      %{id: id} = account = account_fixture()
      assert %Account{id: ^id} = People.get_account!(account.id)
    end
  end

  describe "register_account/1" do
    test "requires email and password to be set" do
      {:error, changeset} = People.register_account(%{})

      assert %{
               password: ["can't be blank"],
               email: ["can't be blank"]
             } = errors_on(changeset)
    end

    test "validates email and password when given" do
      {:error, changeset} = People.register_account(%{email: "not valid", password: "not valid"})

      assert %{
               email: ["must have the @ sign and no spaces"],
               password: ["should be at least 12 character(s)"]
             } = errors_on(changeset)
    end

    test "validates maximum values for email and password for security" do
      too_long = String.duplicate("db", 128)
      {:error, changeset} = People.register_account(%{email: too_long, password: too_long})
      assert "should be at most 160 character(s)" in errors_on(changeset).email
      assert "should be at most 72 character(s)" in errors_on(changeset).password
    end

    test "validates email uniqueness" do
      %{email: email} = account_fixture()
      {:error, changeset} = People.register_account(%{email: email})
      assert "has already been taken" in errors_on(changeset).email

      # Now try with the upper cased email too, to check that email case is ignored.
      {:error, changeset} = People.register_account(%{email: String.upcase(email)})
      assert "has already been taken" in errors_on(changeset).email
    end

    test "registers accounts with a hashed password" do
      email = unique_account_email()
      {:ok, account} = People.register_account(valid_account_attributes(email: email))
      assert account.email == email
      assert is_binary(account.hashed_password)
      assert is_nil(account.confirmed_at)
      assert is_nil(account.password)
    end
  end

  describe "change_account_registration/2" do
    test "returns a changeset" do
      assert %Ecto.Changeset{} = changeset = People.change_account_registration(%Account{})
      assert Enum.sort(changeset.required) == [:email, :full_name, :password]
    end

    test "allows fields to be set" do
      email = unique_account_email()
      password = valid_account_password()

      changeset =
        People.change_account_registration(
          %Account{},
          valid_account_attributes(email: email, password: password)
        )

      assert changeset.valid?
      assert get_change(changeset, :email) == email
      assert get_change(changeset, :password) == password
      assert is_nil(get_change(changeset, :hashed_password))
    end
  end

  describe "change_account_email/2" do
    test "returns a account changeset" do
      assert %Ecto.Changeset{} = changeset = People.change_account_email(%Account{})
      assert changeset.required == [:email]
    end
  end

  describe "apply_account_email/3" do
    setup do
      %{account: account_fixture()}
    end

    test "requires email to change", %{account: account} do
      {:error, changeset} = People.apply_account_email(account, valid_account_password(), %{})
      assert %{email: ["did not change"]} = errors_on(changeset)
    end

    test "validates email", %{account: account} do
      {:error, changeset} =
        People.apply_account_email(account, valid_account_password(), %{email: "not valid"})

      assert %{email: ["must have the @ sign and no spaces"]} = errors_on(changeset)
    end

    test "validates maximum value for email for security", %{account: account} do
      too_long = String.duplicate("db", 128)

      {:error, changeset} =
        People.apply_account_email(account, valid_account_password(), %{email: too_long})

      assert "should be at most 160 character(s)" in errors_on(changeset).email
    end

    test "validates email uniqueness", %{account: account} do
      %{email: email} = account_fixture()
      password = valid_account_password()

      {:error, changeset} = People.apply_account_email(account, password, %{email: email})

      assert "has already been taken" in errors_on(changeset).email
    end

    test "validates current password", %{account: account} do
      {:error, changeset} =
        People.apply_account_email(account, "invalid", %{email: unique_account_email()})

      assert %{current_password: ["is not valid"]} = errors_on(changeset)
    end

    test "applies the email without persisting it", %{account: account} do
      email = unique_account_email()
      {:ok, account} = People.apply_account_email(account, valid_account_password(), %{email: email})
      assert account.email == email
      assert People.get_account!(account.id).email != email
    end
  end

  describe "change_account_password/2" do
    test "returns a account changeset" do
      assert %Ecto.Changeset{} = changeset = People.change_account_password(%Account{})
      assert changeset.required == [:password]
    end

    test "allows fields to be set" do
      changeset =
        People.change_account_password(%Account{}, %{
          "password" => "new valid password"
        })

      assert changeset.valid?
      assert get_change(changeset, :password) == "new valid password"
      assert is_nil(get_change(changeset, :hashed_password))
    end
  end

  describe "update_account_password/3" do
    setup do
      %{account: account_fixture()}
    end

    test "validates password", %{account: account} do
      {:error, changeset} =
        People.update_account_password(account, valid_account_password(), %{
          password: "not valid",
          password_confirmation: "another"
        })

      assert %{
               password: ["should be at least 12 character(s)"],
               password_confirmation: ["does not match password"]
             } = errors_on(changeset)
    end

    test "validates maximum values for password for security", %{account: account} do
      too_long = String.duplicate("db", 100)

      {:error, changeset} =
        People.update_account_password(account, valid_account_password(), %{password: too_long})

      assert "should be at most 72 character(s)" in errors_on(changeset).password
    end

    test "validates current password", %{account: account} do
      {:error, changeset} =
        People.update_account_password(account, "invalid", %{password: valid_account_password()})

      assert %{current_password: ["is not valid"]} = errors_on(changeset)
    end

    test "updates the password", %{account: account} do
      {:ok, account} =
        People.update_account_password(account, valid_account_password(), %{
          password: "new valid password"
        })

      assert is_nil(account.password)
      assert People.get_account_by_email_and_password(account.email, "new valid password")
    end

    test "deletes all tokens for the given account", %{account: account} do
      _ = People.generate_account_session_token(account)

      {:ok, _} =
        People.update_account_password(account, valid_account_password(), %{
          password: "new valid password"
        })

      refute Repo.get_by(AccountToken, account_id: account.id)
    end
  end

  describe "generate_account_session_token/1" do
    setup do
      %{account: account_fixture()}
    end

    test "generates a token", %{account: account} do
      token = People.generate_account_session_token(account)
      assert account_token = Repo.get_by(AccountToken, token: token)
      assert account_token.context == "session"

      # Creating the same token for another account should fail
      assert_raise Ecto.ConstraintError, fn ->
        Repo.insert!(%AccountToken{
          token: account_token.token,
          account_id: account_fixture().id,
          context: "session"
        })
      end
    end
  end

  describe "get_account_by_session_token/1" do
    setup do
      account = account_fixture()
      token = People.generate_account_session_token(account)
      %{account: account, token: token}
    end

    test "returns account by token", %{account: account, token: token} do
      assert session_account = People.get_account_by_session_token(token)
      assert session_account.id == account.id
    end

    test "does not return account for invalid token" do
      refute People.get_account_by_session_token("oops")
    end

    test "does not return account for expired token", %{token: token} do
      {1, nil} = Repo.update_all(AccountToken, set: [inserted_at: ~N[2020-01-01 00:00:00]])
      refute People.get_account_by_session_token(token)
    end
  end

  describe "delete_account_session_token/1" do
    test "deletes the token" do
      account = account_fixture()
      token = People.generate_account_session_token(account)
      assert People.delete_account_session_token(token) == :ok
      refute People.get_account_by_session_token(token)
    end
  end

  describe "reset_account_password/2" do
    setup do
      %{account: account_fixture()}
    end

    test "validates maximum values for password for security", %{account: account} do
      too_long = String.duplicate("db", 100)
      {:error, changeset} = People.reset_account_password(account, %{password: too_long})
      assert "should be at most 72 character(s)" in errors_on(changeset).password
    end

    test "updates the password", %{account: account} do
      {:ok, updated_account} = People.reset_account_password(account, %{password: "new valid password"})
      assert is_nil(updated_account.password)
      assert People.get_account_by_email_and_password(account.email, "new valid password")
    end

    test "deletes all tokens for the given account", %{account: account} do
      _ = People.generate_account_session_token(account)
      {:ok, _} = People.reset_account_password(account, %{password: "new valid password"})
      refute Repo.get_by(AccountToken, account_id: account.id)
    end
  end

  describe "inspect/2 for the Account module" do
    test "does not include password" do
      refute inspect(%Account{password: "123456"}) =~ "password: \"123456\""
    end
  end

  describe "manager relationship cycle prevention" do
    import Operately.PeopleFixtures
    import Operately.CompaniesFixtures

    setup do
      company = company_fixture()
      alice = person_fixture(%{full_name: "Alice", company_id: company.id})
      bob = person_fixture(%{full_name: "Bob", company_id: company.id})
      carol = person_fixture(%{full_name: "Carol", company_id: company.id})
      dave = person_fixture(%{full_name: "Dave", company_id: company.id})

      {:ok, %{company: company, alice: alice, bob: bob, carol: carol, dave: dave}}
    end

    test "can set a manager when there is no cycle", %{alice: alice, bob: bob, carol: carol} do
      # Create a valid management chain: Carol -> Bob -> Alice
      {:ok, bob_with_manager} = People.update_person(bob, %{manager_id: alice.id})
      assert bob_with_manager.manager_id == alice.id

      {:ok, carol_with_manager} = People.update_person(carol, %{manager_id: bob.id})
      assert carol_with_manager.manager_id == bob.id
    end

    test "cannot set a person as their own manager", %{alice: alice} do
      assert {:error, changeset} = People.update_person(alice, %{manager_id: alice.id})
      assert "This would create a circular reporting relationship" in errors_on(changeset).manager_id
    end

    test "cannot create a cycle in the management chain", %{alice: alice, bob: bob, carol: carol} do
      # First create a valid chain: Carol -> Bob -> Alice
      {:ok, _bob_with_manager} = People.update_person(bob, %{manager_id: alice.id})
      {:ok, _carol_with_manager} = People.update_person(carol, %{manager_id: bob.id})

      # Now try to create a cycle by setting Alice's manager to Carol
      assert {:error, changeset} = People.update_person(alice, %{manager_id: carol.id})
      assert "This would create a circular reporting relationship" in errors_on(changeset).manager_id
    end

    test "can change manager to someone else without creating a cycle", %{alice: alice, bob: bob, carol: carol, dave: dave} do
      # First create a valid chain: Carol -> Bob -> Alice
      {:ok, _bob_with_manager} = People.update_person(bob, %{manager_id: alice.id})
      {:ok, _carol_with_manager} = People.update_person(carol, %{manager_id: bob.id})

      # Now change Carol's manager to Dave (breaking the chain)
      {:ok, carol_with_new_manager} = People.update_person(carol, %{manager_id: dave.id})
      assert carol_with_new_manager.manager_id == dave.id

      # And now Alice can have Bob as manager (which was not possible before)
      {:ok, alice_with_manager} = People.update_person(alice, %{manager_id: dave.id})
      assert alice_with_manager.manager_id == dave.id
    end
  end

  defp enable_billing(company_id) do
    previous_value = Application.get_env(:operately, :billing_enabled)
    Application.put_env(:operately, :billing_enabled, true)

    on_exit(fn ->
      restore_billing_enabled(previous_value)
    end)

    company = Operately.Companies.get_company!(company_id)
  end

  defp restore_billing_enabled(nil), do: Application.delete_env(:operately, :billing_enabled)
  defp restore_billing_enabled(value), do: Application.put_env(:operately, :billing_enabled, value)

  defp fill_company_to_one_below_member_limit(company_id) do
    fill_company_to_member_count(company_id, 19)
  end

  defp fill_company_to_member_count(company_id, target_count) do
    company = Operately.Companies.get_company!(company_id)
    needed_people = max(target_count - Operately.Billing.active_member_count(company), 0)

    if needed_people > 0 do
      Enum.each(1..needed_people, fn index ->
        account = account_fixture(%{email: "people-limit-member-#{index}@example.com", full_name: "People Limit Member #{index}"})

        %Person{}
        |> Person.changeset(%{
          company_id: company.id,
          account_id: account.id,
          full_name: "People Limit Member #{index}",
          email: account.email,
          suspended: false
        })
        |> Repo.insert!()
      end)
    end
  end

  describe "mark_account_first_login/1" do
    test "reloads stale accounts, preserves the established timestamp and revokes provisioning links" do
      invites = Operately.InviteLinksFixtures.personal_invites_across_companies_fixture()
      {:ok, account} = People.mark_account_first_login(invites.account)
      assert account.first_login_at
      refute Repo.reload!(invites.invitation_a).is_active
      refute Repo.reload!(invites.invitation_b).is_active
      established = account |> Ecto.Changeset.change(first_login_at: ~U[2026-01-01 00:00:00Z]) |> Repo.update!()
      assert {:ok, reloaded} = People.mark_account_first_login(invites.account)
      assert reloaded.first_login_at == established.first_login_at
      assert reloaded.hashed_password == invites.account.hashed_password
    end
  end
end
