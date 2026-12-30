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
    with {:ok, invite_link} <- validate(inputs),
         {:ok, _} <- Operately.Operations.PasswordFirstTimeChanging.run(inputs, invite_link, OperatelyWeb.Analytics.context(conn)) do
      {:ok, %{result: gettext("Password successfully changed")}}
    else
      {:error, reason} when is_binary(reason) ->
        {:error, :bad_request, reason}

      {:error, :provisioning, {:rate_limited, _} = reason, _} ->
        {:error, reason}

      {:error, :provisioning, :invalid_invitation, _} ->
        {:error, :bad_request, gettext("Invalid token")}

      {:error, :member_account, changeset, _} ->
        message =
          changeset
          |> Ecto.Changeset.traverse_errors(&Operately.I18n.ValidationErrors.translate/1)
          |> Enum.flat_map(fn {_field, messages} -> messages end)
          |> Enum.at(0, gettext("The request was malformed"))

        {:error, :bad_request, message}

      {:error, _step, _reason, _} ->
        {:error, :internal_server_error}
    end
  end

  defp validate(inputs) do
    cond do
      inputs.password != inputs.password_confirmation ->
        {:error, gettext("Passwords don't match")}
      true ->
        with(
          {:ok, invite_link} <- Operately.InviteLinks.get_personal_invite_link_by_token(inputs.token, preload: [person: [:account]]),
          {:ok, _invite_link} <- Operately.InviteLinks.validate_personal_invite_link(invite_link),
          true <- not is_nil(invite_link.person)
        ) do
          {:ok, invite_link}
        else
          _ -> {:error, gettext("Invalid token")}
        end
    end
  end
end
