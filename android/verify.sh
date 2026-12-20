#!/usr/bin/env bash
# The definition of done for the Android app: tokens, notices, lint, unit tests, release assemble.
#
# Device flows need a device and are not run here:
#   maestro --device <serial> test -e APP_ID=com.usesmileid.sample.android.debug android/maestro
#   maestro --device <serial> test -e APP_ID=com.usesmileid.sample.android       android/maestro
set -euo pipefail

cd "$(dirname "$0")"
REPO_ROOT="$(cd .. && pwd)"

# AGP 9 lint calls JDK 21 APIs; everything else builds on 17.
if [ -z "${JAVA_HOME:-}" ] || ! "${JAVA_HOME}/bin/java" -version 2>&1 | grep -qE '"(2[1-9]|[3-9][0-9])'; then
  echo "verify.sh needs JAVA_HOME pointing at a JDK 21 or newer (AGP 9 lint requires it)." >&2
  echo "Current JAVA_HOME: ${JAVA_HOME:-<unset>}" >&2
  exit 1
fi

echo "==> design tokens are current"
# SMILE_DESIGN_SYSTEM points --check at a checkout outside the default skill paths, which is how CI
# supplies its own. SMILE_TOKENS_OPTIONAL downgrades a missing one to a loud skip, for fork PRs that
# get no secret — never set it locally, or vendored tokens drift from their source unnoticed.
if [ -n "${SMILE_TOKENS_OPTIONAL:-}" ] && [ -z "${SMILE_DESIGN_SYSTEM:-}" ]; then
  echo "    SKIPPED — no design system available, so the vendored token output is unverified."
else
  TOKEN_ARGS=(--all --check)
  if [ -n "${SMILE_DESIGN_SYSTEM:-}" ]; then
    TOKEN_ARGS+=(--design-system "$SMILE_DESIGN_SYSTEM")
  fi
  python3 "$REPO_ROOT/scripts/sync_design_tokens.py" "${TOKEN_ARGS[@]}"
fi

echo "==> third-party notices are current"
# Committed into sample-ui's assets, so a dependency change nobody regenerated fails here.
python3 "$REPO_ROOT/scripts/test_generate_licenses.py" >/dev/null
python3 "$REPO_ROOT/scripts/test_play_publish.py" >/dev/null
python3 "$REPO_ROOT/scripts/test_appgallery_publish.py" >/dev/null
python3 "$REPO_ROOT/scripts/appgallery_publish.py" check-notes "$REPO_ROOT/android/appgallery/whatsnew-en-US"
python3 "$REPO_ROOT/scripts/test_app_size.py" >/dev/null
python3 "$REPO_ROOT/scripts/test_release_pins.py" >/dev/null
python3 "$REPO_ROOT/scripts/test_select_android_flows.py" >/dev/null
./gradlew :app:checkLicenses :app:checkAppgalleryLicenses

echo "==> the snapshots repository serves only Smile ID"
# A public app must never resolve another publisher's snapshot.
python3 "$REPO_ROOT/scripts/check_snapshot_repositories.py"
python3 "$REPO_ROOT/scripts/test_check_snapshot_repositories.py" >/dev/null

echo "==> the navigation graph is sound, and every script test runs"
python3 "$REPO_ROOT/scripts/test_njia_graph.py" >/dev/null
python3 "$REPO_ROOT/scripts/test_every_script_test_runs.py" >/dev/null

echo "==> strings are current"
# Generated from spec/l10n/; a hand edit fails here.
python3 "$REPO_ROOT/scripts/sync_l10n.py" --check --platform android
python3 "$REPO_ROOT/scripts/test_sync_l10n.py" >/dev/null

echo "==> icons are current"
# Generated from design/icons/ like the iOS shapes are; a hand-edited drawable fails here.
python3 "$REPO_ROOT/scripts/generate_android_icons.py" --check

echo "==> lint"
./gradlew lint

echo "==> unit tests (includes the spec validation and the font-scale predicates)"
./gradlew test

echo "==> goldens, light and dark"
./gradlew verifyRoborazziDebug

echo "==> debug-only libraries stay out of release"
# LeakCanary and Chucker are debugImplementation; a release classpath that names either would ship it.
# A plain assignment, so set -e stops on a Gradle failure instead of reading its silence as "absent".
for variant in playRelease appgalleryRelease; do
  classpath="$(./gradlew -q :app:dependencies --configuration "${variant}RuntimeClasspath")"
  if ! grep -q "${variant}RuntimeClasspath" <<<"$classpath"; then
    echo "verify.sh: Gradle printed no ${variant} runtime classpath to check." >&2
    exit 1
  fi
  if grep -E "com\.squareup\.leakcanary|com\.github\.chuckerteam" <<<"$classpath"; then
    echo "verify.sh: a debug-only library is on the ${variant} runtime classpath." >&2
    exit 1
  fi
done

echo "==> release assemble (minified, resource-shrunk, no app-side keep rules)"
./gradlew assembleRelease

echo "OK"
