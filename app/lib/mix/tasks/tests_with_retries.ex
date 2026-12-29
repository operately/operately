defmodule Mix.Tasks.TestsWithRetries do
  alias Operately.JUnitReportMerger
  alias Operately.JUnitRetrySummary

  @limit 5
  @report_dir "testreports"
  @final_report "junit.xml"
  @retry_summary "retries.md"

  def run(args), do: run(args, 0, [])

  defp run(args, run_index, previous_reports) do
    report = report_file(run_index)
    reports = previous_reports ++ [report]
    path = Path.join(@report_dir, report)
    if File.exists?(path), do: File.rm!(path)

    mix_args = if run_index == 0, do: ["test" | args], else: ["test", "--failed" | args]
    env = Map.put(System.get_env(), "JUNIT_REPORT_FILE", report)
    {_output, status} = System.cmd("mix", mix_args, env: env, into: IO.stream(:stdio, :line))

    cond do
      status == 0 ->
        finalize_reports(reports)

      not File.regular?(path) ->
        # If setup failed before ExUnit ran, --failed could select zero tests and pass.
        IO.puts(:stderr, "No test report was produced. Cannot retry only failed tests.")
        if previous_reports != [], do: finalize_reports(previous_reports)
        exit({:shutdown, status})

      run_index >= @limit ->
        finalize_reports(reports)
        exit({:shutdown, 1})

      true ->
        if run_index == 0, do: IO.puts("Rerunning failed tests...")
        run(args, run_index + 1, reports)
    end
  end

  defp finalize_reports(report_files) do
    input_paths = Enum.map(report_files, &Path.join(@report_dir, &1))
    output_path = Path.join(@report_dir, final_report())

    :ok = JUnitReportMerger.merge!(input_paths, output_path)
    :ok = JUnitRetrySummary.write!(input_paths, Path.join(@report_dir, @retry_summary))

    Enum.each(input_paths, fn path ->
      if path != output_path, do: File.rm(path)
    end)
  end

  defp final_report, do: System.get_env("JUNIT_FINAL_REPORT", @final_report)

  defp report_file(index), do: "junit-run-#{index}.xml"
end
