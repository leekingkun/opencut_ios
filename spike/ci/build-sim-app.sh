#!/usr/bin/env bash
# Builds one workspace package for the iOS simulator and wraps the executable
# in a minimal .app bundle, the way upstream's own example does it
# (Zed: crates/gpui_ios/examples/ios/build-simulator.sh).
#
# Configuration comes from the environment:
#   WORKSPACE, TEMP_DIR, PACKAGE, BINARY, BUNDLE_ID, APP_NAME, IOS_TARGET,
#   IPHONEOS_DEPLOYMENT_TARGET
#
# results/status starts as "build failed" and is only replaced once packaging
# succeeded; the simulator step decides the final outcome. The first error
# lines of the build are repeated as workflow annotations.
set -euo pipefail

: "${WORKSPACE:?}" "${TEMP_DIR:?}" "${PACKAGE:?}" "${BINARY:?}" "${BUNDLE_ID:?}"
: "${APP_NAME:?}" "${IOS_TARGET:?}" "${IPHONEOS_DEPLOYMENT_TARGET:?}"

results="$WORKSPACE/results"
app="$TEMP_DIR/$APP_NAME.app"
template="$WORKSPACE/spike/ci/Info.plist"

report_failure() {
  status="$1"
  line="$2"
  echo "::error title=spike-build::exited with status $status at line $line"
  if [[ -f "$results/build.log" ]]; then
    tail -n 30 "$results/build.log" > "$results/build-tail.txt"
    grep -m 8 -E '^error|^Caused by|^ *--> |failed to|not found|Permission denied|No such file' \
      "$results/build.log" | cut -c1-220 | while IFS= read -r text; do
      echo "::error title=cargo::$text"
    done
  fi
}
trap 'status=$?; line=$LINENO; report_failure "$status" "$line"; exit "$status"' ERR

mkdir -p "$results"
echo "build failed" > "$results/status"

cd "$WORKSPACE"
echo "cargo build -p $PACKAGE --target $IOS_TARGET" > "$results/build-command.txt"

cargo build -p "$PACKAGE" --target "$IOS_TARGET" 2>&1 | tee "$results/build.log"

executable="target/$IOS_TARGET/debug/$BINARY"
if [[ ! -f "$executable" ]]; then
  echo "executable not found: $executable" | tee -a "$results/build.log"
  exit 1
fi

rm -rf "$app"
mkdir -p "$app"
cp "$executable" "$app/$BINARY"
sed \
  -e "s|__CFBundleExecutable__|$BINARY|g" \
  -e "s|__CFBundleIdentifier__|$BUNDLE_ID|g" \
  -e "s|__CFBundleName__|$APP_NAME|g" \
  "$template" > "$app/Info.plist"
codesign --force --sign - "$app" 2>&1 | tee "$results/codesign.log"

{
  ls -la "$app"
  file "$executable"
} > "$results/app-contents.txt" 2>&1

echo "$app" > "$results/app-path.txt"
echo "packaged" > "$results/status"
echo "::notice title=spike-build-done::$PACKAGE built and packaged as $app"
