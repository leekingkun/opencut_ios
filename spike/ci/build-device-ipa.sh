#!/usr/bin/env bash
# Builds one workspace package as a release binary for real iOS devices,
# wraps it in an unsigned .ipa (ad-hoc signed, to be re-signed by Sideloadly)
# and force-pushes it to $BRANCH.
#
# Configuration comes from the environment:
#   WORKSPACE, TEMP_DIR, PACKAGE, BINARY, BUNDLE_ID, APP_NAME, IOS_TARGET,
#   IPHONEOS_DEPLOYMENT_TARGET, BRANCH
#
# The first error lines of the build are repeated as workflow annotations.
set -euo pipefail

: "${WORKSPACE:?}" "${TEMP_DIR:?}" "${PACKAGE:?}" "${BINARY:?}" "${BUNDLE_ID:?}"
: "${APP_NAME:?}" "${IOS_TARGET:?}" "${IPHONEOS_DEPLOYMENT_TARGET:?}" "${BRANCH:?}"

results="$WORKSPACE/results"
template="$WORKSPACE/spike/ci/Info-device.plist"

report_failure() {
  status="$1"
  line="$2"
  echo "::error title=spike-device::exited with status $status at line $line"
  if [[ -f "$results/build.log" ]]; then
    tail -n 30 "$results/build.log" > "$results/build-tail.txt"
    grep -m 8 -E '^error|^Caused by|^ *--> |failed to|not found|Permission denied|No such file' \
      "$results/build.log" | cut -c1-220 | while IFS= read -r text; do
      echo "::error title=spike-device-cargo::$text"
    done
  fi
}
trap 'status=$?; line=$LINENO; report_failure "$status" "$line"; exit "$status"' ERR

mkdir -p "$results"

cd "$WORKSPACE"
echo "cargo build --release -p $PACKAGE --target $IOS_TARGET" > "$results/build-command.txt"

cargo build --release -p "$PACKAGE" --target "$IOS_TARGET" 2>&1 | tee "$results/build.log"

executable="target/$IOS_TARGET/release/$BINARY"
if [[ ! -f "$executable" ]]; then
  echo "executable not found: $executable" | tee -a "$results/build.log"
  exit 1
fi

app="$TEMP_DIR/Payload/$APP_NAME.app"
rm -rf "$TEMP_DIR/Payload"
mkdir -p "$app"
cp "$executable" "$app/$BINARY"
sed \
  -e "s|__CFBundleExecutable__|$BINARY|g" \
  -e "s|__CFBundleIdentifier__|$BUNDLE_ID|g" \
  -e "s|__CFBundleName__|$APP_NAME|g" \
  "$template" > "$app/Info.plist"
codesign --force --sign - "$app" 2>&1 | tee "$results/codesign.log"

ipa="$TEMP_DIR/$APP_NAME.ipa"
rm -f "$ipa"
( cd "$TEMP_DIR" && zip -qry "$ipa" Payload )

{
  echo "== app bundle"
  ls -la "$app"
  echo
  echo "== executable"
  file "$executable"
  echo
  echo "== build version (platform, minimum OS, SDK)"
  xcrun vtool -show-build "$executable" 2>&1 | head -n 14
  echo
  echo "== signature"
  codesign -dv "$app" 2>&1 | head -n 8
  echo
  echo "== ipa"
  ls -la "$ipa"
  unzip -l "$ipa" | tail -n 8
} > "$results/build-info.txt" 2>&1
cat "$results/build-info.txt"

# Publish as a fresh, parentless commit on $BRANCH. Assembled in a separate
# index file, so the job's own checkout is not touched.
export GIT_INDEX_FILE="$TEMP_DIR/spike-device-index"
export GIT_AUTHOR_NAME="github-actions[bot]"
export GIT_AUTHOR_EMAIL="41898282+github-actions[bot]@users.noreply.github.com"
export GIT_COMMITTER_NAME="$GIT_AUTHOR_NAME"
export GIT_COMMITTER_EMAIL="$GIT_AUTHOR_EMAIL"
rm -f "$GIT_INDEX_FILE"

rm -rf device-build
mkdir -p device-build
cp "$ipa" "device-build/$APP_NAME.ipa"
cp "$results/build-info.txt" "device-build/BUILD-INFO.txt"
{
  echo "source commit: $(git rev-parse HEAD)"
  echo "workflow run:  ${GITHUB_RUN_NUMBER:-unknown}"
} > "device-build/SOURCE.txt"

git read-tree --empty
git add device-build
tree="$(git write-tree)"
commit="$(git commit-tree "$tree" -m "Unsigned device build of $PACKAGE")"
git push --force origin "$commit:refs/heads/$BRANCH"

size="$(du -h "$ipa" | cut -f1 | tr -d ' ')"
echo "::notice title=spike-device::built $APP_NAME.ipa ($size) and pushed it to $BRANCH"
