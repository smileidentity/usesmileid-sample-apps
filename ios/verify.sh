#!/usr/bin/env bash
# The definition of done for the iOS app: tokens, format, unit tests, UI tests, release build.
#
#   ios/verify.sh                  everything, which is what a developer runs and what "green" means
#   ios/verify.sh checks           everything except the navigation UI suite
#   ios/verify.sh ui <ClassName>   only that UI class
#   ios/verify.sh archive          the distributable archive and its IPA — not part of `all`
#
# The phases exist because the UI suite is most of the lane and CI can give each class its own
# runner. They are modes of this script rather than steps repeated in YAML, so the contract still
# lives in one place; `.github/workflows/ios.yml` names the classes and a test asserts that list is
# complete.
#
# `archive` is out of `all` because it needs a signing identity a fresh clone does not have, and
# because it is the only phase that leaves a publishable artefact. See
# docs/releasing.md.
set -euo pipefail

cd "$(dirname "$0")"
REPO_ROOT="$(cd .. && pwd)"

PHASE="${1:-all}"
UI_CLASS="${2:-}"
case "$PHASE" in
  all | checks | archive) ;;
  ui)
    if [ -z "$UI_CLASS" ]; then
      echo "verify.sh ui needs a test class name" >&2
      exit 2
    fi
    ;;
  *)
    echo "verify.sh: unknown phase '$PHASE' — expected all, checks, ui <ClassName> or archive" >&2
    exit 2
    ;;
esac

runs() {
  [ "$PHASE" = all ] || [ "$PHASE" = "$1" ]
}

SCHEME="${SCHEME:-UseSmileIDSample}"
DESTINATION="${DESTINATION:-platform=iOS Simulator,name=iPhone 17 Pro}"
RESULT_BUNDLE="${RESULT_BUNDLE:-build/uitest.xcresult}"

# Refused, not skipped: the resets below are simctl and would no-op in silence on a device.
# `archive` is exempt because it builds for generic/platform=iOS and runs nothing.
if [ "$PHASE" != archive ]; then
  case "$DESTINATION" in
    *"iOS Simulator"*) ;;
    *)
      echo "verify.sh runs on a simulator; '$DESTINATION' is not one." >&2
      echo "Device flows run through ios/App/UITests on a device; see docs/testing.md §4." >&2
      exit 2
      ;;
  esac
fi

# Runs a command in its own process group and interrupts the group after the given seconds, exiting 124; xcodebuild finishes its result bundle on INT.
TIME_LIMIT='use POSIX ":sys_wait_h"; my $t = shift; my $pid = fork() // die "fork: $!"; if (!$pid) { setpgrp(0, 0); open STDIN, "<", "/dev/null"; exec @ARGV or exit 127 }
sub stop { kill "INT", -$pid; for (1 .. 60) { last if waitpid($pid, WNOHANG) > 0; sleep 1 } kill "KILL", -$pid }
for my $s (qw(INT TERM HUP)) { $SIG{$s} = sub { stop(); $SIG{$s} = "DEFAULT"; kill $s, $$ } } $SIG{ALRM} = sub { stop(); exit 124 };
$SIG{TSTP} = sub { kill "STOP", -$pid; kill "STOP", $$ }; $SIG{CONT} = sub { kill "CONT", -$pid };
alarm $t; waitpid($pid, 0); exit($? & 127 ? 128 + ($? & 127) : $? >> 8)'

# Runs a command under its own limit (0 for none), capped by what is left of VERIFY_DEADLINE_SECONDS when that is set.
within() {
  local limit="$1" left
  shift
  if [ -n "${VERIFY_DEADLINE_SECONDS:-}" ]; then
    left=$((VERIFY_DEADLINE_SECONDS - SECONDS))
    [ "$left" -gt 0 ] || { echo "verify.sh: out of time before: $*" >&2; return 124; }
    if [ "$limit" = 0 ] || [ "$limit" -gt "$left" ]; then limit="$left"; fi
  fi
  if [ "$limit" = 0 ]; then "$@"; return; fi
  perl -e "$TIME_LIMIT" "$limit" "$@"
}

# Runs a build or test step under the shared deadline and names the step when the deadline stops it.
limited() {
  local label="$1" status=0
  shift
  within 0 "$@" || status=$?
  [ "$status" != 124 ] || echo "verify.sh: $label stopped at the deadline" >&2
  return "$status"
}

# Resolves Swift packages with a time limit and one retry, so a stalled download fails here, with its log, instead of hanging the job.
resolve_packages() {
  local attempt status
  for attempt in 1 2; do
    status=0
    within "${PACKAGE_ATTEMPT_SECONDS:-600}" "$@" || status=$?
    [ "$status" != 0 ] || return 0
    [ "$status" -le 128 ] || return "$status"
    echo "verify.sh: package resolution attempt $attempt failed or ran out of time: $*" >&2
  done
  echo "verify.sh: the Swift packages did not resolve in two attempts" >&2
  return 1
}

# Not gated by phase: every phase that builds needs the project, and the generated one is not
# committed. Gating it as a "check" left the ui jobs with no project at all.
echo "==> project (generated from App/project.yml, so the pbxproj is never hand-edited)"
(cd App && xcodegen generate)

if runs checks; then
  echo "==> design tokens are current"
  # SMILE_TOKENS_OPTIONAL downgrades a missing design system to a skip, for fork PRs that get no
  # secret — never set it locally, or vendored tokens drift from their source unnoticed.
  if [ -n "${SMILE_TOKENS_OPTIONAL:-}" ] && [ -z "${SMILE_DESIGN_SYSTEM:-}" ]; then
    echo "    SKIPPED — no design system available, so the vendored token output is unverified."
  else
    TOKEN_ARGS=(--all --check)
    if [ -n "${SMILE_DESIGN_SYSTEM:-}" ]; then
      TOKEN_ARGS+=(--design-system "$SMILE_DESIGN_SYSTEM")
    fi
    python3 "$REPO_ROOT/scripts/sync_design_tokens.py" "${TOKEN_ARGS[@]}"
  fi
fi

if runs checks; then
  echo "==> strings are current"
  # Generated from spec/l10n/; a hand edit fails here.
  python3 "$REPO_ROOT/scripts/sync_l10n.py" --check --platform ios
  python3 "$REPO_ROOT/scripts/test_sync_l10n.py" >/dev/null
  python3 "$REPO_ROOT/scripts/test_every_script_test_runs.py" >/dev/null

  echo "==> icons are current"
  # Generated from design/icons/, which lives in this repo rather than the design system, so this
  # needs no secret and always runs.
  python3 "$REPO_ROOT/scripts/generate_ios_icons.py" --check
  # The launcher mark too; a hand export once shipped without the platform badge.
  python3 "$REPO_ROOT/scripts/generate_app_icon.py" --check
fi

if runs checks; then
  echo "==> the listing App Store Connect receives"
  # Files only, so it needs no simulator and the archive phase can run the same check in seconds.
  python3 "$REPO_ROOT/scripts/check_store_listing.py" --check
fi

if runs checks; then
  echo "==> packages"
  resolve_packages xcodebuild -resolvePackageDependencies -project App/UseSmileIDSample.xcodeproj -scheme "$SCHEME"
  resolve_packages swift package resolve --package-path SampleUI
  (cd SampleUI && resolve_packages xcodebuild -resolvePackageDependencies -scheme SampleUI)

  echo "==> third-party notices are current"
  # Apache-2.0 §4 asks the notice to travel with the distribution, so the app ships the list rather
  # than linking it. Walked from the products the app links, which needs the graph resolved first.
  python3 "$REPO_ROOT/scripts/test_generate_ios_licenses.py" >/dev/null
  python3 "$REPO_ROOT/scripts/test_asc_publish.py" >/dev/null
  python3 "$REPO_ROOT/scripts/generate_ios_licenses.py" \
    --out SampleUI/Sources/SampleUI/Resources/licenses.json --check
fi

if runs checks; then
  echo "==> format"
  swiftformat --lint .
fi

if ! runs checks; then
  echo "==> packages"
  resolve_packages xcodebuild -resolvePackageDependencies -project App/UseSmileIDSample.xcodeproj -scheme "$SCHEME"
fi

# Booted for a ui-phase run only, under the deadline: cold, it flakes the timing-sensitive tests, and booted before the checks too it left them out of time on a 3-vCPU runner. An id= destination keeps same-named simulators apart.
DEVICE_ID="$(printf ',%s' "$DESTINATION" | sed -n 's/.*,id=\([^,]*\).*/\1/p')"
DEVICE_NAME="$(printf ',%s' "$DESTINATION" | sed -n 's/.*,name=\([^,]*\).*/\1/p')"
DEVICE_OS="$(printf ',%s' "$DESTINATION" | sed -n 's/.*,OS=\([^,]*\).*/\1/p')"
if [ -z "$DEVICE_ID" ] && [ -n "$DEVICE_NAME" ] && [ "$PHASE" != archive ]; then
  # The one available simulator with this name and runtime, so the boot and resets reach the device the tests use.
  status=0
  DEVICES="$(within "${BOOT_SECONDS:-600}" xcrun simctl list devices available -j)" || status=$?
  [ "$status" != 124 ] || { echo "verify.sh: the simulator service did not list its devices in time" >&2; exit 1; }
  [ "$status" -le 128 ] || exit "$status"
  DEVICE_ID="$(printf '%s' "$DEVICES" | python3 -I -c 'import json, sys
name, os_ = sys.argv[1:]
match = [d["udid"] for runtime, devices in json.load(sys.stdin)["devices"].items()
         if not os_ or runtime.endswith("iOS-" + os_.replace(".", "-")) for d in devices if d["name"] == name]
print(match[0] if len(match) == 1 else "")' "$DEVICE_NAME" "$DEVICE_OS" 2>/dev/null)" || DEVICE_ID=""
  if [ -n "$DEVICE_ID" ]; then
    DESTINATION="platform=iOS Simulator,id=$DEVICE_ID"
  else
    echo "verify.sh: not exactly one available '$DEVICE_NAME'${DEVICE_OS:+ on iOS $DEVICE_OS}; going by name" >&2
  fi
fi
DEVICE="${DEVICE_ID:-$DEVICE_NAME}"
if [ "$PHASE" = ui ] && [ -n "$DEVICE" ]; then
  status=0
  within "${BOOT_SECONDS:-600}" xcrun simctl bootstatus "$DEVICE" -b || status=$?
  [ "$status" != 124 ] || { echo "verify.sh: the simulator $DEVICE did not boot in time" >&2; exit 1; }
  [ "$status" -le 128 ] || exit "$status"
fi

if runs checks; then
  echo "==> library unit tests (includes the library's half of the spec validation)"
  (cd SampleUI && limited "the library unit tests" xcodebuild test -scheme SampleUI -destination "$DESTINATION" -only-testing:SampleUITests -quiet)
fi

if runs checks; then
  echo "==> goldens, light and dark"
  # Baselines are pixel comparisons, so they are only meaningful on the simulator they were recorded
  # on — DESTINATION is pinned to the same iPhone 17 Pro the SDK repo's snapshot gate uses.
  # Re-record an intentional change with TEST_RUNNER_SNAPSHOT_TESTING_RECORD=all (xcodebuild forwards only
  # TEST_RUNNER_ variables; the bare name records nothing) and commit what it writes.
  # A failed snapshot is written here, so CI can publish the runner's rendering as the new baseline.
  (cd SampleUI && TEST_RUNNER_SNAPSHOT_ARTIFACTS="$PWD/../build/snapshot-artifacts" \
    limited "the goldens" xcodebuild test -scheme SampleUI -destination "$DESTINATION" -only-testing:SampleUIGoldenTests -quiet)
fi

if runs checks; then
  echo "==> shell unit tests (includes the route table's spec validation)"
  limited "the shell unit tests" xcodebuild test \
    -project App/UseSmileIDSample.xcodeproj \
    -scheme "$SCHEME" \
    -destination "$DESTINATION" \
    -quiet
fi

if runs ui; then
  echo "==> navigation UI tests (the only ones that drive the real shell)"
  # Deep links and the nav bar are only provable against a running app: the resolver is unit-tested,
  # delivery is not. Every later screen asserts its route here rather than adding a harness.
  #
  # A build under the pre-rename bundle id declares the same URL scheme, so on a long-lived simulator
  # it takes the deep links and every test reds as though routing were broken. CI never sees it.
  xcrun simctl uninstall "${DEVICE_ID:-booted}" com.usesmileid.sampleapps.ios >/dev/null 2>&1 || true
  # And the app's own store, because the suite addresses rows by position: `seedJobs` re-adds a row an
  # earlier test removed with a freshly computed date, so a store surviving an earlier session makes
  # the processing row the newest and inverts two verifications tests. CI never sees this one either,
  # its simulator being fresh — so locally the run has to start from one too. It takes the persisted
  # settings with it, the container holding both; each launch seeds the switches regardless.
  xcrun simctl uninstall "${DEVICE_ID:-booted}" com.usesmileid.sample.ios >/dev/null 2>&1 || true
  # A UI-test failure is a picture, not a message: without the bundle a red CI run cannot be read.
  # One bundle per class, or four jobs writing one path would overwrite each other's evidence.
  # Expanded with the `+` guard because macOS ships bash 3.2, where an empty array under `set -u` is
  # an unbound variable — which is the no-class run, the one a developer types.
  UI_ARGS=()
  BUNDLE="$RESULT_BUNDLE"
  if [ -n "$UI_CLASS" ]; then
    UI_ARGS+=(-only-testing:"UseSmileIDSampleUITests/$UI_CLASS")
    BUNDLE="${RESULT_BUNDLE%.xcresult}-$UI_CLASS.xcresult"
  fi
  rm -rf "$BUNDLE"
  limited "the UI tests" xcodebuild test \
    -project App/UseSmileIDSample.xcodeproj \
    -scheme UseSmileIDSampleUITests \
    -destination "$DESTINATION" \
    -resultBundlePath "$BUNDLE" \
    ${UI_ARGS[@]+"${UI_ARGS[@]}"} \
    -quiet
fi

if runs checks; then
  echo "==> release build (the configuration consumption defects actually surface in)"
  limited "the release build" xcodebuild build \
    -project App/UseSmileIDSample.xcodeproj \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "$DESTINATION" \
    -quiet
fi

if runs checks; then
  echo "==> release probes gate, and the App Review claim that needs no credential"
  # The argument exists only for release runs, so a debug pass proves nothing about it. The third test
  # is the compliance one: "all functionality is available without special access" is only true while
  # Simulate survives release, and a checklist line would rot where an assertion does not.
  rm -rf build/uitest-release-probes.xcresult
  limited "the release UI probes" xcodebuild test \
    -project App/UseSmileIDSample.xcodeproj \
    -scheme UseSmileIDSampleUITests \
    -configuration Release \
    -destination "$DESTINATION" \
    -resultBundlePath build/uitest-release-probes.xcresult \
    -only-testing:UseSmileIDSampleUITests/UseSmileIDSampleLaunchArgumentUITests/testWithoutTheArgumentTheCardFollowsTheBuild \
    -only-testing:UseSmileIDSampleUITests/UseSmileIDSampleLaunchArgumentUITests/testWithTheArgumentTheCardShowsOnAnyBuild \
    -only-testing:UseSmileIDSampleUITests/UseSmileIDSampleNavigationUITests/testSimulateLinksASessionAndTheProductsStripCountsItDown \
    TEST_RUNNER_USESMILEID_SAMPLE_CONFIGURATION=Release \
    -quiet
fi

# Deliberately not `runs archive`: that is true under `all`, and the bare script — the definition
# of done — would then demand a signing identity a fresh clone does not have.
if [ "$PHASE" = archive ]; then
  echo "==> the listing App Store Connect receives"
  python3 "$REPO_ROOT/scripts/check_store_listing.py" --check

  echo "==> archive (Release, generic device, for App Store distribution)"
  # Both refusals are here rather than in a workflow step, so a hand-built archive is held to the
  # same rule as a CI one. A build number App Store Connect has already seen for this marketing
  # version is rejected at upload, which is late and wastes an integer.
  # A lane with no credentials can still prove the shipped configuration builds and declares what
  # an upload is rejected for; only a real upload needs an identity.
  SIGNING_ARGS=()
  AUTH=()
  if [ -n "${ARCHIVE_UNSIGNED:-}" ]; then
    SIGNING_ARGS=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="")
    DEVELOPMENT_TEAM="${DEVELOPMENT_TEAM:-}"
    if [ -z "${EXPORT_ARCHIVE_ONLY:-}" ]; then
      echo "ARCHIVE_UNSIGNED produces nothing exportable; set EXPORT_ARCHIVE_ONLY=1" >&2
      exit 2
    fi
  else
    : "${DEVELOPMENT_TEAM:?archive needs DEVELOPMENT_TEAM — it is never committed, see docs/releasing.md}"
    # A runner has no Xcode account, so the key signs the archive too; a workflow env: `~` is literal, so derive the path (§3).
    if [ -n "${APP_STORE_CONNECT_KEY_ID:-}" ]; then
      KEY_PATH="${APP_STORE_CONNECT_KEY_PATH:-$HOME/.appstoreconnect/private_keys/AuthKey_$APP_STORE_CONNECT_KEY_ID.p8}"
      [ -f "$KEY_PATH" ] || { echo "no App Store Connect key at $KEY_PATH" >&2; exit 2; }
      AUTH=(
        -authenticationKeyPath "$KEY_PATH"
        -authenticationKeyID "$APP_STORE_CONNECT_KEY_ID"
        -authenticationKeyIssuerID "${APP_STORE_CONNECT_ISSUER_ID:?an API key needs its issuer id}"
      )
    fi
  fi
  case "${BUILD_NUMBER:-}" in
    "" | *[!0-9]*)
      echo "archive needs a positive integer BUILD_NUMBER; the workflows pass git rev-list --count HEAD" >&2
      exit 2
      ;;
  esac
  [ "$BUILD_NUMBER" -gt 0 ] || { echo "BUILD_NUMBER must be positive" >&2; exit 2; }

  # v11's scheme, so every Smile ID sample versions the same way: <yyyyMMdd>.<SDK version without
  # dots>.<build>. The third component is the build number rather than v11's hashed git ref, so two
  # archives on one day still order — an App Store version must exceed the one before it.
  if [ -z "${MARKETING_VERSION:-}" ]; then
    SDK_VERSION="$(sed -nE 's/^ *exactVersion: *([0-9.]+).*/\1/p' App/project.yml | head -1 | tr -d .)"
    [ -n "$SDK_VERSION" ] || { echo "archive could not read the SDK's exactVersion from App/project.yml" >&2; exit 2; }
    MARKETING_VERSION="$(date -u +%Y%m%d).${SDK_VERSION}.${BUILD_NUMBER}"
  fi
  # Anchored, not a glob: `[0-9]*.[0-9]*` matched `1.0; anything` and refused the bare `1`.
  if ! printf '%s' "$MARKETING_VERSION" | grep -Eq '^[0-9]+(\.[0-9]+){0,2}$'; then
    echo "MARKETING_VERSION '$MARKETING_VERSION' is not one to three dot-separated numbers" >&2
    exit 2
  fi
  echo "    version $MARKETING_VERSION, build $BUILD_NUMBER"
  VERSION_ARGS=(MARKETING_VERSION="$MARKETING_VERSION")

  ARCHIVE="${ARCHIVE_PATH:-build/UseSmileIDSample.xcarchive}"
  EXPORT_DIR="${EXPORT_PATH:-build/export}"
  rm -rf "$ARCHIVE" "$EXPORT_DIR"

  # The identity is the target's own Release setting, never an argument: a command-line one is
  # global and reaches SampleUI's resource bundle, which has no team and fails the whole archive.
  xcodebuild archive \
    -project App/UseSmileIDSample.xcodeproj \
    -scheme "$SCHEME" \
    -configuration Release \
    -destination "generic/platform=iOS" \
    -archivePath "$ARCHIVE" \
    -allowProvisioningUpdates \
    ${AUTH[@]+"${AUTH[@]}"} \
    DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM" \
    CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
    "${VERSION_ARGS[@]}" \
    ${SIGNING_ARGS[@]+"${SIGNING_ARGS[@]}"} \
    -quiet

  if [ -n "${EXPORT_ARCHIVE_ONLY:-}" ]; then
    # For a lane holding no distribution key: the archive is the whole of what it can prove.
    echo "==> export skipped (EXPORT_ARCHIVE_ONLY)"
    echo "OK"
    exit 0
  fi

  echo "==> export (IPA, or the upload when EXPORT_DESTINATION=upload)"
  # The committed plist carries no team, so the copy that does is built here and dies with the run.
  WORK="$(mktemp -d)"
  trap 'rm -rf "$WORK"' EXIT
  OPTIONS="$WORK/ExportOptions.plist"
  cp store/ExportOptions.plist "$OPTIONS"
  plutil -replace teamID -string "$DEVELOPMENT_TEAM" "$OPTIONS"
  plutil -replace destination -string "${EXPORT_DESTINATION:-export}" "$OPTIONS"

  xcodebuild -exportArchive \
    -archivePath "$ARCHIVE" \
    -exportOptionsPlist "$OPTIONS" \
    -exportPath "$EXPORT_DIR" \
    -allowProvisioningUpdates \
    ${AUTH[@]+"${AUTH[@]}"}
fi

echo "OK"
