# ZIGZAG1130 — Pencil stroke classification policy (package only)

- Date: 2026-11-30. Scope: pure policy and package tests. No app wiring, no
  app build, no simulator, no device, no commit.
- Source of the rules: `ios/Reports/PENCIL1128/result.md` 3.2, 3.3, 3.5.
  Consumer named by `ios/Reports/AIASST1128/result.md` (FEAT-031).

## Cause

FEAT-031 and PENCIL1128 both wait for a `PencilStrokeClassificationPolicy`
with a `.zigzag` case before a Pencil scrub can select cleanup candidates
through `SpeechCleanupCandidateDetector.candidates(_:coveredBy:)`. Nothing
existed.

## Solution

New files only:

- `ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/PencilStrokeClassificationPolicy.swift`
- `ios/Packages/TaptionSpeechPolicy/Tests/TaptionSpeechPolicyTests/PencilStrokeClassificationPolicyTests.swift`

API:

- `PencilStrokeSample(time:x:y:)` — seconds and points, plain values.
- `PencilStrokeClassificationPolicy.classify(_:laneHeight:) -> PencilStrokeIntent`
- `PencilStrokeIntent`: `.verticalCut(x:angleCorrected:)`, `.zigzag(xRange:)`,
  `.unrecognized`.
- `PencilStrokeClassificationPolicy.scrubFrameRange(covering:originX:pointsPerFrame:totalFrames:) -> SpeechCleanupFrameRange?`
  — every frame the covered x range touches (floor of the left edge, ceiling of
  the right edge), clamped to the timeline; nil when nothing is covered.

Order of decision: a stroke with 3 or more counted reversals is a zigzag or
unrecognized, and never falls through to a cut. Otherwise it is a cut or
unrecognized.

### Thresholds from the plan

| Rule | Value | Plan |
|---|---|---|
| Zigzag reversals | >= 3 | 3.3 |
| Time between consecutive reversals | 120-400 ms | 3.3 |
| Sweep amplitude | >= 16 pt | 3.3 |
| Zigzag duration | <= 1.6 s | 3.3 |
| Cut length | >= 60% of lane height, floor 36 pt | 3.2 |
| Cut duration | <= 600 ms | 3.2 |
| Cut angle from vertical | <= 15 degrees as is; 15-25 corrected to the midpoint x; > 25 rejected | 3.2 |
| Cut horizontal deviation (standard deviation) | <= 6 pt | 3.2 |

### Choices made here (the plan gives no number or is open)

1. Zigzag vertical extent <= 1.0 x lane height
   (`zigzagMaximumVerticalExtentLaneRatio`). The plan says only "vertical
   deviation <= lane height basis".
2. The 16 pt amplitude is also the reversal hysteresis: a turn counts once x
   has come back 16 pt from the extreme, and the first only after 16 pt of
   travel from the start. So jitter and a short lift tail add no reversal. No
   separate jitter constant.
3. All intervals between consecutive reversals must be inside 120-400 ms; one
   outside makes the stroke unrecognized. The start-to-first-reversal and
   last-reversal-to-lift times are not checked.
4. Cut length is the start-to-end distance, not the path length.
5. Cut deviation is measured from the start-to-end line. Measured from the
   mean x, as the plan's wording reads, a 20 degree stroke the plan accepts
   would always fail.
6. Upright cut (<= 15 degrees) reports the pen-down x. The plan fixes x only
   for the tilted case.
7. A stroke with 3+ reversals that fails a zigzag rule is unrecognized, never
   a cut (a wrong cut or delete is the plan's named high risk).
8. Frame range rounds outward (floor / ceiling). Snapping is the app's.
9. Names: `.unrecognized` instead of the plan's `.none`; the sample carries
   no force, altitude or azimuth because no implemented rule reads them.

### Difference from the plan's owner

PENCIL1128 3.5 places the policy at `ios/Taption/Core/Engine/Policy/`
(tentative). It is in the `TaptionSpeechPolicy` package as requested, next to
the detector it feeds. Not implemented from the plan's intent list:
`.holdRange`, `.lasso`, `.underlineStraight`, `.underlineWavy`,
`.marginHighlight`, and the "return to origin cancels" rule of 3.3 (the plan
defines it as covered range 0, which an accepted zigzag cannot have; it needs
a definition before code).

## Acceptance criteria

- [x] Hand-built stroke for each kind; near misses stay unrecognized (slow
  diagonal, single back-and-forth, scribble taller than the lane, and more).
- [x] Seeded property tests (SplitMix64 in the test file, 1,000 cases each):
  generated zigzags (3-8 reversals, either direction, 24-90 pt sweeps, x and
  y jitter, y drift) classify as zigzag with the range inside the stroke
  bounds; generated straight lines (any angle, length, duration) never do.
- [x] Each rule has a case that fails when the rule is removed (measured).
- [x] `scrubFrameRange` tested against the existing
  `candidates(_:coveredBy:)`: 29% overlap not selected, 31% selected.
- [x] 49 earlier tests still pass. No existing file edited.

## Evidence

- `ios/Reports/PROPTS1130/zigzag1-TaptionSpeechPolicy.log` line 200:
  `✔ Test run with 77 tests in 13 suites passed after 0.635 seconds.` (exit=0)
- Final run after the mutation check, source restored byte-identical:
  `ios/Reports/PROPTS1130/zigzag2-TaptionSpeechPolicy.log` line 197:
  `✔ Test run with 77 tests in 13 suites passed after 0.850 seconds.` (exit=0)
- 77 = 49 existing + 28 new.
- Mutation check, logs `ios/Reports/PROPTS1130/zigzagmut0..12-TaptionSpeechPolicy.log`.
  Each rule was removed in turn; every run failed:

| # | Rule removed | Test that failed |
|---|---|---|
| 0 | reversals 3 -> 2 | `twoReversalsAreNotAZigzag`, `aShortLiftTailDoesNotCountAsAReversal` |
| 1 | no 120 ms floor | `reversalsCloserThan120msAreNotAZigzag` |
| 2 | no 400 ms ceiling | `reversalsFurtherApartThan400msAreNotAZigzag` |
| 3 | amplitude 16 -> 1 pt | `sweepsUnderSixteenPointsAreNotAZigzag`, `aShortLiftTailDoesNotCountAsAReversal` |
| 4 | no 1.6 s limit | `aScrubLongerThan1600msIsNotAZigzag` |
| 5 | no 60% length | `aStrokeShorterThanSixtyPercentOfTheLaneIsNotACut` |
| 6 | no 36 pt floor | `aStrokeUnderThirtySixPointsIsNotACutEvenInALowLane` |
| 7 | no 600 ms limit | `aSlowVerticalStrokeIsNotACut` |
| 8 | upright 15 -> 25 degrees | `tiltDecidesUprightCorrectedOrRejected` |
| 9 | tilt limit 25 -> 89 degrees | `tiltDecidesUprightCorrectedOrRejected`, `aFastDiagonalIsUnrecognized` |
| 10 | no straightness | `aBowedStrokeIsNotACut` |
| 11 | no lane-height limit | `aScribbleTallerThanTheLaneIsNotAZigzag`, `aTallNarrowScribbleNeverBecomesACut` |
| 12 | failed zigzag falls through to cut | `aTallNarrowScribbleNeverBecomesACut` |

This is package-test evidence on macOS only. It says nothing about real
Pencil strokes.

## Remaining gates

1. Touch capture: `PencilStrokeCaptureView` (Pencil-only overlay, coalesced
   touches, predicted touches for preview only) — timeline owner.
2. App wiring: lane geometry and x-to-frame transform from the timeline,
   snapping, preview stripes, one commit / one undo on lift, Undo toast,
   pill B, owner question Q2 (default zigzag action). Then
   `classify -> scrubFrameRange -> candidates(_:coveredBy:)`.
3. Owner registration in `FEATURE_BOUNDARIES.md` / `CODEMAP.md`, and the
   decision whether the policy stays in this package or moves to the plan's
   folder.
4. Threshold tuning and proof on an iPad with a real Pencil (false zigzag =
   unintended delete). The numbers above are untested on hardware.
5. Remaining intents (hold range, lasso, underlines, margin highlight) and
   the zigzag cancel rule.
