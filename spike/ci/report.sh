#!/usr/bin/env bash
# Prints the outcome as a workflow annotation (readable without signing in)
# and fails the job unless the app was built, installed and still running
# after 40 seconds.
set -uo pipefail

: "${WORKSPACE:?}"

cd "$WORKSPACE" || exit 1
status="$(cat results/status 2>/dev/null || echo missing)"

echo "::notice title=spike-outcome::status=$status"
if [[ -f results/status-details.txt ]]; then
  head -n 5 results/status-details.txt
fi
ls -la results 2>/dev/null | head -n 30

test "$status" = success
