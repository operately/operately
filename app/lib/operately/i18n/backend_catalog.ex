defmodule Operately.I18n.BackendCatalog do
  @moduledoc false

  @pattern "*/LC_MESSAGES/*.po"
  @sources Path.wildcard(Path.join("priv/gettext", @pattern))

  # Gettext tracks the generated files. Also track additions and removals in the source tree.
  def __mix_recompile__?, do: Path.wildcard(Path.join("priv/gettext", @pattern)) != @sources
  def sources, do: @sources

  def prepare!(dir) do
    paths = Enum.map(@sources, &Path.relative_to(&1, "priv/gettext"))
    outputs = Enum.map(paths, &Path.join(dir, &1))

    for stale <- Path.wildcard(Path.join(dir, @pattern)) -- outputs do
      File.rm!(stale)
    end

    Enum.zip(@sources, outputs)
    |> Map.new(fn {source, output} ->
      [locale, "LC_MESSAGES", domain] = source |> Path.split() |> Enum.take(-3)
      catalog = Expo.PO.parse_file!(source)
      {simple, compiled} = Enum.split_with(catalog.messages, &simple_frontend_message?/1)

      File.mkdir_p!(Path.dirname(output))
      Operately.I18n.GeneratedFile.write!(output, Expo.PO.compose(%{catalog | messages: compiled}))

      translations = Map.new(simple, &{IO.iodata_to_binary(&1.msgid), IO.iodata_to_binary(&1.msgstr)})
      {{locale, Path.rootname(domain)}, translations}
    end)
  end

  # Keep Gettext's normal handling for context, interpolation, plurals and untranslated entries.
  defp simple_frontend_message?(%Expo.Message.Singular{extracted_comments: ["frontend"], msgctxt: nil, obsolete: false} = message) do
    translation = IO.iodata_to_binary(message.msgstr)
    translation != "" and not String.contains?(translation, "%{") and not String.contains?(IO.iodata_to_binary(message.msgid), "%{")
  end

  defp simple_frontend_message?(_), do: false
end
