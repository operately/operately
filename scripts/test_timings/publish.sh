#!/usr/bin/env bash
set -euo pipefail

# Match Collect Test Timings in .semaphore/semaphore.yml. Compare the PR
# merge's base and head from their common ancestor, just like change_in.
# Only skip on a clean diff. If history is unavailable, publish as usual.
if [[ "$SEMAPHORE_GIT_REF_TYPE" == "pull-request" ]] &&
  git diff --quiet HEAD^1...HEAD^2 -- \
    .semaphore Makefile scripts/test_timings scripts/test_splitting \
    scripts/run_unit_tests.js scripts/run_feature_tests.js scripts/restore-build.sh \
    app/config/test.exs app/test/test_helper.exs \
    app/lib/mix/tasks/tests_with_retries.ex app/lib/operately/junit_report_merger.ex; then
  exit 0
fi

suite="$1"
shard="$SEMAPHORE_JOB_INDEX"
make test.timings.extract TEST_TIMINGS_SUITE="$suite" TEST_TIMINGS_SHARD="$shard"
artifact push workflow -d "test-timing-fragments/$suite-$shard.json" "/tmp/test-timing-$suite-$shard.json" --force
