defmodule OperatelyWeb.Api.RichContent.InlineMentionsTest do
  use Operately.DataCase, async: true

  alias Operately.RichContent
  alias Operately.RichContent.FromMarkdown
  alias Operately.Support.Factory
  alias OperatelyWeb.Api.RichContent.InlineMentions
  alias OperatelyWeb.Paths

  test "resolves IDs in headings and tables and leaves quoted references alone" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    id = Paths.person_id(ctx.person)
    reference = "<@#{id}>"

    assert {:ok, parsed} =
             FromMarkdown.to_rich_text("""
             # Owner #{reference}

             `#{reference}` and [#{reference}](https://example.com).

             | Owner | Sample |
             | --- | --- |
             | **#{reference}** | `#{reference}` |
             """)

    resolved = InlineMentions.resolve(parsed, ctx.creator)
    assert Enum.count(mention_nodes(resolved)) == 2
    assert RichContent.find_mentioned_ids(resolved) == [id]
    assert Enum.all?(mention_nodes(resolved), &(&1["attrs"]["label"] == ctx.person.full_name))
  end

  test "leaves references to suspended people and malformed IDs unchanged" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:suspended, suspended: true)
    markdown = "Ask <@#{Paths.person_id(ctx.suspended)}> or <@bad!id>."

    assert {:ok, document} = FromMarkdown.to_rich_text(markdown)
    assert InlineMentions.resolve(document, ctx.creator) == document
  end

  test "leaves escaped and entity-encoded references literal in tables" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    id = Paths.person_id(ctx.person)

    assert {:ok, document} =
             FromMarkdown.to_rich_text("""
             | Plain | Escaped | Entity-encoded |
             | --- | --- | --- |
             | <@#{id}> | \\<@#{id}> | &lt;@#{id}&gt; |
             """)

    resolved = InlineMentions.resolve(document, ctx.creator)
    assert length(mention_nodes(resolved)) == 1
    assert [%{"content" => [_header, %{"content" => [_plain, escaped, encoded]}]}] = resolved["content"]
    assert table_cell_text(escaped) == "<@#{id}>"
    assert table_cell_text(encoded) == "<@#{id}>"
  end

  test "keeps Markdown inside inline code literal while resolving a mention outside it" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    id = Paths.person_id(ctx.person)
    example = "`**<@#{id}>**`"

    assert {:ok, parsed} = FromMarkdown.to_rich_text("Example: #{example}. Ask <@#{id}>.")
    resolved = InlineMentions.resolve(parsed, ctx.creator)

    assert length(mention_nodes(resolved)) == 1
    assert [%{"content" => nodes} | _] = resolved["content"]
    assert Enum.map_join(nodes, &Map.get(&1, "text", "")) == "Example: #{example}. Ask ."
  end

  test "preserves inline code after a mention at the start of the field" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    id = Paths.person_id(ctx.person)

    assert {:ok, parsed} = FromMarkdown.to_rich_text("<@#{id}> please run `mix test`.")
    resolved = InlineMentions.resolve(parsed, ctx.creator)

    assert RichContent.find_mentioned_ids(resolved) == [id]
    assert [%{"content" => [mention | text_nodes]} | _] = resolved["content"]
    assert mention["type"] == "mention"
    assert Enum.map_join(text_nodes, &Map.fetch!(&1, "text")) == " please run `mix test`."
  end

  test "does not treat an escaped backtick as the opening of a code span" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    reference = "<@#{Paths.person_id(ctx.person)}>"

    assert {:ok, document} = FromMarkdown.to_rich_text("Syntax: \\` followed by `#{reference}`.")
    assert InlineMentions.resolve(document, ctx.creator) == document
  end

  test "leaves link references literal inside headings and bold text" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    link = "[Profile](https://example.com/<@#{Paths.person_id(ctx.person)}>)"

    assert {:ok, document} = FromMarkdown.to_rich_text("# #{link}\n\n**#{link}**")
    assert InlineMentions.resolve(document, ctx.creator) == document
  end

  test "leaves code after an unmatched backtick run literal" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    reference = "<@#{Paths.person_id(ctx.person)}>"

    assert {:ok, document} = FromMarkdown.to_rich_text("Two backticks (``), then `**#{reference}**`.")
    assert InlineMentions.resolve(document, ctx.creator) == document
  end

  test "leaves references in nested link labels and parenthesized URL paths literal" do
    ctx = %{} |> Factory.setup() |> Factory.add_company_member(:person)
    reference = "<@#{Paths.person_id(ctx.person)}>"

    assert {:ok, document} =
             FromMarkdown.to_rich_text("# [See [#{reference}]](https://example.com)\n\n[Profile](https://example.com/(section)/#{reference})")

    assert InlineMentions.resolve(document, ctx.creator) == document
  end

  defp table_cell_text(%{"content" => [%{"content" => nodes}]}), do: Enum.map_join(nodes, &Map.fetch!(&1, "text"))

  defp mention_nodes(%{"type" => "mention"} = node), do: [node]
  defp mention_nodes(%{"content" => children}), do: Enum.flat_map(children, &mention_nodes/1)
  defp mention_nodes(_node), do: []
end
