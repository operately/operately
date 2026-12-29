#!/usr/bin/env bash
set -euo pipefail

# Setup normally outlasts the planner. Bound the wait even if a download stalls.
if ! timeout 60s retry --times 30 --sleep 2 artifact pull workflow test-manifests.tar.gz --force; then
  echo "Could not fetch the test manifests within 60 seconds. Check the Prepare Test Manifests job." >&2
  exit 1
fi

tar -xzf test-manifests.tar.gz
