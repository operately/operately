require "fileutils"
require "open3"

module TestTimings
  # Semaphore change_in matches path prefixes, including files like Makefile.ci.
  PR_PATHS = %w[
    .semaphore Makefile scripts/test_timings scripts/test_splitting
    scripts/run_unit_tests.js scripts/run_feature_tests.js scripts/restore-build.sh
    app/config/test.exs app/test/test_helper.exs app/mix.exs app/mix.lock
    app/lib/mix/tasks/tests_with_retries.ex app/lib/operately/junit_report_merger.ex
  ].freeze

  def self.collect_for_changes?(paths)
    paths.any? { |path| path.start_with?(*PR_PATHS) }
  end

  def self.pull_request_range(sha)
    # Pin the comparison to the workflow's merge, even on a rerun after a push.
    return "#{sha}^1...#{sha}^2" if ENV["SEMAPHORE_GIT_PR_SLUG"] == ENV["SEMAPHORE_GIT_REPO_SLUG"]

    # For forks, change_in uses the supplied range or compares against main.
    range = ENV["SEMAPHORE_GIT_COMMIT_RANGE"]
    range.to_s.empty? ? "main...#{sha}" : range
  end

  def self.skip_collection?
    return false unless ENV["SEMAPHORE_GIT_REF_TYPE"] == "pull-request"

    sha = ENV.fetch("SEMAPHORE_GIT_SHA")
    diff = ["git", "diff", "--name-only", "-z", pull_request_range(sha), "--"]
    files, _, status = Open3.capture3(*diff)

    # The default shallow checkout can omit the merge base on older PRs.
    if !status.success? && system("timeout", "10s", "git", "fetch", "--no-tags", "--deepen=100", "origin", sha)
      files, _, status = Open3.capture3(*diff)
    end

    unless status.success?
      warn "Could not compare PR changes. Keeping test timing collection enabled."
      return false
    end

    !collect_for_changes?(files.split("\0"))
  end
end

if $PROGRAM_NAME == __FILE__
  marker = "test-manifests/skip-timings"
  TestTimings.skip_collection? ? FileUtils.touch(marker) : FileUtils.rm_f(marker)
end
