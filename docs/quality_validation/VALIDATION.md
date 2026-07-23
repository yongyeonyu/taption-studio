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

For timeline scrub performance, test every supported zoom-button step in both
directions. Each scale must prove that direct touch changes the visible
playhead X monotonically, commits the exact release frame and does not fall
back to fixed-center content translation. On a 120 Hz device, input-to-visible
playhead p95 must be at most `8.333 ms`; report display-interval drops
separately instead of converting a p95 pass into a zero-drop claim. Run
AVPlayer playback separately and prove that its playhead still advances.

## Current log diagnosis

Prefer the newest iCloud Taption log:

```bash
find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt' \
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
