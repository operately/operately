#!/usr/bin/env bash
set -euo pipefail

if [[ -f test-manifests/skip-timings ]]; then
  exit 0
fi

suite="$1"
shard="$SEMAPHORE_JOB_INDEX"
make test.timings.extract TEST_TIMINGS_SUITE="$suite" TEST_TIMINGS_SHARD="$shard"
artifact push workflow -d "test-timing-fragments/$suite-$shard.json" "/tmp/test-timing-$suite-$shard.json" --force
