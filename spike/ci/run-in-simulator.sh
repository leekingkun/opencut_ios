#!/usr/bin/env bash
# Installs $APP in an iPhone simulator, launches it with stdout and stderr
# captured, and takes screenshots while it runs.
#
# Configuration comes from the environment: BINARY, BUNDLE_ID, APP and the
# optional PREFERRED_DEVICE (an exact simulator name, default "iPhone 17").
#
# The outcome is written to results/status; the script itself exits 0 so the
# later steps still collect and push whatever was recorded.
set -uo pipefail

: "${BINARY:?}" "${BUNDLE_ID:?}" "${APP:?}"
preferred="${PREFERRED_DEVICE:-iPhone 17}"

results="$GITHUB_WORKSPACE/results"
mkdir -p "$results"

xcrun simctl list runtimes > "$results/simulator-runtimes.txt" 2>&1
xcrun simctl list devices available > "$results/simulator-devices.txt" 2>&1

# Prefer the preferred device on the newest iOS runtime, then any iPhone.
udid="$(python3 - "$preferred" <<'PY'
import json
import subprocess
import sys

preferred = sys.argv[1]
listing = json.loads(
    subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
)
best = None
for runtime, devices in listing["devices"].items():
    if "iOS-" not in runtime:
        continue
    version = tuple(int(part) for part in runtime.rsplit("iOS-", 1)[1].split("-"))
    for device in devices:
        if not device.get("isAvailable") or not device["name"].startswith("iPhone"):
            continue
        candidate = (version, device["name"] == preferred, device["name"], device["udid"])
        if best is None or candidate > best:
            best = candidate
if best is None:
    sys.exit("no available iPhone simulator")
print(best[3])
PY
)" || {
  echo "no available iPhone simulator" > "$results/status"
  exit 0
}

{
  echo "udid=$udid"
  xcrun simctl list devices | grep -F "$udid" | sed 's/^ *//'
} > "$results/simulator-choice.txt" 2>&1
cat "$results/simulator-choice.txt"

xcrun simctl boot "$udid" >> "$results/simulator-boot.log" 2>&1 || true
if ! xcrun simctl bootstatus "$udid" -b >> "$results/simulator-boot.log" 2>&1; then
  echo "simulator did not boot" > "$results/status"
  exit 0
fi

if ! xcrun simctl install "$udid" "$APP" > "$results/simulator-install.log" 2>&1; then
  echo "simulator install failed" > "$results/status"
  exit 0
fi
xcrun simctl listapps "$udid" > "$results/simulator-listapps.txt" 2>&1 || true

# The console process lives as long as the app does, so it doubles as a
# liveness probe.
xcrun simctl launch --console "$udid" "$BUNDLE_ID" \
  < /dev/null > "$results/app-console.log" 2>&1 &
console_pid=$!

launch="$results/simulator-launch.txt"
alive=yes
for shot in 1 2 3 4; do
  sleep 10
  kill -0 "$console_pid" 2>/dev/null || alive=no
  echo "t=$((shot * 10))s app_alive=$alive" >> "$launch"
  if ! xcrun simctl io "$udid" screenshot --type=png "$results/screenshot-$shot.png" \
    >> "$results/simulator-screenshot.log" 2>&1; then
    echo "screenshot $shot failed" >> "$results/simulator-screenshot.log"
  fi
done

xcrun simctl terminate "$udid" "$BUNDLE_ID" >> "$launch" 2>&1 || true
sleep 2
wait "$console_pid" 2>/dev/null
echo "console exit=$?" >> "$launch"

# What the simulated device logged for the app process, plus anything Metal
# related from the whole system.
xcrun simctl spawn "$udid" log show --last 10m --style compact \
  --predicate "processImagePath ENDSWITH '$BINARY'" \
  > "$results/app-system-log.txt" 2>&1 || true
xcrun simctl spawn "$udid" log show --last 10m --style compact \
  --predicate 'eventMessage CONTAINS[c] "metal" OR eventMessage CONTAINS[c] "gpui"' \
  > "$results/system-log-metal.txt" 2>&1 || true

if [[ "$alive" == yes ]]; then
  echo "success" > "$results/status"
else
  echo "app exited before the last screenshot" > "$results/status"
fi
{
  cat "$launch"
  ls -la "$results"/screenshot-*.png 2>/dev/null
} > "$results/status-details.txt" 2>&1
