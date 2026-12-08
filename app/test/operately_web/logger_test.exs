defmodule OperatelyWeb.LoggerTest do
  use OperatelyWeb.ConnCase, async: false

  import ExUnit.CaptureLog

  setup do
    previous_level = Logger.level()
    Logger.configure(level: :info)
    on_exit(fn -> Logger.configure(level: previous_level) end)
    :ok
  end

  @attachment_id "166f9dec-f817-4b21-b700-b722ef9f4889"

  for {path, token, redacted_path, status} <- [
        {"/public/documents/:token", "dummy-document%2Ftoken", "/public/documents/[REDACTED]", 200},
        {"/Public/Documents/:token", "dummy-mixed-case-document-token", "/public/documents/[REDACTED]", 200},
        {"/public/%64ocuments/:token/", "dummy-alternate-document-token", "/public/documents/[REDACTED]", 200},
        {"/public/documents/:token/blobs/#{@attachment_id}", "dummy-attachment-token", "/public/documents/[REDACTED]/blobs/#{@attachment_id}", 404},
        {"/join/:token", "dummy-invitation-token", "/join/[REDACTED]", 200},
        {"/join/:token/full", "dummy-full-invitation-token", "/join/[REDACTED]/full", 200},
        {"/JOIN/:token", "Dummy-Invitation-Token", "/join/[REDACTED]", 200},
        {"/join/:token/FULL", "Dummy-Full-Invitation-Token", "/join/[REDACTED]/full", 200},
        {"/%4AoiN/:token/fUlL/", "Dummy%2FAlternate-Invitation-Token", "/join/[REDACTED]/full", 200}
      ] do
    test "logs #{path} with its response status and redacts the token", %{conn: conn} do
      token = unquote(token)
      path = String.replace(unquote(path), ":token", token)
      status = unquote(status)
      log = capture_log([level: :info], fn -> assert get(conn, path).status == status end)

      refute log =~ token
      refute log =~ URI.decode(token)
      assert_request_log(log, status, unquote(redacted_path))
    end
  end

  test "logs the plain invitation path with its response status", %{conn: conn} do
    log = capture_log([level: :info], fn -> assert get(conn, "/join").status == 200 end)

    assert_request_log(log, 200, "/join")
  end

  defp assert_request_log(log, status, path) do
    log = String.replace(log, ~r/\e\[[0-9;]*m/, "")
    assert log =~ "#{status} GET #{path} "
  end
end
