# Validation

Choose the smallest proof that can validate the changed owner. Expand only when
the failure or risk requires it.

## Proof surfaces

Report these separately:

- source or document inspection
- focused unit test
- generic build
- simulator behavior
- physical-device install/readback
- physical-device runtime or touch behavior
- archive/export/upload/App Store state

A PASS on one surface does not imply another.

## Docs-only changes

```bash
git diff --check
test ! -e docs/agent_communication
test ! -e docs/handoff
test ! -e docs/workflow_operations/AGENT_HARNESS.md
test ! -e ios/Scripts/cpd_delegate.sh
test ! -e ios/Scripts/jammini_delegate.sh
```

Check every changed Markdown link and ensure `ACTION_ITEMS.md` contains only
unfinished work. No Xcode build is required for documentation-only changes.

## Version

```bash
cd ios
Scripts/validate_version.sh
```

The release note, `AppVersion.current`, `MARKETING_VERSION` and
`CURRENT_PROJECT_VERSION` must agree.

## Focused tests

Use an exact test target or selector. Preserve selector parentheses in reports.

```bash
cd ios
xcodebuild test \
  -project taption.xcodeproj \
  -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -only-testing:'TaptionTests/OwnerTests/testCase()' \
  -resultBundlePath Reports/Focused.xcresult \
  -quiet
```

Use `xcresulttool` or the repository result summarizer to prove total, passed,
failed and skipped counts. Console text alone is not an executed-count proof.

## Generic build

```bash
cd ios
xcodebuild -project taption.xcodeproj -scheme Taption \
  -destination 'generic/platform=iOS' build -quiet
```

Build success proves compilation/signing only.

## Connected iPad

Run physical-device work only when requested or when device behavior is part of
the acceptance criteria.

```bash
cd ios
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
```

Record:

- exact Git SHA and dirty state
- device ID/model/OS
- installed bundle version/build readback
- exact test selector and xcresult counts
- current-session log, screenshot or recording path
- visible behavior result

For trim, drag, pinch, keyboard, playback or performance work, retain a
recording or current app log that shows the requested behavior. Synthetic XCUI
and direct owner-finger proof are separate results.

Run headless physical XCUITest through
`Scripts/run_connected_ipad_taption_ui_tests.py`. The runner uses
`-collect-test-diagnostics never` so a completed run cannot block on
`devicectl diagnose` requesting a host `sudo` password. Collect a device
diagnostic archive separately only when its additional evidence is required.

### Absolute timeline synchronization contract

This contract applies without exception in normal mode and in edit mode with
either the software keyboard or an external keyboard:

- The complete center playhead—handle and full-height clip-to-subtitle
  tail—remains permanently fixed to one shared horizontal center X during
  playback and every timeline navigation, seek, scrub and drag interaction.
  Moving any part of it away from center is a failure.
- Playback and timeline navigation move the ruler, waveform, clip segments and
  subtitle segments together underneath the fixed playhead as one timeline
  from the same AVPlayer timebase and exact frame-to-X transform.
- Every touch-navigation-widget drag input updates the video preview, waveform,
  clip segments, subtitle segments and active subtitle editor to the same exact
  frame in the same interaction update. The subtitle and clip containing that
  frame are highlighted immediately. Waiting for touch release to synchronize
  any surface is a failure.
- This live drag behavior is the editor's non-negotiable default, not an
  optional detail level: the active subtitle-editor row, clip block, subtitle
  block and both containing-frame highlights must all change on every input
  frame. An optimization that freezes, defers, hides or release-only updates
  any one of those four surfaces is a functional regression regardless of its
  measured frame rate.
- At every playback time, every subtitle entering the visible main timeline
  keeps both its segment block and its internal text. A populated subtitle
  list, video burn-in/preview or global overview does not substitute for this
  proof. Any blank or textless main-track interval while a timed cue exists is
  a failure.

For timeline scrub performance, test every supported zoom-button step in both
directions. At every scale and in every interaction state, the green playhead
handle and its full-height tail must stay on one fixed center X while the ruler,
waveform, clip and subtitle content move monotonically underneath via one
frame-to-X transform. Direct timeline touch must change the exact current frame
and all synchronized surfaces in the same interaction update without changing
the playhead X, then commit the exact release frame. On a 120 Hz device,
input-to-visible movement p95 must be at most `8.333 ms`; report
display-interval drops separately instead of converting a p95 pass into a
zero-drop claim.

Measure the synchronous input route, next visible presentation, first actual
intermediate AVPlayer preview seek and release-frame decoder completion as four
separate intervals. The shipping path must still request the exact preview
frame during the gesture; a DEBUG seek bypass may distinguish a hypothesis but
cannot pass behavior. On finger-up, record the immediate exact
timeline/model-frame commit before awaiting long-GOP decoder completion, then
report decoder settle against its own gate. Harness-only lane teleports and
their SwiftUI cleanup must finish before the gesture probe is armed.

Long-form playback must also cross more than two initial viewport widths. Use
the physical `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide` project
as the current candidate and prove the absolute subtitle block/text contract
continues after repeated materialization-window refreshes.

## Current log diagnosis

Prefer the newest iCloud Taption log:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt*' \
  -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
```

If unavailable, copy the current app-container log. Correlate user action,
monotonic start/end events, duration and invocation count before changing code.

## Closeout

Before reporting completion:

1. Recheck `git status --short --branch`.
2. Run `git diff --check`.
3. Name the exact tests/build/device actions that ran.
4. State all unrun proof surfaces.
5. Confirm unrelated dirty files were preserved.
