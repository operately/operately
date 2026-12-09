defmodule Operately.RichContent.MarkdownInlineSyntax do
  @moduledoc "Shared patterns for recognizing Markdown code spans and inline links."

  # Consume an unmatched backtick run whole so matching cannot start partway through it.
  def code_pattern, do: ~S/\\.|(?<fence>`+)(?!`)(?<code>.+?)(?<!`)\k<fence>(?!`)|`+/

  # Link labels can contain nested brackets and destinations can contain balanced parentheses.
  def link_pattern do
    ~S/\[(?<label>(?:\\.|[^\[\]\\]++|(?<brackets>\[(?:\\.|[^\[\]\\]++|(?&brackets))*\]))+)\]\((?<href>(?:\\.|[^()\\]++|(?<parens>\((?:\\.|[^()\\]++|(?&parens))*\)))+)\)/
  end
end
