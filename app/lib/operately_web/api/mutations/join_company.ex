defmodule OperatelyWeb.Api.Mutations.JoinCompany do
  use Gettext, backend: OperatelyWeb.Gettext
  use TurboConnect.Mutation
  use OperatelyWeb.Api.EndpointHelpers

  inputs do
    field :token, :string, null: false
    field :password, :string, null: false
    field :password_confirmation, :string, null: false
  end

  outputs do
    field :result, :string, null: false
  end

  def call(conn, inputs) do
    with {:ok, _account} <- join_with_password(inputs, OperatelyWeb.Analytics.context(conn)) do
      {:ok, %{result: gettext("Password successfully changed")}}
    end
  end

  # The CLI issues a bootstrap session after this operation succeeds.
  def join_with_password(inputs, context) do
    with true <- inputs.password == inputs.password_confirmation,
         {:ok, link} <- Operately.InviteLinks.get_personal_invite_link_by_token(inputs.token),
         {:ok, link} <- Operately.InviteLinks.validate_personal_invite_link(link),
         {:ok, account} <- accept(link, inputs, context) do
      {:ok, account}
    else
      false ->
        {:error, :bad_request, gettext("Passwords don't match")}

      {:error, {:rate_limited, _} = reason} ->
        {:error, reason}

      {:error, :forbidden} ->
        {:error, :forbidden}

      {:error, %Ecto.Changeset{} = changeset} ->
        message =
          changeset
          |> Ecto.Changeset.traverse_errors(&Operately.I18n.ValidationErrors.translate/1)
          |> Enum.flat_map(fn {_field, messages} -> messages end)
          |> Enum.at(0, gettext("The request was malformed"))

        {:error, :bad_request, message}

      _ ->
        {:error, :bad_request, gettext("Invalid token")}
    end
  end

  defp accept(%{invited_email: nil} = link, inputs, context) do
    case Operately.Operations.PasswordFirstTimeChanging.run(inputs, link, context) do
      {:ok, %{member_account: account}} -> {:ok, account}
      {:error, _, reason, _} -> {:error, reason}
    end
  end

  defp accept(link, inputs, context) do
    with {:ok, %{account: account}} <- Operately.Operations.AcceptPersonalInvitation.run(link, {:password, inputs.password}, context) do
      {:ok, account}
    end
  end
end
