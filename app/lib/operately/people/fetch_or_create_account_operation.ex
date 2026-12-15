defmodule Operately.People.FetchOrCreateAccountOperation do
  alias Operately.People.Account

  def call(attrs), do: call(attrs, Operately.People.get_account_by_email(attrs.email))

  def call(attrs, %Account{} = account) do
    with {:ok, account} <- update_avatar(account, attrs.image) do
      {:ok, account, :existing}
    end
  end

  def call(attrs, nil) do
    with {:ok, account} <- Account.create(attrs.name, attrs.email, random_password(), attrs[:analytics_context] || %{}) do
      {:ok, account, :created}
    end
  end

  @rand_pass_length 32

  defp random_password do
    :crypto.strong_rand_bytes(@rand_pass_length) |> Base.encode64()
  end

  defp update_avatar(account, image) do
    people = Operately.Repo.preload(account, :people).people

    Enum.reduce_while(people, {:ok, account}, fn person, {:ok, account} ->
      cond do
        person.avatar_blob_id -> {:cont, {:ok, account}}
        person.avatar_url == image -> {:cont, {:ok, account}}
        true ->
          case Operately.People.update_person(person, %{avatar_url: image}) do
            {:ok, _person} -> {:cont, {:ok, account}}
            {:error, reason} -> {:halt, {:error, reason}}
          end
      end
    end)
  end

end
