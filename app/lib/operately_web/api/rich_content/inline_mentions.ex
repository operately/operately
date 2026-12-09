defmodule OperatelyWeb.Api.RichContent.InlineMentions do
  @moduledoc "Resolves explicit inline person references using the viewer's company directory access."

  import Ecto.Query, only: [from: 2]

  alias Operately.Access.Filters
  alias Operately.People.Person
  alias Operately.Repo
  alias Operately.RichContent.MarkdownInlineSyntax
  alias OperatelyWeb.Api.Helpers
  alias OperatelyWeb.Paths

  @reference_pattern ~S/<@([A-Za-z0-9-]+)>/
  @reference ~r/^#{@reference_pattern}$/
  # The Markdown parser can retain literal links or backticks in unmarked text.
  @inline_tokens ~r/#{MarkdownInlineSyntax.code_pattern()}|#{MarkdownInlineSyntax.link_pattern()}|#{@reference_pattern}/su

  def resolve(document, %Person{} = viewer) do
    references = Map.new(collect_references(document))
    ids = references |> Map.values() |> Enum.uniq()
    people = load_visible_people(viewer, ids)

    if map_size(people) == 0 do
      document
    else
      [document] = replace_references(document, references, people)
      document
    end
  end

  def resolve(document, _viewer), do: document

  defp collect_references(%{"type" => "codeBlock"}), do: []

  defp collect_references(%{"type" => "text", "text" => text} = node) do
    if not String.contains?(text, "<@") or literal?(node) do
      []
    else
      text
      |> split_inline()
      |> Enum.flat_map(fn token ->
        with [_, id] <- Regex.run(@reference, token), {:ok, id} <- Helpers.decode_id(id) do
          [{token, id}]
        else
          _ -> []
        end
      end)
    end
  end

  defp collect_references(%{"content" => children}), do: Enum.flat_map(children, &collect_references/1)
  defp collect_references(_node), do: []

  defp load_visible_people(_viewer, []), do: %{}

  defp load_visible_people(viewer, ids) do
    from(p in Person, where: p.id in ^ids)
    |> Person.scope_company(viewer.company_id)
    |> Person.scope_active()
    |> Filters.filter_by_view_access(viewer.id)
    |> Repo.all()
    |> Map.new(&{&1.id, &1})
  end

  defp replace_references(%{"type" => "codeBlock"} = node, _references, _people), do: [node]

  defp replace_references(%{"type" => "text", "text" => text} = node, references, people) do
    if not String.contains?(text, "<@") or literal?(node) do
      [node]
    else
      text
      |> split_inline()
      |> Enum.map(fn token ->
        case Map.get(people, references[token]) do
          %Person{} = person ->
            node
            |> Map.take(["marks"])
            |> Map.merge(%{"type" => "mention", "attrs" => %{"id" => Paths.person_id(person), "label" => person.full_name}})

          nil ->
            %{node | "text" => token}
        end
      end)
    end
  end

  defp replace_references(%{"content" => children} = node, references, people) do
    [%{node | "content" => Enum.flat_map(children, &replace_references(&1, references, people))}]
  end

  defp replace_references(node, _references, _people), do: [node]

  defp literal?(node), do: Enum.any?(Map.get(node, "marks", []), &(&1["type"] in ["code", "link"]))

  defp split_inline(text), do: Regex.split(@inline_tokens, text, on: :first, include_captures: true, trim: true)
end
