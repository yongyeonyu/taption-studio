# DEVTRI1129 — remaining action items and debugging pass (2026-11-29)

Owner request: run every remaining action item and debugging item, and apply
commercial-quality improvements.

## Done

### Four known simulator failures (all stale tests, no product change)

| Test | Cause | Change |
|---|---|---|
| `HelpContentTests/helpPrivacyPolicyContainsCanonicalOwnerAndRetentionFields()` | Problem report moved from Mail to PostHog/Share File (`BGXPOS1126`); the test still looked for "mail composer closes" | Expects "share sheet closes" / "공유 시트가 닫히면" |
| `TaptionVideoOutputKitBoundaryTests/dependencyDirectionAndXcodeLinkageAreExplicit()` | The package gained `BokkiEncoderCore` (`33e84560c`); the test pinned the one-line dependency list | Expects both dependencies |
| `ContentViewModelTests/whisperMenuDownloadButtonUsesCompleteLocalCacheWithoutNetworkTask()` | Small is pinned since BUG-008; a synthetic directory is a drifted copy and is correctly not reused | Uses Large (no pinned manifest) |
| `ContentViewModelTests/mediumDownloadButtonUsesCompleteLocalCacheBeforeRuntimeGate()` | Same, Medium is pinned | Replaced by `mediumDownloadButtonDoesNotReuseADriftedPinnedDirectory()` |

Evidence: `ios/Reports/REVFIX1128/run33base.xcresult`, 1180 tests in 28
suites passed (ContentViewModelTests, HelpContentTests,
TaptionVideoOutputKitBoundaryTests); the four selectors appear as passed.

### Four device UI tests with no recorded pass (triage, open)

`device1/` (iPad Pro, Taption Tests host, fixture 5400 frames): 4 executed,
4 failed, same as WIREDQ1128 run 8.

- Playback itself works: in
  `testPhysicalDevicePlaybackAndTrackpadMovePlayheadInRealTime` the label
  went 00:00 → 00:01 after Play. The failing step is the trackpad drag after
  the pause.
- Three of the four fail on the same step: a synthesized one-finger drag on
  `trackpad.timeline` (0.20 → 0.82 of its width) leaves the playhead label
  unchanged.
- `device2/` (trackpad-only test + app log): the touch reached the app
  (`video_stage_drag_claimed`, begin 273,823.5, `outside_stage`, forwarded),
  but the log has no `timeline_drag_preview_updated` or any scrub event.
  The trackpad produced no frame for that drag.
- Not decided: synthesized touch not accepted by the trackpad recognizer,
  a rightward drag at frame 0 clamping at 0 (the test starts at frame 0 with
  fit-to-view zoom), or a product defect. Next measurement: start the drag
  from a mid-timeline frame and read the "F n / m" label.
- `testPhysicalDeviceSystemKeyboardHideExitsSubtitleEditingOnce`: keyboard
  focus is on `field.edit_mode_overlay_text.1`, the test looks for a subtitle
  field. Likely a stale test after the edit-mode overlay; unproved.

## Commercial-quality candidates (not applied)

- Legacy name in user-visible text: `inventory_app_brand.py --check` reports
  27. Real ones are the diagnostics export names the user sees in Files and
  the share sheet (`TaptionLogs` folder, `TaptionLogs-*.txt`,
  `TaptionSupport-`, `TaptionFinalCutExport-`) and two Settings sentences
  that name that folder. Renaming touches about 50 references (cleanup by
  prefix, device scripts, tests) and existing iCloud folders; owner choice.
  The rest are wire identifiers or the internal Test Console.

## Remaining gates

- WAVJMP1129: iPad pair passed in round 4 (`ios/Reports/WAVJMP1129/result.md`); owner hand check open.
- Trackpad drag triage measurement above.
- Commit on request.

## Trackpad drag triage, 2026-12-01 (source reading)

- The trackpad uses natural scrolling:
  `TouchWidgetTrackpadPanPolicy.viewportTranslation` returns `-translationX`,
  so a rightward finger moves the playhead earlier.
- `testPhysicalDeviceTrackpadDragKeepsMovedFrameAfterRelease` drags
  rightward (0.20 -> 0.82) from the staged start frame, so the playhead
  clamps at frame 0 and the label cannot change. Every passing trackpad test
  drags leftward (0.58 -> 0.18, 0.88 -> 0.18).
- `testPhysicalDevicePlaybackAndTrackpadMovePlayheadInRealTime` makes the
  same rightward drag after about one second of playback from an early
  rewind point.
- Change (tests only): both drags now go leftward (0.82 -> 0.20). Device
  runs `trkA`/`trkB`/`trkC` in `ios/Reports/IPDGAT1130/` decide it; the
  `TimelineTouchKeyboardEditProof` test is rerun unchanged to see whether it
  still fails.


## 2026-12-01 — device verdict

- With the drag reversed, trkA and trkB pass on the iPad (IPDGAT1130). The failures were the test's drag direction under natural scrolling, not an app regression. trkC had the same rightward drag; fixed, rerun pending (`trkC2`).
- Correction (00:45Z): trkC is **not** the direction cause. Leftward and rightward both fail; in keyboard editing the pad is forced to `precise_scrub` and the leftward scrub commits frame 0 (IPDGAT1130 table). The trkC edit was reverted; trkC stays an open, unexplained product suspect.
- Final (01:10Z): trkC's cause was the start point under the floating text-navigation toolbar; moved to 0.70→0.88, trkC5 passed. All three tests pass; DEVTRI1129 closed as test harness.
