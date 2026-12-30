defmodule Operately.InviteLinks.InvitationDelivery do
  @moduledoc """
  Records how each token was issued. Email jobs commit with the invitation and
  carry only a fingerprint so a stale job cannot send a replacement token.
  """
  use Oban.Worker, queue: :mailer

  alias Operately.{InviteLinks, RateLimit, Repo}
  alias Operately.InviteLinks.{InviteLink, PersonalInvitation}
  alias Operately.People.{Account, Person}
  alias Operately.SystemSettings.Cache
  alias OperatelyEmail.Emails.{CompanyMemberAddedEmail, GuestInvitedEmail}

  def mode, do: mode(&Cache.refresh/0)

  def cached_mode do
    case mode(&Cache.get/0) do
      {:ok, mode} -> mode
      {:error, :delivery_unavailable} -> nil
    end
  end

  defp mode(load_settings) do
    settings = load_settings.()

    cond do
      OperatelyEmail.Mailers.BaseMailer.email_delivery_configured?() -> {:ok, :email}
      match?(%{email_config: %{provider: provider}} when not is_nil(provider), settings) -> {:error, :delivery_unavailable}
      true -> {:ok, :manual}
    end
  rescue
    _ -> {:error, :delivery_unavailable}
  end

  # The caller creates the person in this same transaction.
  def create(author, person, delivery, opts \\ []) do
    with {:ok, link} <- PersonalInvitation.create(author, person, delivery, opts), do: enqueue(link)
  end

  def resend(link) do
    with {:ok, delivery} <- mode(),
         :ok <- check_rate(link) do
      Repo.transact(fn ->
        with {:ok, current} <- PersonalInvitation.resend(link, delivery), do: enqueue(current)
      end)
    end
  end

  defp check_rate(link) do
    case RateLimit.check(:personal_invitation_resend, %{keys: [:link], limit: 1, period_seconds: 60}, link: link.id) do
      :ok -> :ok
      {:error, seconds} -> {:error, {:rate_limited, seconds}}
    end
  end

  defp enqueue(%InviteLink{delivery: :manual} = link), do: {:ok, link}

  defp enqueue(%InviteLink{delivery: :email} = link) do
    job = new(%{link_id: link.id, fingerprint: fingerprint(link)})
    with {:ok, _} <- Oban.insert(job), do: {:ok, link}
  end

  @impl Oban.Worker
  def perform(%{args: %{"link_id" => id, "fingerprint" => expected}}) do
    with %InviteLink{delivery: :email, type: :personal} = link <- Repo.get(InviteLink, id),
         true <- fingerprint(link) == expected,
         {:ok, _} <- InviteLinks.validate_personal_invite_link(link),
         %{person: %Person{account_id: nil} = person, author: %Person{} = author} <- Repo.preload(link, [:person, author: :company]),
         true <- person.company_id == link.company_id and author.company_id == link.company_id,
         true <- Person.active?(person) and Account.normalize_email(person.email) == link.invited_email do
      send_invitation(%{person | email: link.invited_email}, author, link)
    else
      _ -> :ok
    end
  end

  defp fingerprint(link), do: :crypto.hash(:sha256, link.token) |> Base.encode64()

  defp send_invitation(person, author, link) do
    mailer = if person.type == :guest, do: GuestInvitedEmail, else: CompanyMemberAddedEmail

    Operately.I18n.EffectiveLanguage.with_locale(person, fn ->
      case mailer.send_invitation(person, author, link) do
        {:ok, _} -> :ok
        {:error, _} -> {:error, :delivery_failed}
      end
    end)
  rescue
    _ -> {:error, :delivery_failed}
  end
end
