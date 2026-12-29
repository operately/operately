defmodule Operately.Operations.CompanyAdminAddingTest do
  use Operately.DataCase
  use Operately.Support.Notifications

  alias Operately.Activities.Activity
  alias Operately.Operations.CompanyAdminAdding
  alias Operately.People
  alias Operately.Support.QueryCounter

  setup ctx do
    ctx =
      ctx
      |> Factory.setup()
      |> Factory.add_company_admin(:admin)
      |> Factory.add_company_member(:first_member)
      |> Factory.add_company_member(:second_member)
      |> Factory.add_company_member(:third_member)

    Map.put(ctx, :people, [ctx.first_member, ctx.second_member, ctx.third_member])
  end

  test "validates and loads people in two reads for both single and multiple promotions", ctx do
    %{single_member: single_member} = Factory.add_company_member(ctx, :single_member)
    single_id = String.upcase(single_member.id)

    refute_people_are_admins(ctx.company, [single_member | ctx.people])

    assert promote_and_count_person_reads(ctx, [single_id]) == %{"people" => 2}
    assert promote_and_count_person_reads(ctx, people_ids(ctx.people)) == %{"people" => 2}

    assert_people_are_admins(ctx.company, [single_member | ctx.people])
  end

  test "an empty batch does not load people", ctx do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {result, reads} = QueryCounter.count_selects(["people"], fn -> CompanyAdminAdding.run(ctx.admin, []) end)

      assert {:ok, _} = result
      assert reads == %{}
    end)
  end

  test "a missing person rolls back the preceding promotion", ctx do
    refute_people_are_admins(ctx.company, ctx.people)

    assert_raise Ecto.NoResultsError, fn ->
      CompanyAdminAdding.run(ctx.admin, [ctx.first_member.id, Ecto.UUID.generate()])
    end

    refute_people_are_admins(ctx.company, ctx.people)
    refute find_activity(ctx.company)
  end

  test "CompanyAdminAdding operation creates activity", ctx do
    assert {:ok, _} = CompanyAdminAdding.run(ctx.admin, people_ids(ctx.people))
    assert activity = find_activity(ctx.company)

    assert activity.author_id == ctx.admin.id
    assert activity.content["company_id"] == ctx.company.id

    expected_people = Enum.map(ctx.people, &%{"id" => &1.id, "email" => &1.email, "full_name" => &1.full_name})
    assert Enum.sort(activity.content["people"]) == Enum.sort(expected_people)
  end

  test "CompanyAdminAdding operation creates notification", ctx do
    Oban.Testing.with_testing_mode(:manual, fn ->
      assert {:ok, _} = CompanyAdminAdding.run(ctx.admin, people_ids(ctx.people))
    end)

    assert activity = find_activity(ctx.company)

    assert notifications_count() == 0

    dispatch_activity_notifications(activity.id)

    assert fetch_notifications(activity.id)
    assert notifications_count() == length(ctx.people)
  end

  #
  # Helpers
  #

  defp promote_and_count_person_reads(ctx, ids) do
    Oban.Testing.with_testing_mode(:manual, fn ->
      {result, reads} =
        QueryCounter.count_selects(["people"], fn ->
          with :ok <- People.validate_active_company_members(ctx.company.id, ids) do
            CompanyAdminAdding.run(ctx.admin, ids)
          end
        end)

      assert {:ok, _} = result
      reads
    end)
  end

  defp people_ids(people) do
    Enum.map(people, &(&1.id))
  end

  defp refute_people_are_admins(company, people) do
    admins = Operately.Companies.list_admins(company)
    admin_ids = Enum.map(admins, &(&1.id))

    refute Enum.any?(people, fn p -> p.id in admin_ids end)
  end

  defp assert_people_are_admins(company, people) do
    admins = Operately.Companies.list_admins(company)
    admin_ids = Enum.map(admins, &(&1.id))

    assert Enum.all?(people, fn p -> p.id in admin_ids end)
  end

  defp find_activity(company) do
    from(a in Activity, where: a.action == "company_admin_added" and a.content["company_id"] == ^company.id) |> Repo.one()
  end
end
