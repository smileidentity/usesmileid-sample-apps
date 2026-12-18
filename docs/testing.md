---
description: How the sample apps are tested, and how to test your own Smile ID integration the same way — spec tests, goldens, layout predicates and device flows that assert on ids, never on screenshots.
---

# Testing

The pass/fail path never depends on a person or a model reading a screenshot. Every committed test is
deterministic, and it asserts on something the code exposes: a spec entry, a golden image, a layout
measurement, or an accessibility id. This page lists the layers, cheapest first, with what each one
catches.

## Prerequisites

Each platform's `verify.sh` runs everything below except the device flows:

```bash
android/verify.sh     # lint, unit tests, spec validation, goldens, minified release assemble
ios/verify.sh         # swiftformat lint, tests, release build
flutter/verify.sh     # format, analyze, test, release build
expo/verify.sh        # eslint, tsc --noEmit, test, release build
```

CI runs the same scripts on every pull request, so the local check and the gate cannot drift apart.

## 1. Spec tests: four apps, one contract

Each app has unit tests asserting that its scenarios, launch arguments, routes, result-card fields and
test ids match `spec/` exactly. They are the cheapest tests in the repository, and they are what keeps
four apps aligned.

Assert set equality **in both directions**: nothing undeclared, and nothing declared but missing. A
one-directional check cannot fail on an omission, which is how a declared id attached to no widget once
stayed green.

## 2. Goldens, in light and dark

Every screen state in `spec/screens.json` is recorded as a golden image in both light and dark, and a
test fails when a state has neither a golden nor a recorded reason for exemption.

| Platform | Tool |
|---|---|
| Android | Roborazzi |
| iOS | swift-snapshot-testing |
| Flutter | `matchesGoldenFile` |
| Expo | Skia-rendered pixel goldens under Jest |

**Record Flutter and Expo baselines on CI, never on a laptop.** Both are rasterised by the host, so a
baseline recorded on a Mac fails on the Linux runner, and glyph edges even differ between macOS versions.
Let the lane fail, then take the recorded images from its `flutter-goldens-recorded` or
`expo-goldens-recorded` artifact.

**Check that two states' baselines are not byte-identical.** Two identical images usually mean the
fixture never reached the state it names.

## 3. Structural predicates: checks that need no design reference

- **Text scale.** No clipping or ellipsis at the largest font scale and the narrowest width, measured
  on each layout. The predicate must be able to fail: a check that excludes the paragraphs able to
  report truncation passes forever.
- **Contrast.** Ink on every fill is chosen by WCAG relative luminance, and tested.
- **Status bars, in both presentations.** The SDK flow is presented both modally and pushed, and the
  status-bar result can differ between the two, so each is asserted.
- **Ids are attached.** Every declared `sample_*` id appears in source somewhere other than its
  declaration, across both the shell and `sample-ui`, because a sheet's id comes from the host that
  presents it.
- **Semantics.** A container must not absorb its children's accessibility nodes. An app bar that
  merges its back control and title into one node reads as one button to a screen reader, and no
  golden can see it.

## 4. Device flows: assert on ids

| Platform | Runner | Where |
|---|---|---|
| Android | Maestro, on a device or emulator | `android/maestro/` |
| iOS | XCUITest | `ios/App/UITests/` |
| Flutter | Maestro, on an emulator in CI | `flutter/maestro/` |
| Expo | Maestro, on an emulator in CI | `expo/maestro/` |

In CI the iOS UI tests run on a 6-vCPU Blacksmith Mac, because the free runner's 3 vCPUs stall under
the iOS 27 simulator. A fork pull request runs them on the free runner as jobs marked "(advisory)": they
may show red but don't fail the workflow, and the change's UI tests first gate on Blacksmith after merge.

The rules every flow follows:

- **Assert on `si_*` (SDK) and `sample_*` (app) accessibility ids, and on the result card**, never on
  screenshots or coordinates.
- **Open every flow the same way**: launch, then the product list, then the SDK mounting. A packaging
  failure then fails conclusively at the start, not as a confusing timeout later.
- **Exactly one terminal result.** After any cancel or denial, including rapid re-entry, the result
  card must report exactly one result.
- **Stop at the capture screen.** Completing a capture needs frames injected into the camera, which is
  deliberately not part of this repository.
- **Start from a clean install when comparing branches.** Re-running a flow does not clear stored
  state, so a stale store can fake a pass.
- **Warm up first.** The first cold start after installing a release build can exceed the default
  assertion timeout.
- **Check the package under test.** Other Smile ID samples implement the same ids, so a leftover app in
  the foreground can satisfy an assertion meant for this one.

The token states (linked, counting down, expired) are reached through **Simulate a successful scan**,
which mints a synthetic token. No flow needs a real token.

**The ID form's lists come from a fixture.** Every flow passes the `catalogue=fixture` launch argument,
so the lists come from `spec/catalogue-fixture.json` and no flow goes red because of the network or an
API release. The fixture carries a partner configuration too, which Enhanced Document Verification reads
under `catalogue=fixture` and on any simulated session, because the server refuses an unsigned token.
It enables fewer countries than the catalogue offers, so each document-options flow can assert that
Enhanced Document Verification leaves out a country that Document Verification offers.
`catalogue=unreachable` fails every list at once, which is how a flow reaches the error state and its
Retry. The fixture holds about a dozen rows chosen for the UI's cases; it changes when the
UI gains a case, never because the API changed. Android and iOS bundle it straight from `spec/`. Flutter's
asset list and Metro cannot reach outside their app, so each ships a copy, as it does of `spec/njia-graph.json`,
and `scripts/sync_spec_assets.py --check` fails `verify.sh` if a copy drifts.

**Capture as matches the document by default.** Each platform's document-options flow asserts that Match
document is the checked row of the Capture as sheet, that the Green Book row and a passport row each read
"… preset · matches document" on the trigger, and that the Green Book preset, chosen explicitly, is what
the SDK's instructions then name. Which document shapes the SDK refuses is proven by unit tests instead:
Match document on every fixture row of both document products goes through the SDK's job-type rules on
iOS, Flutter and Expo. The Android SDK pinned here ships those rules minified, outside its public API, so
Android asserts the sample's own rule: Match never resolves to the Green Book on Enhanced Document
Verification.

**What the capture options send is checked by hand.** The public flows stop at the capture screen, so
they never see a submission. On an Android debug build a probe on the SDK's public interceptor hook logs
`auto_capture_enabled`, `capture_both_sides`, `allow_skip_back` and `allow_gallery_upload` from the submission metadata,
and nothing else, under the `UseSmileIDSampleWire` tag: capture a real document on sandbox and read
`adb logcat -s UseSmileIDSampleWire`, or open Settings → Network logs. On iOS the request shows in Loupe: open Settings → Network logs, or shake the device. Release logs no traffic. A
release run checks what the screen does instead: under `manual` the shutter shows at once, under the
default after 10 seconds, and under `auto` not while the scan runs. Every mode shows it once a scan times out.

## 5. The release build is where consumption defects show

Every platform builds a minified, resource-shrunk release in `verify.sh`, and the device flows also run
against release. A defect in the published SDK artefact — a missing resource, a stripped entry point,
a missing native library for one ABI — appears there and nowhere else. The planned next step, a lane
that resolves the published SDK and drives a journey on it, is in the [backlog](plan/backlog.md).

## Verify your integration

- [ ] Your spec or contract tests assert set equality in both directions.
- [ ] Goldens cover light and dark, and are recorded on the machine that verifies them.
- [ ] Your device flows assert on `si_*` ids and your own ids, never on coordinates.
- [ ] You run your flows against a release build.

## Common issues

| Symptom | Cause | Fix |
|---|---|---|
| A Flutter or Expo golden fails on CI but passes locally | The baseline was recorded on a Mac | Take the baseline from the CI artifact |
| A declared test id is missing on device, while every test is green | The spec test checked one direction only | Assert both directions, and that each id is attached |
| Two state goldens are identical | The fixture never reached the second state | Assert the pair differs |
| A device flow passes on the wrong app | A sibling sample was in the foreground | Assert the package first |
| The first assertion times out on a release build | Cold start after install is slow | Add a warm-start step |
| A flow is green on one branch and red on another, with no code change | Stored state from an earlier run | Uninstall and reinstall per branch |

## Next step

[`docs/architecture.md`](architecture.md) explains the rules these tests hold the apps to.
