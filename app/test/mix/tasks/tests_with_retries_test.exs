defmodule Mix.Tasks.TestsWithRetriesTest do
  use ExUnit.Case, async: true

  @tag :tmp_dir
  test "a setup failure cannot pass by retrying an empty list of failed tests", %{tmp_dir: dir} do
    # Simulate a failed migration followed by a successful mix test --failed.
    mix = Path.join(dir, "mix")

    File.write!(mix, """
    #!/bin/sh
    if [ "$2" = "--failed" ]; then exit 0; fi
    exit 42
    """)

    File.chmod!(mix, 0o755)

    File.mkdir_p!(Path.join(dir, "testreports"))
    File.touch!(Path.join(dir, "testreports/junit-run-0.xml"))

    args = [
      "-pa",
      Application.app_dir(:operately, "ebin"),
      "-e",
      "Mix.Tasks.TestsWithRetries.run([])"
    ]

    {output, status} =
      System.cmd("elixir", args,
        cd: dir,
        env: [{"PATH", "#{dir}:#{System.fetch_env!("PATH")}"}],
        stderr_to_stdout: true
      )

    assert status == 42, output
  end
end
