defmodule Mix.Tasks.TestsWithRetriesTest do
  use ExUnit.Case, async: true

  @tag :tmp_dir
  test "a setup failure cannot pass by retrying an empty list of failed tests", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "testreports"))
    File.touch!(Path.join(dir, "testreports/junit-run-0.xml"))

    {output, status} =
      run_task(dir, """
      if [ "$2" = "--failed" ]; then exit 0; fi
      exit 42
      """)

    assert status == 42, output
  end

  @tag :tmp_dir
  test "a retry that fails during setup still publishes completed attempts", %{tmp_dir: dir} do
    fixtures = Path.expand("../../fixtures/junit_reports", __DIR__)
    File.cp!(Path.join(fixtures, "initial_with_failure.xml"), Path.join(dir, "initial.xml"))
    File.cp!(Path.join(fixtures, "retry_still_failing.xml"), Path.join(dir, "retry.xml"))

    {output, status} =
      run_task(dir, """
      mkdir -p testreports
      case "$JUNIT_REPORT_FILE" in
        junit-run-0.xml) cp initial.xml "testreports/$JUNIT_REPORT_FILE" ;;
        junit-run-1.xml) cp retry.xml "testreports/$JUNIT_REPORT_FILE" ;;
        *) exit 43 ;;
      esac
      exit 2
      """)

    assert status == 43, output
    report = File.read!(Path.join(dir, "testreports/junit.xml"))
    assert report =~ "test one"
    assert report =~ "still broken"
    assert File.read!(Path.join(dir, "testreports/retries.md")) =~ "first failure"
  end

  defp run_task(dir, script) do
    mix = Path.join(dir, "mix")
    File.write!(mix, "#!/bin/sh\n" <> script)
    File.chmod!(mix, 0o755)

    args = [
      "-pa",
      Application.app_dir(:operately, "ebin"),
      "-e",
      "Mix.Tasks.TestsWithRetries.run([])"
    ]

    System.cmd("elixir", args,
      cd: dir,
      env: [{"PATH", "#{dir}:#{System.fetch_env!("PATH")}"}],
      stderr_to_stdout: true
    )
  end
end
