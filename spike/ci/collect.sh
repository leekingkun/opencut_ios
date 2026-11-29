#!/usr/bin/env bash
# Adds reference material to results/: the lockfile cargo resolved and any
# crash reports the simulator run produced.
set -uo pipefail

results="$GITHUB_WORKSPACE/results"
mkdir -p "$results"

if [[ -f "$GITHUB_WORKSPACE/Cargo.lock" ]]; then
  cp "$GITHUB_WORKSPACE/Cargo.lock" "$results/Cargo.lock.resolved"
fi

du -sh "$GITHUB_WORKSPACE/target" > "$results/target-size.txt" 2>&1 || true

mkdir -p "$results/crash-reports"
if [[ -d "$HOME/Library/Logs/DiagnosticReports" ]]; then
  find "$HOME/Library/Logs/DiagnosticReports" -maxdepth 1 -type f -mmin -120 \
    \( -name '*.ips' -o -name '*.crash' \) 2>/dev/null | head -n 10 \
    | while IFS= read -r report; do
      cp "$report" "$results/crash-reports/" 2>/dev/null || true
    done
fi

ls -la "$results" > "$results/index.txt"
cat "$results/index.txt"
