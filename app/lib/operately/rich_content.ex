defmodule Operately.RichContent do
  @moduledoc """
  RichContent are the content of a messages, comments, etc, where the
  text is formatted as a ProseMirror JSON document.
  """

  def parse(document) do
    case Jason.decode(document) do
      {:ok, decoded} -> {:ok, decoded}
      {:error, _} -> {:error, "Invalid JSON"}
    end
  end

  def lookup_mentioned_people(document) do
    document
    |> find_mentioned_ids()
    |> Enum.map(fn id -> find_persons_by_id(id) end)
    |> Enum.filter(fn person -> person != nil end)
  end

  def tiptap_document?(%{"type" => "doc", "content" => content}) when is_list(content), do: true
  def tiptap_document?(_), do: false

  def find_persons_by_id(id) do
    with {:ok, id} <- OperatelyWeb.Api.Helpers.decode_id(id) do
      Operately.People.get_person(id)
    else
      _ -> nil
    end
  end

  def find_mentioned_ids(nil), do: []

  def find_mentioned_ids(document) do
    extract_mentions_from_node(document) |> Enum.uniq()
  end

  def find_mentioned_ids(document, :decode_ids) do
    {:ok, ids} =
      document
      |> find_mentioned_ids()
      |> Enum.uniq()
      |> OperatelyWeb.Api.Helpers.decode_id()

    ids
  end

  def find_blob_ids(nil), do: []

  def find_blob_ids(document) do
    Operately.RichContent.Blob.find_ids(document)
  end

  def extract_mentions_from_node(%{"type" => "mention", "attrs" => %{"id" => id}}) do
    [id]
  end

  def extract_mentions_from_node(%{"content" => content}) do
    content |> Enum.flat_map(fn node -> extract_mentions_from_node(node) end)
  end

  def extract_mentions_from_node(_), do: []

  def empty?(rich_content) do
    case rich_content do
      nil ->
        false

      rich_content when rich_content == %{} ->
        false

      %{"type" => "doc", "content" => content} when is_list(content) ->
        # Inspect source leaves so generated table separators do not count as content.
        Enum.any?(content, &meaningful_content?/1)

      _ ->
        false
    end
  end

  defp meaningful_content?(%{"type" => "blob"}), do: true
  defp meaningful_content?(%{"content" => content}) when is_list(content), do: Enum.any?(content, &meaningful_content?/1)
  defp meaningful_content?(node), do: node |> rich_content_to_string() |> String.trim() != ""

  @doc """
  Converts TipTap rich content to a plain string, similar to the JavaScript richContentToString function.
  """
  def rich_content_to_string(content) when is_list(content) do
    content
    |> Enum.map(&rich_content_to_string/1)
    |> Enum.join(" ")
  end

  def rich_content_to_string(%{"type" => "text", "text" => text}) when is_binary(text) do
    text
  end

  def rich_content_to_string(%{"type" => "mention", "attrs" => %{"label" => label}}) when is_binary(label) do
    first_name(label)
  end

  def rich_content_to_string(%{"type" => "table"} = table), do: Operately.RichContent.Table.to_plain_text(table)

  def rich_content_to_string(%{"content" => content}) when is_list(content) do
    rich_content_to_string(content)
  end

  def rich_content_to_string(_), do: ""

  @doc """
  Extracts user-visible text from TipTap content for search indexing.

  Unlike `rich_content_to_string/1`, this function keeps complete mention labels
  and accepts encoded JSON documents. Table attachment filenames are retained;
  other editor metadata and attachment attributes are excluded.
  """
  def to_plain_text(content) when is_binary(content) do
    case Jason.decode(content) do
      {:ok, decoded} -> to_plain_text(decoded)
      {:error, _} -> ""
    end
  end

  def to_plain_text(content) do
    content
    |> extract_visible_text()
    |> Enum.join(" ")
    |> normalize_whitespace()
  end

  defp extract_visible_text(content) when is_list(content) do
    Enum.flat_map(content, &extract_visible_text/1)
  end

  defp extract_visible_text(%{"type" => "text", "text" => text}) when is_binary(text), do: [text]

  defp extract_visible_text(%{"type" => "mention", "attrs" => %{"label" => label}}) when is_binary(label), do: [label]

  defp extract_visible_text(%{"type" => "table"} = table), do: [Operately.RichContent.Table.to_plain_text(table)]

  defp extract_visible_text(%{"content" => content}) when is_list(content), do: extract_visible_text(content)

  defp extract_visible_text(_), do: []

  defp normalize_whitespace(text) do
    text
    |> String.replace(~r/\s+/u, " ")
    |> String.trim()
  end

  defp first_name(full_name) when is_binary(full_name) do
    full_name
    |> String.split()
    |> List.first()
    |> Kernel.||("")
  end

  defmodule Blob do
    def find_ids(nil), do: []

    def find_ids(document) do
      extract_ids_from_node(document) |> Enum.uniq()
    end

    defp extract_ids_from_node(%{"type" => "blob", "attrs" => attrs}) when is_map(attrs) do
      attrs
      |> extract_id_from_attrs()
      |> case do
        nil -> []
        blob_id -> [blob_id]
      end
    end

    defp extract_ids_from_node(%{"content" => content}) when is_list(content) do
      content |> Enum.flat_map(fn node -> extract_ids_from_node(node) end)
    end

    defp extract_ids_from_node(_), do: []

    # The web editor displays src, while references are usually indexed by id.
    # Both must identify the same upload, including for legacy src maps.
    def valid_references?(%{"type" => "blob", "attrs" => attrs}) when is_map(attrs) do
      id = extract_id_from_attrs(attrs)
      is_binary(id) and valid_source?(attrs["src"], id)
    end

    def valid_references?(%{"type" => "blob"}), do: false
    def valid_references?(%{"content" => content}) when is_list(content), do: Enum.all?(content, &valid_references?/1)
    def valid_references?(_), do: true

    defp valid_source?(nil, _id), do: true
    defp valid_source?(%{"id" => id} = src, expected) when is_binary(id), do: normalize_id(id) == expected and valid_source?(src["url"], expected)
    defp valid_source?(src, expected) when is_binary(src), do: extract_id_from_attrs(%{"src" => src}) == expected
    defp valid_source?(_, _id), do: false

    defp extract_id_from_attrs(%{"id" => id}) when is_binary(id) do
      normalize_id(id)
    end

    defp extract_id_from_attrs(%{"src" => %{"id" => id}}) when is_binary(id) do
      normalize_id(id)
    end

    defp extract_id_from_attrs(%{"src" => src}) when is_binary(src) do
      src
      |> String.split("/blobs/")
      |> List.last()
      |> normalize_id()
    end

    defp extract_id_from_attrs(_attrs), do: nil

    defp normalize_id(id) when is_binary(id) do
      case OperatelyWeb.Api.Helpers.decode_id(id) do
        {:ok, decoded_id} -> decoded_id
        _ -> nil
      end
    end

    defp normalize_id(_id), do: nil
  end

  defmodule Builder do
    def empty_content do
      %{"type" => "doc", "content" => [%{"type" => "paragraph"}]}
    end

    def doc(content) do
      %{type: "doc", content: content} |> Jason.encode!() |> Jason.decode!()
    end

    def paragraph(content) do
      %{type: "paragraph", content: content}
    end

    def text(text, marks \\ []) do
      %{type: "text", text: text, marks: marks}
    end

    def bold(text), do: %{type: "text", text: text, marks: [%{type: "bold"}]}
    def italic(text), do: %{type: "text", text: text, marks: [%{type: "italic"}]}
    def code(text), do: %{type: "text", text: text, marks: [%{type: "code"}]}

    def bg_gray(text), do: %{type: "text", text: text, marks: [%{type: "highlight", attrs: %{"highlight" => "bgGray"}}]}
    def bg_green(text), do: %{type: "text", text: text, marks: [%{type: "highlight", attrs: %{"highlight" => "bgGreen"}}]}
    def bg_yellow(text), do: %{type: "text", text: text, marks: [%{type: "highlight", attrs: %{"highlight" => "bgYellow"}}]}
    def bg_red(text), do: %{type: "text", text: text, marks: [%{type: "highlight", attrs: %{"highlight" => "bgRed"}}]}
  end
end
