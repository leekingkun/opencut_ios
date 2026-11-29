#!/usr/bin/env bash
# Adds reference material to results/: the lockfile cargo resolved, the size of
# the build directory, and any crash reports the simulator run produced.
set -uo pipefail

: "${WORKSPACE:?}"

results="$WORKSPACE/results"
mkdir -p "$results"

if [[ -f "$WORKSPACE/Cargo.lock" ]]; then
  cp "$WORKSPACE/Cargo.lock" "$results/Cargo.lock.resolved"
fi

du -sh "$WORKSPACE/target" > "$results/target-size.txt" 2>&1 || true

if [[ -n "${HOME:-}" && -d "$HOME/Library/Logs/DiagnosticReports" ]]; then
  mkdir -p "$results/crash-reports"
  find "$HOME/Library/Logs/DiagnosticReports" -maxdepth 1 -type f -mmin -120 \
    \( -name '*.ips' -o -name '*.crash' \) 2>/dev/null | head -n 10 \
    | while IFS= read -r report; do
      cp "$report" "$results/crash-reports/" 2>/dev/null || true
    done
fi

ls -la "$results" > "$results/index.txt"
cat "$results/index.txt"
