defmodule Operately.Blobs.ContentDisposition do
  def format(disposition, filename) do
    encoded_filename = URI.encode(filename, &URI.char_unreserved?/1)
    header = ~s(#{disposition}; filename="#{encoded_filename}")
    if encoded_filename == filename, do: header, else: header <> "; filename*=utf-8''#{encoded_filename}"
  end
end
