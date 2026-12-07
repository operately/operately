defmodule Operately.People.EmailActivationCodeTest do
  use Operately.DataCase

  import Swoosh.TestAssertions
  alias Operately.People.EmailActivationCode

  setup :set_swoosh_global

  describe "creation" do
    test "creates a six-character code with the supplied analytics context" do
      analytics_context = %{channel: "web", preference: "granted"}
      {:ok, code} = EmailActivationCode.create("hello@text.localhost", analytics_context)

      assert String.length(code.code) == 6
      assert Repo.get!(EmailActivationCode, code.id).analytics_context == %{"channel" => "web", "preference" => "granted"}
    end

    test "accepts an email at the 255-code-point storage limit" do
      email = String.duplicate("a", 243) <> "@example.com"

      assert {:ok, code} = EmailActivationCode.create(email)
      assert code.email == email
      assert Repo.get!(EmailActivationCode, code.id).email == email
      assert_email_sent(to: email)
    end

    test "rejects an email one code point beyond the storage limit" do
      email = String.duplicate("a", 244) <> "@example.com"

      assert {:error, %Ecto.Changeset{} = changeset} = EmailActivationCode.create(email)
      assert {_, options} = changeset.errors[:email]
      assert options[:validation] == :length
      assert options[:count] == 255
      assert Repo.aggregate(EmailActivationCode, :count) == 0
      assert_no_email_sent()
    end

    test "counts Unicode code points rather than graphemes" do
      email = String.duplicate("a\u0301", 122) <> "@example.com"
      assert String.length(email) < 255
      assert length(String.codepoints(email)) == 256

      assert {:error, %Ecto.Changeset{} = changeset} = EmailActivationCode.create(email)
      assert {_, options} = changeset.errors[:email]
      assert options[:validation] == :length
      assert Repo.aggregate(EmailActivationCode, :count) == 0
      assert_no_email_sent()
    end

    for {label, email} <- [{"null", nil}, {"blank", "   "}, {"malformed", "invalid"}] do
      test "returns an invalid changeset for #{label} email" do
        assert {:error, %Ecto.Changeset{valid?: false} = changeset} = EmailActivationCode.create(unquote(email))
        assert changeset.errors[:email]
        assert Repo.aggregate(EmailActivationCode, :count) == 0
        assert_no_email_sent()
      end
    end

    test "it returns an error when email delivery is not configured" do
      original_env = Application.get_env(:operately, :app_env)
      original_sendgrid = System.get_env("SENDGRID_API_KEY")
      original_smtp_server = System.get_env("SMTP_SERVER")

      on_exit(fn ->
        Application.put_env(:operately, :app_env, original_env)
        restore_env("SENDGRID_API_KEY", original_sendgrid)
        restore_env("SMTP_SERVER", original_smtp_server)
      end)

      Application.put_env(:operately, :app_env, :prod)
      System.delete_env("SENDGRID_API_KEY")
      System.delete_env("SMTP_SERVER")

      assert {:error, :email_delivery_not_configured} =
               Operately.People.EmailActivationCode.create("hello@text.localhost")
      assert Repo.aggregate(EmailActivationCode, :count) == 0
      assert_no_email_sent()
    end
  end
  defp restore_env(key, nil), do: System.delete_env(key)
  defp restore_env(key, value), do: System.put_env(key, value)

  test "signup delivery stores the normalized address" do
    assert {:ok, activation} = Operately.People.EmailActivationCode.create_for_signup("  Signup@Example.com  ", %{})
    assert activation.email == "signup@example.com"
    assert {:error, :rate_limited} = Operately.People.EmailActivationCode.create_for_signup("SIGNUP@EXAMPLE.COM", %{})
  end

  test "create and signup delivery share one normalized recipient cooldown" do
    email = "shared-#{Ecto.UUID.generate()}@example.com"

    assert {:ok, first} = EmailActivationCode.create(" \t#{String.upcase(email)}\n")
    assert first.email == email
    assert_email_sent(to: email)

    assert {:error, :rate_limited} = EmailActivationCode.create_for_signup("\n#{email}\t", %{})
    assert {:error, :rate_limited} = EmailActivationCode.create(String.upcase(email))
    assert Repo.aggregate(EmailActivationCode, :count) == 1
    assert_no_email_sent()

    first
    |> Ecto.Changeset.change(inserted_at: NaiveDateTime.utc_now() |> NaiveDateTime.add(-61, :second) |> NaiveDateTime.truncate(:second))
    |> Repo.update!()

    assert {:ok, second} = EmailActivationCode.create_for_signup(email, %{})
    assert second.id != first.id
    assert_email_sent(to: email)
    assert {:error, :rate_limited} = EmailActivationCode.create(email)
    assert Repo.aggregate(EmailActivationCode, :count) == 2
    assert_no_email_sent()

    other_email = "other-#{Ecto.UUID.generate()}@example.com"
    assert {:ok, _} = EmailActivationCode.create(other_email)
    assert_email_sent(to: other_email)
  end

  test "competing creation paths issue one email for a fresh mailbox" do
    alias Ecto.Adapters.SQL.Sandbox

    email = "concurrent-#{Ecto.UUID.generate()}@example.com"
    parent = self()

    Sandbox.unboxed_run(Repo, fn ->
      try do
        first =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              Repo.transaction(fn ->
                result = EmailActivationCode.create(" \t#{String.upcase(email)}\n")
                send(parent, {:issued, self(), result})

                receive do
                  :commit -> :ok
                after
                  5_000 -> raise "issuer was not released"
                end
              end)
            end)
          end)

        assert_receive {:issued, issuer, {:ok, activation}}, 5_000
        assert activation.email == email

        second =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              send(parent, :signup_attempting)
              EmailActivationCode.create_for_signup("\n#{email}\t", %{})
            end)
          end)

        third =
          Task.async(fn ->
            Sandbox.unboxed_run(Repo, fn ->
              send(parent, :cli_attempting)
              EmailActivationCode.create(String.upcase(email))
            end)
          end)

        assert_receive :signup_attempting, 5_000
        assert_receive :cli_attempting, 5_000
        assert Task.yield(second, 50) == nil
        assert Task.yield(third, 50) == nil
        send(issuer, :commit)
        assert {:ok, :ok} = Task.await(first)
        assert {:error, :rate_limited} = Task.await(second)
        assert {:error, :rate_limited} = Task.await(third)
        assert Repo.aggregate(from(c in EmailActivationCode, where: c.email == ^email), :count) == 1
        assert_email_sent(to: email)
        assert_no_email_sent()
      after
        Repo.delete_all(from c in EmailActivationCode, where: c.email == ^email)
      end
    end)
  end
end
