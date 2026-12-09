defmodule Operately.RichContent.FromMarkdown do
  @moduledoc """
  Converts plain text or simple markdown into Operately rich content (ProseMirror JSON).

  Supports headings, paragraphs, bullet, numbered and task lists, tables, bold text, links, and optional
  `@mentions` when a `:mention_resolver` option is provided.

  ## Options

    * `:mention_resolver` - `(String.t() -> map() | nil)`. Called with the mention
      label without the leading `@`. When it returns `%{id: id, label: label}`, a
      mention node is emitted; otherwise the `@label` text is kept as plain text.
  """

  @type mention_resolver :: (String.t() -> map() | nil)

  alias Operately.RichContent.MarkdownInlineSyntax

  @code_spans ~r/#{MarkdownInlineSyntax.code_pattern()}/s
  @inline_tokens ~r/\*\*.*?\*\*|#{MarkdownInlineSyntax.link_pattern()}|(?<!<)@\w+/
  @link ~r/^#{MarkdownInlineSyntax.link_pattern()}$/

  def to_rich_text(content, opts \\ [])

  def to_rich_text(content, opts) when is_binary(content) do
    if String.trim(content) == "" do
      {:error, :invalid_arguments}
    else
      with {:ok, nodes} <- Operately.RichContent.MarkdownTables.parse(content, &parse(&1, opts), opts) do
        {:ok, build_document(nodes)}
      end
    end
  end

  def to_rich_text(_content, _opts), do: {:error, :invalid_arguments}

  defp parse(content, opts) do
    content
    |> String.split("\n\n", trim: true)
    |> Enum.reduce([], &parse_block(&1, &2, opts))
  end

  defp build_document(content) do
    %{
      "type" => "doc",
      "content" => content
    }
  end

  defp parse_block(block, acc, opts) do
    cond do
      String.match?(block, ~r/^#+\s/) ->
        if String.contains?(block, "\n") do
          [heading, rest] = String.split(block, "\n", parts: 2)
          acc ++ parse_heading(heading) ++ parse_block(rest, [], opts)
        else
          acc ++ parse_heading(block)
        end

      Operately.RichContent.MarkdownTaskLists.contains_tasks?(block) ->
        acc ++ Operately.RichContent.MarkdownTaskLists.parse(block, &parse_inline(&1, opts))

      String.starts_with?(block, "- ") ->
        acc ++ parse_bullet_list(block, opts)

      String.starts_with?(block, "1. ") ->
        acc ++ parse_numbered_list(block, opts)

      true ->
        acc ++ parse_paragraph(block, opts)
    end
  end

  defp parse_heading(heading) do
    [_full, hashes, text] = Regex.run(~r/^(#+)\s(.+)/, heading)

    [
      %{
        "type" => "heading",
        "content" => [%{"type" => "text", "text" => text}],
        "attrs" => %{"level" => String.length(hashes)}
      }
    ]
  end

  defp parse_paragraph(block, opts) do
    [
      %{
        "type" => "paragraph",
        "content" => parse_inline(block, opts)
      },
      %{"type" => "paragraph"}
    ]
  end

  defp parse_bullet_list(block, opts) do
    items =
      block
      |> String.split("\n", trim: true)
      |> Enum.map(fn item ->
        %{
          "type" => "listItem",
          "content" => [
            %{
              "type" => "paragraph",
              "content" => parse_inline(String.trim_leading(item, "- "), opts)
            }
          ]
        }
      end)

    [
      %{"type" => "bulletList", "content" => items},
      %{"type" => "paragraph"}
    ]
  end

  defp parse_numbered_list(block, opts) do
    items =
      block
      |> String.split("\n", trim: true)
      |> Enum.map(fn item ->
        cleaned = String.replace(item, ~r/^\d+\./, "") |> String.trim()

        %{
          "type" => "listItem",
          "content" => [
            %{
              "type" => "paragraph",
              "content" => parse_inline(cleaned, opts)
            }
          ]
        }
      end)

    [
      %{
        "type" => "orderedList",
        "content" => items,
        "attrs" => %{"start" => 1}
      },
      %{"type" => "paragraph"}
    ]
  end

  defp parse_inline(text, opts) do
    {text, code_spans} = protect_code_spans(text)

    @inline_tokens
    |> Regex.split(text, on: :first, include_captures: true, trim: true)
    |> Enum.map(&build_inline_node(&1, opts, code_spans))
  end

  defp build_inline_node(text, opts, code_spans) do
    cond do
      String.starts_with?(text, "**") and String.ends_with?(text, "**") ->
        %{
          "type" => "text",
          "text" => text |> String.trim("**") |> restore_code_spans(code_spans),
          "marks" => [%{"type" => "bold"}]
        }

      link = Regex.named_captures(@link, text) ->
        %{
          "type" => "text",
          "text" => restore_code_spans(link["label"], code_spans),
          "marks" => [%{"type" => "link", "attrs" => %{"href" => restore_code_spans(link["href"], code_spans)}}]
        }

      String.starts_with?(text, "@") ->
        text |> restore_code_spans(code_spans) |> build_mention_node(opts)

      true ->
        %{"type" => "text", "text" => restore_code_spans(text, code_spans)}
    end
  end

  defp protect_code_spans(text) do
    spans =
      @code_spans
      |> Regex.scan(text)
      |> Enum.flat_map(fn
        [source, _fence, _code] -> [source]
        _ -> []
      end)
      |> Enum.uniq()

    mask_code_spans(text, spans)
  end

  defp mask_code_spans(text, []), do: {text, %{}}

  defp mask_code_spans(text, spans) do
    # A non-word marker stays intact next to @ and inside Markdown marks.
    prefix = available_code_prefix(text, "\uE000")
    placeholders = Map.new(Enum.with_index(spans), fn {source, index} -> {source, "#{prefix}#{index}\uE001"} end)

    protected =
      Regex.replace(@code_spans, text, fn source, _fence, _code -> Map.get(placeholders, source, source) end)

    {protected, placeholders}
  end

  defp available_code_prefix(text, prefix) do
    if String.contains?(text, prefix), do: available_code_prefix(text, "\uE000" <> prefix), else: prefix
  end

  defp restore_code_spans(text, code_spans) do
    Enum.reduce(code_spans, text, fn {source, marker}, text -> String.replace(text, marker, source) end)
  end

  defp build_mention_node(text, opts) do
    label = String.trim_leading(text, "@")

    case Keyword.get(opts, :mention_resolver) do
      resolver when is_function(resolver, 1) ->
        case resolver.(label) do
          %{id: id, label: mention_label} ->
            %{
              "type" => "mention",
              "attrs" => %{
                "id" => id,
                "label" => mention_label
              }
            }

          _ ->
            %{"type" => "text", "text" => text}
        end

      _ ->
        %{"type" => "text", "text" => text}
    end
  end
end
