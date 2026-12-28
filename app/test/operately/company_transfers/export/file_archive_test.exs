defmodule Operately.CompanyTransfers.Export.FileArchiveTest do
  use Operately.DataCase

  import ExUnit.CaptureLog
  import Operately.BlobsFixtures

  alias Operately.Blobs.Blob
  alias Operately.CompanyTransfers.BlobIO
  alias Operately.CompanyTransfers.Export.FileArchive
  alias Operately.CompanyTransfers.Package.Archive
  alias Operately.Support.QueryCounter

  setup do
    Application.put_env(:operately, :storage_type, "local")
    {:ok, Factory.setup(%{})}
  end

  test "create!/3 batches blob reads and preserves every archive entry", ctx do
    ctx = ctx |> Factory.add_blob(:first_blob) |> Factory.add_blob(:second_blob)
    data = ~s({"tables":[]})
    first_content = String.duplicate("a", ctx.first_blob.size)
    second_content = :binary.copy(<<255>>, ctx.second_blob.size)
    File.write!(storage_path(ctx.first_blob), first_content)
    File.write!(storage_path(ctx.second_blob), second_content)

    json_path = temp_path("data.json")
    zip_path = temp_path("file-archive-query-count.zip")
    on_exit(fn -> cleanup_paths([json_path, zip_path]) end)
    File.write!(json_path, data)

    first = {%{"blob_id" => ctx.first_blob.id, "path" => "blobs/#{ctx.first_blob.id}/first.txt"}, first_content}
    second = {%{"blob_id" => ctx.second_blob.id, "path" => "blobs/#{ctx.second_blob.id}/second.bin"}, second_content}
    repeated = {%{"blob_id" => String.upcase(ctx.first_blob.id), "path" => "blobs/#{ctx.first_blob.id}/copy.txt"}, first_content}

    for {file_payloads, expected_selects} <- [{[], 0}, {[first], 1}, {[first, second], 1}, {[first, second, repeated], 1}] do
      files = Enum.map(file_payloads, &elem(&1, 0))

      {^zip_path, counts} = QueryCounter.count_selects(["blobs"], fn -> FileArchive.create!(zip_path, json_path, files) end)

      assert Map.get(counts, "blobs", 0) == expected_selects

      expected_entries = [{"data.json", data} | Enum.map(file_payloads, fn {%{"path" => path}, content} -> {"files/#{path}", content} end)]
      actual_paths = Enum.map(Archive.list_entries!(zip_path), & &1.path)
      assert Enum.sort(actual_paths) == Enum.sort(Enum.map(expected_entries, &elem(&1, 0)))

      for {path, content} <- expected_entries do
        assert Archive.read_entry!(zip_path, path) == content
      end
    end
  end

  @tag :tmp_dir
  test "create!/3 leaves the manifest intact when an entry path is rejected", ctx do
    ctx = Factory.add_blob(ctx, :blob)
    json_path = Path.join(ctx.tmp_dir, "data.json")
    zip_path = Path.join(ctx.tmp_dir, "export.zip")
    File.write!(json_path, "{}")

    files = [%{"blob_id" => ctx.blob.id, "path" => "../data.json"}]
    assert_raise ArgumentError, fn -> FileArchive.create!(zip_path, json_path, files) end

    assert File.read!(json_path) == "{}"
  end

  test "create!/3 skips blobs whose storage file is missing", ctx do
    present_blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id, size: byte_size("present content")})
    missing_blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id})

    source_path = temp_path("file-archive-source.txt")
    json_path = temp_path("data.json")
    File.write!(source_path, "present content")
    File.write!(json_path, ~s({"tables":[]}))

    on_exit(fn ->
      cleanup_paths([source_path, json_path, storage_path(present_blob)])
    end)

    assert {:ok, _} = BlobIO.upload_to_blob(present_blob, source_path)

    zip_path = temp_path("file-archive-skip.zip")
    extract_dir = temp_path("file-archive-skip-extract")

    on_exit(fn -> cleanup_paths([zip_path, extract_dir]) end)

    files = [
      %{"blob_id" => present_blob.id, "path" => "blobs/#{present_blob.id}/#{present_blob.filename}"},
      %{"blob_id" => missing_blob.id, "path" => "blobs/#{missing_blob.id}/#{missing_blob.filename}"}
    ]

    log = capture_log([level: :warning], fn -> assert ^zip_path = FileArchive.create!(zip_path, json_path, files) end)
    assert log =~ "Skipping blob #{missing_blob.id} during export: storage file unavailable"

    extracted = Archive.extract!(zip_path, extract_dir)

    assert Path.join(extract_dir, "files/blobs/#{present_blob.id}/#{present_blob.filename}") in extracted
    refute Path.join(extract_dir, "files/blobs/#{missing_blob.id}/#{missing_blob.filename}") in extracted
  end

  test "create!/3 succeeds when all blob storage files are missing", ctx do
    blob = blob_fixture(%{company_id: ctx.company.id, author_id: ctx.creator.id})

    json_path = temp_path("data.json")
    File.write!(json_path, ~s({"tables":[]}))
    zip_path = temp_path("file-archive-all-missing.zip")

    on_exit(fn -> cleanup_paths([json_path, zip_path]) end)

    files = [%{"blob_id" => blob.id, "path" => "blobs/#{blob.id}/#{blob.filename}"}]

    assert ^zip_path = FileArchive.create!(zip_path, json_path, files)
    assert File.exists?(zip_path)
  end

  test "create!/3 raises when a blob row is missing" do
    blob_id = Ecto.UUID.generate()
    files = [%{"blob_id" => blob_id, "path" => "blobs/#{blob_id}/missing.txt"}]
    json_path = temp_path("data.json")
    zip_path = temp_path("file-archive-missing-row.zip")
    on_exit(fn -> cleanup_paths([json_path, zip_path]) end)
    File.write!(json_path, ~s({"tables":[]}))

    assert_raise Ecto.NoResultsError, fn -> FileArchive.create!(zip_path, json_path, files) end
  end

  defp temp_path(name) do
    Path.join(System.tmp_dir!(), "#{System.unique_integer([:positive])}-#{name}")
  end

  defp storage_path(%Blob{} = blob) do
    Path.join("/media", Blob.path(blob))
  end

  defp cleanup_paths(paths) do
    Enum.each(paths, fn path ->
      if File.exists?(path), do: File.rm_rf!(path)
    end)
  end
end
