defmodule Operately.InviteLinks.InvitationCode do
  @moduledoc """
  Mailbox challenges for personal invitations. The caller holds the invitation lock.
  Only digests are stored. Rotating the invitation token makes prior codes unusable.
  """
  use Operately.Schema
  import Ecto.Query

  alias Operately.People.VerificationCode
  alias OperatelyEmail.Emails.EmailActivationCodeEmail

  schema "invitation_codes" do
    belongs_to :invite_link, Operately.InviteLinks.InviteLink
    field :recipient_hash, :binary
    field :token_hash, :binary, redact: true
    field :code_hash, :binary, redact: true
    field :sent_at, :utc_datetime
    field :expires_at, :utc_datetime
    field :attempts, :integer, default: 0
  end

  def deliver(link) do
    # Separate companies can issue invitations to the same inbox concurrently.
    Repo.query!("SELECT pg_advisory_xact_lock(hashtextextended($1, 0))", ["invitation-code:" <> link.invited_email])
    recipient = digest(link.invited_email)
    now = DateTime.utc_now(:second)

    sends =
      from(c in __MODULE__,
        where: c.recipient_hash == ^recipient and c.sent_at > ^DateTime.add(now, -3600),
        order_by: [desc: c.sent_at],
        select: c.sent_at
      )
      |> Repo.all()

    if VerificationCode.retry_after(sends, now, []) > 0 do
      {:error, :rate_limited}
    else
      replace_and_send(link, recipient, now)
    end
  end

  defp replace_and_send(link, recipient, now) do
    code = VerificationCode.generate()
    invalidate(link)

    Repo.insert!(%__MODULE__{
      invite_link_id: link.id,
      recipient_hash: recipient,
      token_hash: digest(link.token),
      code_hash: digest(code),
      sent_at: now,
      expires_at: DateTime.add(now, 300)
    })

    case EmailActivationCodeEmail.send(%{email: link.invited_email, code: code}) do
      {:ok, _} -> :ok
      {:error, _} -> Repo.rollback(:delivery_failed)
    end
  end

  def verify(_link, code) when code in [nil, ""], do: {:error, :code_required}

  def verify(link, code) do
    query = from c in current(link), where: c.token_hash == ^digest(link.token) and c.recipient_hash == ^digest(link.invited_email)

    with %__MODULE__{} = request <- Repo.one(query),
         :ok <- VerificationCode.check_validity(request) do
      VerificationCode.verify_code(request, code)
    else
      nil -> {:error, :invalid_code}
      error -> error
    end
  end

  def invalidate(link) do
    Repo.update_all(current(link), set: [code_hash: nil])
  end

  defp current(link) do
    from c in __MODULE__, where: c.invite_link_id == ^link.id and not is_nil(c.code_hash)
  end

  defp digest(value), do: :crypto.hash(:sha256, value)
end
