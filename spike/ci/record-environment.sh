#!/usr/bin/env bash
# Writes what this runner actually is to results/environment.txt.
set -uo pipefail

results="$GITHUB_WORKSPACE/results"
mkdir -p "$results"

{
  echo "== sw_vers"
  sw_vers
  echo
  echo "== xcode-select -p"
  xcode-select -p
  echo
  echo "== xcodebuild -version"
  xcodebuild -version
  echo
  echo "== rust"
  rustc --version
  cargo --version
  rustup show
  echo
  echo "== hardware"
  sysctl -n machdep.cpu.brand_string
  echo "ncpu=$(sysctl -n hw.ncpu)"
  echo "memsize_bytes=$(sysctl -n hw.memsize)"
  echo
  echo "== gpu"
  system_profiler SPDisplaysDataType 2>/dev/null | sed -n '1,25p'
  echo
  echo "== disk"
  df -h "$GITHUB_WORKSPACE"
} > "$results/environment.txt" 2>&1

cat "$results/environment.txt"
