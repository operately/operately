defmodule OperatelyWeb.BlobController do
  use OperatelyWeb, :controller
  use Gettext, backend: OperatelyWeb.Gettext

  alias Operately.Blobs

  def get(conn, params) do
    id = Map.get(params, "id")
    disposition = Map.get(params, "disposition", "inline")

    cond do
      id == nil ->
        conn |> put_status(400) |> text(gettext("Missing id"))

      !Blobs.SignedUrls.is_valid_disposition?(disposition) ->
        conn |> put_status(400) |> text(gettext("Invalid disposition"))

      true ->
        with {:ok, uuid} <- Ecto.UUID.cast(id),
             %Blobs.Blob{} = blob <- Blobs.get_for_download(conn.assigns.current_account, uuid) do
          {:ok, url} = Blobs.get_signed_get_url(blob, disposition)
          redirect(conn, external: url)
        else
          _ -> send_resp(conn, 404, "")
        end
    end
  end
end
