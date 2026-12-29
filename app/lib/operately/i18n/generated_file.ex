defmodule Operately.I18n.GeneratedFile do
  @moduledoc false

  # Preserve timestamps so an unchanged catalog does not trigger Mix or Vite.
  def write!(path, content) do
    data = IO.iodata_to_binary(content)

    if File.read(path) != {:ok, data} do
      File.write!(path, data)
    end

    :ok
  end
end
