# IPDSIM1202 — simulator run of the basic editing UI tests, and damaged build output on the work volume

## What happened

- The 12 `BasicInteractionCoverageUITests` `testPhysical…` selectors were to run
  on simulator E71E995E in the `RVNOTE1202` lane
  (`/Volumes/TaptionScratch2/RVNOTE1202/dd`) while the iPad waits for its
  passcode. The run (18:04–18:05Z) did not reach the tests: link failed,
  `ld: relocation in '' is not supported … in …/Debug-iphonesimulator/Taption.build/Objects-normal/arm64/BackgroundBurnedExportStatusView.o`
  (`basic.log:1327`). 0 tests ran; no product verdict.

## Damaged files on TaptionScratch2 (three in four hours)

| when found | file | lane |
|---|---|---|
| 16:49Z | `Taption.build/…/VoiceInputLiveVADCapture.o` (all relocations zero) | IPDXCU1201 device |
| 17:17Z | `Taption Tests.build/…/TimelinePlayheadOverlayComponents.o` (`ld` SIGTRAP) | IPDXCU1201 device |
| 18:05Z | `Taption.build/…/BackgroundBurnedExportStatusView.o` | RVNOTE1202 simulator |

- The third one is the important one: its mtime is 02:23:22 KST, it was
  linked successfully by `RVNOTE1202` `withfix` and `fixoff` (both reached the
  tests), and 30 minutes later the same unchanged file no longer links. So the
  bytes changed without a write by the build, or a read returned wrong bytes.
  Two consecutive reads now give the same SHA-256 (`2b690d3c…`).
- Storage: every work volume here (`TaptionScratch2`, `QUEHDR1125`,
  `TaptionPlanBuild`, other projects' `*Work`) is an HFS+ sparse bundle on
  `/Volumes/외장형HDD`, which is **ExFAT** (PCI-Express, solid state, SMART
  Verified). Load was 50–290 with several projects building at once. Cause
  not proved; the competing causes are the ExFAT host under concurrent
  sparse-bundle I/O, the drive itself, and memory pressure (no ECC claim
  made). The repo's own rule (`taption-validate-change` "Build safely") puts
  DerivedData on an APFS sparse image when the large volume is ExFAT; these
  images are HFS+.

## The owner's data backup is intact (checked)

- `/Volumes/TaptionScratch2/FINBAK1201` (owner's FINALiER data, 2.9 GB):
  `shasum -a 256 -c FINBAK1201.sha256` → **12,556 of 12,556 OK**, 0 mismatch
  (`finbak-verify.txt` is empty). A copy of the manifest is kept here
  (`FINBAK1201.sha256.copy`). The backup lives on the same volume, so a
  second copy elsewhere is recommended (owner choice).

## Simulator run 2 (2026-12-01 18:25–18:36Z): 12 executed, 3 passed, 9 failed

After removing the two damaged objects, the build linked and all 12
selectors ran (`basic.log`, `basic.xcresult`, exit 65). Passed:
RapidDirectionReversalDrag, TrackpadFastAndSlowDrags, TwoFingerPinchZoom.

All 9 failures are **harness: the simulator fixture is missing**, not
product faults (checked in source, not assumed):

- On the simulator the suite loads `ios/Reports/Fixtures/Performance/taption-perf-30m.mp4`
  and `.srt` (`BasicInteractionCoverageUITests.swift:38-44`, `:146-151`).
  That folder does not exist here, so the editor came up with a short
  medium: frame 118 at a 50 % seek (about 236 frames), and fewer than three
  subtitle rows.
- `:1448` (ZoomStage): "118 is not greater than 300 — Harness precondition
  unmet". Direct consequence of the short medium.
- `:503` (4 subtitle-boundary tests): "Harness precondition unmet — missing
  row.subtitle_segment.2". Same cause.
- `:589` (3 cut tests): the simulator branch sets
  `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` and does not set
  `AISS_FORCE_NLE_MULTICLIP_FIXTURE`, which the device branch documents as
  required for the scissors to build clips (`:131-141`). No clips, no cut.
- `:2361` (video vertical pan): the subtitle editor had too few rows to
  scroll, so "unable to scroll" cannot be judged.

Verdict: these tests are named `testPhysical…` and are meant for the iPad
staged fixture. The simulator run proves the build links and 3 gestures
work; it neither opens nor closes a product bug. No test or product change
made (giving the simulator branch its own fixture would widen the suite
beyond the request). The physical gate stays open.

## Remaining

- Rerun these tests only from a lane whose objects pass the `ld -r` check
  (`IPDXCU1201/result.md`), or from a new APFS image.
- iPad tests wait for the owner's passcode (`IPDXCU1201`).

## Simulator run 3 with the Help sample (2026-12-01, `run3.sh`, `helpsample.log`)

Same 6 non-cut selectors, with `TEST_RUNNER_TAPTION_UI_TEST_BENCH_VIDEO/SRT`
pointing at the bundled Help sample (71.2 s, 2136 frames, 18 cues). No test
or product change. **6 executed, 4 passed, 2 failed.**

- Passed: SubtitleBoundaryArrowDragCommitsExactFrame,
  SubtitleDiamondHandleDragMovesBoundary, VideoVerticalPanDoesNotScrollSubtitleEditor,
  ZoomStageDragsKeepFrameSyncAcrossZoomLevels. This confirms run 2's
  failures of these four were the missing fixture.
- `:969` MagnetSnapsToPlayhead: "playhead=15 committed=102". The playhead
  sat at frame 15 after the harness move and the boundary stayed 87 frames
  away, far outside the 6-frame magnet window, so the drag most likely did
  not reach the playhead (player disabled on the simulator branch). Not
  classified as a product bug; judge on the iPad.
- `:792` SplitThenCoverOverwritesNeighbor: scissors did not open the subtitle
  split popup. The simulator branch omits `AISS_FORCE_NLE_MULTICLIP_FIXTURE`
  and disables the player, which the device branch documents as needed for
  the scissors (`:131-141`). Not classified as a product bug; judge on the iPad.

Simulator evidence only: no physical gate closes on it.
