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
    reference = "@{#{id}}"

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
    markdown = "Ask @{#{Paths.person_id(ctx.suspended)}} or @{bad!id}."

    assert {:ok, document} = FromMarkdown.to_rich_text(markdown)
    assert InlineMentions.resolve(document, ctx.creator) == document
  end

  defp mention_nodes(%{"type" => "mention"} = node), do: [node]
  defp mention_nodes(%{"content" => children}), do: Enum.flat_map(children, &mention_nodes/1)
  defp mention_nodes(_node), do: []
end
