#!/usr/bin/env bash
# Builds one workspace package for the iOS simulator and wraps the executable
# in a minimal .app bundle, the way upstream's own example does it
# (Zed: crates/gpui_ios/examples/ios/build-simulator.sh).
#
# Configuration comes from the environment:
#   PACKAGE, BINARY, BUNDLE_ID, APP_NAME, IOS_TARGET, IPHONEOS_DEPLOYMENT_TARGET
#
# results/status starts as "build failed" and is only replaced once packaging
# succeeded; the simulator step decides the final outcome.
set -euo pipefail

: "${PACKAGE:?}" "${BINARY:?}" "${BUNDLE_ID:?}" "${APP_NAME:?}"
: "${IOS_TARGET:?}" "${IPHONEOS_DEPLOYMENT_TARGET:?}"

results="$GITHUB_WORKSPACE/results"
app="$RUNNER_TEMP/$APP_NAME.app"
template="$GITHUB_WORKSPACE/spike/ci/Info.plist"

mkdir -p "$results"
echo "build failed" > "$results/status"

cd "$GITHUB_WORKSPACE"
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
echo "APP=$app" >> "$GITHUB_ENV"
echo "packaged" > "$results/status"
