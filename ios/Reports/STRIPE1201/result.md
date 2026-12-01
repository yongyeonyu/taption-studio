# STRIPE1201 — Keep speech-cleanup cut candidates as timeline stripes

Owner choice 2026-12-01 (option 1): after the Fillers and Silences popup closes
without cutting, the selected cut ranges stay on the timeline as red stripes.

## Cause
The popup is a modal card over a full scrim, so the timeline was hidden while
candidates were shown, and nothing remained after closing (`FEAT-031` "candidate
stripes on the timeline itself").

## Solution
- `SpeechCleanupCoordinator.timelineMarks` (`SpeechCleanupTimelineMarks`): set on
  `dismiss()` only for a fresh, unapplied list with a selection whose revision
  still matches the document; cleared by `present()` (reopen, undo-then-search).
- `SpeechCleanupTimelineMarks.visibleRanges` returns the ranges only while the
  timeline revision and length are unchanged.
- `SpeechCleanupTimelineStripesView` draws diagonal stripes in the palette
  `destructiveAccent` over the waveform band, in the waveform panel's
  foreground slot (same placement as the trim live preview). No hit testing,
  hidden from VoiceOver. Wired through `EditorCanvasView` (portrait and
  landscape) from `ContentView` (`model.speechCleanup`).
- Owner registered in `docs/project_reference/boundaries/speech-analysis.md`.

## Acceptance
- Close a fresh list → stripes over exactly the selected cut plan.
- No stripes after apply, with an empty selection, after a document change, or
  when closed while analyzing. Reopening clears them.
- Off-screen ranges are dropped; partial ranges clamp to the viewport.

## Evidence
- Simulator E71E995E, `run.sh`: 617 tests in 33 suites passed
  (`SpeechCleanupCoordinatorTests` 11 incl. 3 new, plus source-pinned suites of
  the touched files) — `unit.log`. Three requested suite names did not appear
  as separate suites in the run (names live inside other files).
- Revert check (`run_revert.sh`, retain line replaced by `nil`):
  `closingAFreshListKeepsTheSelectedCutsAsTimelineStripes()` fails —
  `revert/unit.log`. Fix restored afterwards.

## Remaining gates
- Physical look on the iPad: stripes follow scroll and zoom, vanish after an
  edit (`docs/planning_queue/test.md` STRIPE1201).
