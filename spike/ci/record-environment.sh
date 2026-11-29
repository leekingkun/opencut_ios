#!/usr/bin/env bash
# Writes what this runner actually is to results/environment.txt, and says the
# essentials back as a workflow annotation, which can be read without signing
# in to GitHub.
set -uo pipefail

: "${WORKSPACE:?}"

results="$WORKSPACE/results"
mkdir -p "$results"

{
  echo "== pwd"
  pwd
  echo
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
  df -h "$WORKSPACE"
  echo
  echo "== environment variable names"
  env | cut -d= -f1 | sort | tr '\n' ' '
  echo
} > "$results/environment.txt" 2>&1 || true

echo "::notice title=spike-environment::cwd=$(pwd); WORKSPACE=$WORKSPACE; GITHUB_WORKSPACE=${GITHUB_WORKSPACE:-unset}; GITHUB_ENV=${GITHUB_ENV:-unset}; RUNNER_TEMP=${RUNNER_TEMP:-unset}"
echo "wrote $results/environment.txt"
