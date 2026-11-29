#!/usr/bin/env bash
# Installs $TEMP_DIR/$APP_NAME.app in an iPhone simulator, launches it with
# stdout and stderr captured, and takes screenshots while it runs.
#
# Configuration comes from the environment: WORKSPACE, TEMP_DIR, BINARY,
# BUNDLE_ID, APP_NAME and the optional PREFERRED_DEVICE (an exact simulator
# name, default "iPhone 17").
#
# The outcome is written to results/status; the script itself exits 0 so the
# later steps still collect and push whatever was recorded. Failures and the
# first lines of the app's console output are repeated as annotations.
set -uo pipefail

: "${WORKSPACE:?}" "${TEMP_DIR:?}" "${BINARY:?}" "${BUNDLE_ID:?}" "${APP_NAME:?}"
preferred="${PREFERRED_DEVICE:-iPhone 17}"

app="$TEMP_DIR/$APP_NAME.app"
results="$WORKSPACE/results"
launch="$results/simulator-launch.txt"
mkdir -p "$results"

fail() {
  echo "$1" > "$results/status"
  echo "::error title=spike-simulator::$1"
  if [[ -s "$results/app-console.log" ]]; then
    head -c 700 "$results/app-console.log" | tr '\r\n' '  ' | cut -c1-700 \
      | while IFS= read -r text; do
      echo "::error title=spike-app-console::$text"
    done
  fi
  exit 0
}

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
)" || fail "no available iPhone simulator"

{
  echo "udid=$udid"
  xcrun simctl list devices | grep -F "$udid" | sed 's/^ *//'
} > "$results/simulator-choice.txt" 2>&1
echo "::notice title=spike-simulator::$(tail -n 1 "$results/simulator-choice.txt")"

xcrun simctl boot "$udid" >> "$results/simulator-boot.log" 2>&1 || true
xcrun simctl bootstatus "$udid" -b >> "$results/simulator-boot.log" 2>&1 \
  || fail "simulator did not boot"

xcrun simctl install "$udid" "$app" > "$results/simulator-install.log" 2>&1 \
  || fail "simulator install failed"
xcrun simctl listapps "$udid" > "$results/simulator-listapps.txt" 2>&1 || true

# The console process lives as long as the app does, so it doubles as a
# liveness probe.
xcrun simctl launch --console "$udid" "$BUNDLE_ID" \
  < /dev/null > "$results/app-console.log" 2>&1 &
console_pid=$!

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

{
  cat "$launch"
  ls -la "$results"/screenshot-*.png 2>/dev/null
} > "$results/status-details.txt" 2>&1

if [[ "$alive" == yes ]]; then
  echo "success" > "$results/status"
  echo "::notice title=spike-simulator::app was still running after 40 seconds"
else
  echo "app exited before the last screenshot" > "$results/status"
  cat "$launch" | tr '\n' ';' | cut -c1-300 \
    | while IFS= read -r text; do echo "::error title=spike-simulator::$text"; done
  if [[ -s "$results/app-console.log" ]]; then
    head -c 700 "$results/app-console.log" | tr '\r\n' '  ' | cut -c1-700 \
      | while IFS= read -r text; do
      echo "::error title=spike-app-console::$text"
    done
  fi
fi
