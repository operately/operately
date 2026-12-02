defmodule OperatelyWeb.Api.Mutations.ChangePassword do
  use TurboConnect.Mutation
  use OperatelyWeb.Api.Helpers

  inputs do
    field? :current_password, :string, null: true
    field? :new_password, :string, null: true
    field? :new_password_confirmation, :string, null: true
  end

  def call(conn, inputs) do
    with(
      account <- conn.assigns[:current_account],
      :ok <- verify_presence_of_fields(inputs),
      :ok <- verify_password_confirmation(inputs),
      {:ok, _result} <- update_password_and_session(account, inputs, conn.assigns.password_change_session_token)
    ) do
      {:ok, %{}}
    else
      _ -> {:error, :forbidden}
    end
  end

  defp update_password_and_session(account, inputs, session_token) do
    Ecto.Multi.new()
    |> Ecto.Multi.run(:account, fn _repo, _changes ->
      Operately.People.update_account_password(account, inputs.current_password, %{password: inputs.new_password})
    end)
    |> Ecto.Multi.insert(:session_token, session_token)
    |> Operately.Repo.transaction()
  end

  defp verify_password_confirmation(inputs) do
    case inputs.new_password == inputs.new_password_confirmation do
      true -> :ok
      false -> {:error, :forbidden}
    end
  end

  defp verify_presence_of_fields(inputs) do
    with(
      true <- verify_non_empty_string?(inputs[:current_password]),
      true <- verify_non_empty_string?(inputs[:new_password]),
      true <- verify_non_empty_string?(inputs[:new_password_confirmation])
    ) do
      :ok
    else
      _ -> {:error, :forbidden}
    end
  end

  defp verify_non_empty_string?(value) when is_binary(value) and value != "", do: true
  defp verify_non_empty_string?(_), do: false
end
