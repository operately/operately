defmodule OperatelyWeb.BlobController do
  use OperatelyWeb, :controller
  use Gettext, backend: OperatelyWeb.Gettext

  alias Operately.Blobs
  alias Operately.Blobs.Blob
  alias Operately.Repo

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
             %Blob{} = blob <- find_blob(conn, uuid) do
          {:ok, url} = Blobs.get_signed_get_url(blob, disposition, Map.get(params, "filename"))
          redirect(conn, external: url)
        else
          _ -> send_resp(conn, 404, "")
        end
    end
  end

  defp find_blob(conn, id) do
    account = conn.assigns.current_account
    Blobs.get_for_download(account, id) || support_session_blob(account, conn.cookies["support_session_token"], id)
  end

  defp support_session_blob(%{site_admin: true} = account, token, id) when is_binary(token) do
    with %Blob{} = blob <- Repo.get_by(Blob, id: id, purpose: :company_file),
         %{company: %Operately.Companies.Company{} = company} <- Repo.preload(blob, :company),
         {:ok, _person} <- OperatelyEE.SupportSession.get_as_person(token, account, company) do
      blob
    else
      _ -> nil
    end
  end

  defp support_session_blob(_account, _token, _id), do: nil
end
