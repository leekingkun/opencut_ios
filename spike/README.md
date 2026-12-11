# iOS spike (throwaway)

Everything in this folder, the workflow in `.github/workflows/ios-spike.yml`
and the `SPIKE ONLY` changes to `Cargo.toml` and `apps/desktop` exist to answer
one question and are then discarded:

> Can GPUI from Zed main (pinned commit `9fa23a0c`) and OpenCut's desktop shell
> build for the iOS simulator and render on a GitHub-hosted macOS runner?

Nothing here is meant to be kept. The branch also drops the upstream
`bun-ci.yml` workflow so pushes do not start unrelated CI.

## How it runs

`ios-spike.yml` starts two jobs in parallel on `macos-26` runners (arm64, with
an iPhone 17 simulator):

| Job                 | Package                 | What it checks                                                     |
| ------------------- | ----------------------- | ------------------------------------------------------------------ |
| `upstream-example`  | `spike-upstream-example` | The runner: toolchain, simulator, Metal rendering, without OpenCut |
| `opencut-shell`     | `opencut-desktop`       | OpenCut's desktop shell against Zed main                           |

Both jobs use `ci/action/action.yml`: build the package for
`aarch64-apple-ios-sim`, wrap the executable in an `.app` with `ci/Info.plist`
(ad-hoc signed, as upstream's `build-simulator.sh` does), boot the simulator,
install, launch with stdout and stderr captured, take four screenshots, and
collect crash reports and the system log.

Results are force-pushed to `spike-results/<job>` and uploaded as a workflow
artifact. `results/status` holds the outcome: `build failed`, `packaged`
(built but the simulator step did not finish), a short failure description, or
`success` (built, installed, and the app was still running after 40 seconds).

The scripts are called through `bash` and receive their locations through
`WORKSPACE` and `TEMP_DIR`, so they do not depend on the executable bit or on
the runner's default `GITHUB_*` variables. The essentials (environment,
build errors, simulator outcome) are also written as workflow annotations,
which can be read through GitHub's API without signing in.

## Device probe

`ios-device.yml` runs on every push and answers the next question: can the
shell be built for a real iPhone? `ci/build-device-ipa.sh` builds
`opencut-desktop` in release mode for `aarch64-apple-ios`, wraps it with
`ci/Info-device.plist` in an ad-hoc signed `.app` inside an unsigned `.ipa`,
and force-pushes it to the `spike-device` branch together with a build record.
Sideloadly then re-signs that `.ipa` with a free Apple ID and installs it.
Nothing here runs the app: that is done by hand on the phone.

`ios-spike.yml` now runs on demand only.

## Changes outside this folder

- `Cargo.toml`: `gpui` now comes from the Zed git repository at the pinned
  commit, and `gpui_platform` / `gpui_ios` were added. crates.io `gpui 0.2.2`
  has no iOS backend.
- `apps/desktop/Cargo.toml`: depends on `gpui_platform`.
- `apps/desktop/src/main.rs`: starts with `gpui_platform::application()`
  instead of `Application::new()`. Nothing else changed.
