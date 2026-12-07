defimpl OperatelyWeb.Api.Serializable, for: Operately.Blobs.Blob do
  def serialize(blob, level: :essential) do
    %{
      id: OperatelyWeb.Paths.blob_id(blob),
      storage_type: blob.storage_type && Atom.to_string(blob.storage_type),
      status: Atom.to_string(blob.status),
      filename: blob.filename,
      size: blob.size,
      content_type: blob.content_type,
      height: blob.height,
      width: blob.width,
      url: Ecto.assoc_loaded?(blob) && Operately.Blobs.Blob.url(blob),
    }
  end
end
