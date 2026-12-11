defmodule OperatelyWeb.Api.Helpers do
  defmacro __using__(_) do
    quote do
      import OperatelyWeb.Api.Helpers
      import Ecto.Query, only: [from: 2]

      alias Operately.Repo
      alias OperatelyWeb.Api.Serializer
      alias OperatelyWeb.Api.Helpers.Inputs

      alias OperatelyWeb.Api.Action
      import OperatelyWeb.Api.Action, only: [run: 3]
    end
  end

  def me(conn) do
    if conn.assigns.current_person do
      conn.assigns.current_person
    else
      raise "No person associated with the connection, maybe you forgot to load the person in a plug?"
    end
  end

  def company(conn) do
    if conn.assigns.current_company do
      conn.assigns.current_company
    else
      raise "No company associated with the connection, maybe you forgot to load the company in a plug?"
    end
  end

  def find_me(conn) do
    if conn.assigns[:current_person] do
      {:ok, conn.assigns.current_person}
    else
      {:error, :not_found}
    end
  end

  def find_account(conn) do
    if conn.assigns.current_account do
      {:ok, conn.assigns.current_account}
    else
      {:error, :not_found}
    end
  end

  def find_company(conn) do
    if conn.assigns[:current_company] do
      {:ok, conn.assigns[:current_company]}
    else
      {:error, :not_found}
    end
  end

  def validate_optional_company_member(_company_id, nil), do: {:ok, :valid}

  def validate_optional_company_member(company_id, person_id) do
    case Operately.People.validate_active_company_members(company_id, [person_id]) do
      :ok -> {:ok, :valid}
      error -> error
    end
  end

  def company_read_only(conn) do
    case conn.assigns[:current_company] do
      %{billing_read_only: value} when is_boolean(value) -> value
      _ -> false
    end
  end

  def extend_query(query, nil, _), do: query
  def extend_query(query, false, _), do: query
  def extend_query(query, _, fun), do: fun.(query)

  def extend_map_if(m1, true, fun), do: Map.merge(m1, fun.())
  def extend_map_if(m1, _, _), do: m1

  def check_draft_access(%{state: state, author_id: author_id}, %{id: person_id})
      when state in [:draft, :scheduled] and author_id != person_id,
      do: {:error, :not_found}

  def check_draft_access(_resource, _person), do: {:ok, :allowed}

  def check_published(%{state: :published}), do: {:ok, :published}
  def check_published(_resource), do: {:error, :not_found}

  def extract_include_filters(inputs) do
    Enum.reduce(inputs, [], fn {k, v}, acc ->
      if String.starts_with?(Atom.to_string(k), "include_") && v do
        [k | acc]
      else
        acc
      end
    end)
  end

  def id_without_comments(id) do
    id |> String.split("-") |> List.last()
  end

  @max_comment_length 25

  def id_with_comments(comments, id) when is_binary(comments) do
    comments =
      comments
      |> String.downcase()
      |> String.replace(~r/[^a-zA-Z0-9]/, "-")
      |> String.trim_leading("-")
      |> String.trim_trailing("-")
      |> String.replace(~r/-+/, "-")

    parts =
      comments
      |> String.split("-")
      |> Enum.reduce("", fn part, acc ->
        cond do
          acc == "" -> part
          String.length(acc) + String.length(part) + 1 > @max_comment_length -> acc
          true -> acc <> "-" <> part
        end
      end)

    parts <> "-" <> id
  end

  def decode_id(ids, nil_handling \\ :dont_allow_nil)

  def decode_id(ids, nil_handling) when is_list(ids) do
    Enum.reduce(ids, {:ok, []}, fn id, {:ok, acc} ->
      case decode_id(id, nil_handling) do
        {:ok, id} -> {:ok, [id | acc]}
        e -> e
      end
    end)
  end

  def decode_id(id, nil_handling) do
    if nil_handling == :dont_allow_nil && id == nil do
      {:error, :bad_request}
    else
      case Ecto.UUID.cast(id) do
        {:ok, id} -> {:ok, id}
        _ -> OperatelyWeb.Api.Types.Id.decode(id)
      end
    end
  end

  defdelegate decode_company_id(id), to: OperatelyWeb.Api.Types.CompanyId, as: :decode

  defmodule Inputs do
    def optional_list(inputs, body_params, key) do
      # TurboConnect decodes explicit null as [], so check the raw request to treat null as omitted.
      case Map.get(body_params, Atom.to_string(key), :omitted) do
        nil -> nil
        _ -> inputs[key]
      end
    end

    def parse_includes(inputs, includes) do
      always_include = Keyword.get_values(includes, :always_include)

      Enum.reduce(inputs, [], fn {key, value}, acc ->
        rule = Keyword.get(includes, key)

        if rule && value do
          [rule | acc]
        else
          acc
        end
      end)
      |> Enum.concat(always_include)
    end
  end
end
