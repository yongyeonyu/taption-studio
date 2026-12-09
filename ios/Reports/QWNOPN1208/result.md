# QWNOPN1208: local Qwen3 as the default subtitle corrector

Owner decisions 2026-12-08 and the unit list: `plan.md`.

## Cause

The downloaded local model served translation only. Spelling findings came
from deterministic rules and the system text checker; the scan coordinator had
a local-model seam that nothing filled, and the registry still carried its
first "not admitted" value. No rejection record exists.

## Solution (units 1-2)

- `Core/Release/AI/LocalLLMPolishRuntime.swift`: polish on the local model
  behind the seam the Claude transport uses (`ExternalAITextPolishing`).
  Sub-batches of 12 cues, strict JSON answer, a malformed sub-batch rejects
  its chunk, typed failures, no network.
- `Core/Release/AI/LocalLLMProofreadingProvider.swift`: a polished line
  becomes candidates only for words changed in place.
- `SubtitleProofreadingScanCoordinator`: the automatic scan shows the
  deterministic findings, then merges the local model's; the shared instance
  uses the provider. Waits behind recognition/export, unloads the model.

## Acceptance criteria

- No model installed, memory under the floor, model failure or malformed
  output: findings are exactly the deterministic ones.
- A local proposal appears on the existing marked-word surface and changes
  text only when picked there.
- Rewritten, re-spaced or re-ordered lines yield no proposal.

## Evidence

- `unit-05` (simulator `claude-ipad`, Debug, 2026-12-09): 114 tests in 10
  suites passed: `LocalLLMPolishRuntimeTests`, `LocalLLMProofreadingProviderTests`,
  `ExternalAIPolishTests`, `SubtitleProofreadingScanCoordinatorTests`,
  `SubtitleProofreadingCoordinatorTests`, `AppUIStringsTests`,
  `AppUILocalizationTests`, `AISettingsContractTests` and the two boundary
  suites. `unit-03` and `unit-04` failed to compile (a missing import, a test
  isolation error) and were fixed.
- `probe-01`: with the second pass, the minority-change limit, the installed
  check and the exact-number check disabled, four tests fail
  (`automaticScanKeepsDeterministicFindingsAndMergesTheLocalOnes`,
  `rewrittenRespacedOrReorderedLinesGiveNoCandidate`,
  `missingModelSendsNothingToTheGenerator`,
  `answerMustHoldExactlyTheRequestedNumbers`). Guards restored.
- `python3 ios/Scripts/build_localization.py check`: catalog and generated
  resources match.
- The popup also shows one status line (`LocalLLMProofreadingNotice`): the
  download pointer without a model, "included, nothing is sent" with one,
  nothing under the memory floor.
- Limit of the proof: "the AI tab is closed in Release" is tested in a Debug
  run (no launch argument means closed); the Release branch is a literal
  `false` in source.

## Unit 3: whole-line proposals

Owner 2026-12-09: a new mark in the subtitle list, as a dotted underline at
the spot to fix; no "accept all".

- `LocalLLMLineProposalPolicy`: deterministic gate (spacing and at most three
  punctuation marks; same letters, digits, order and line breaks; no text art,
  no kaomoji-like run) and the anchor word.
- Provider: a line candidate only when no word candidate explains the change.
- Scan coordinator: one proposal per cue, placed after word findings on the
  nearest free word; `ignoreLineProposal`.
- Row overlay: straight dotted accent line, VoiceOver name "Line Suggestion".
  Popup: current line, suggested line, Accept (existing sentence replacement,
  one undoable edit) and Ignore.
- Marks of untouched cues survive an edit (coordinator instruction
  2026-12-09, option A). Before, a text edit or any revision change cleared
  every finding. Now `invalidate(segmentID:sourceText:)` drops that cue only
  and `rebase(sourceRevision:cues:)` keeps cues whose text is the same, moves
  their findings to the new revision and checks edited cues again alone:
  deterministic pass at once, local model after a three-second quiet pause so
  a burst of accepts is one model run. More than twelve rewritten cues are
  dropped without a new run. Applies to spelling marks and line proposals.
- Evidence (2026-12-09, simulator `QWNOPN1208-iPad`, iPad Air 11-inch M4,
  iOS 27.0, on main `9f1cf3f57`): `unit-07` 126 tests in 11 suites passed.
  `probe-02` with the scope check, the text-art exclusion, the free-word
  anchor and the keep-untouched-marks change disabled: 10 tests failed
  (16 issues); guards restored with `git checkout`.
- Not proven: real model output, speed, heat and memory. No model was loaded;
  proposals in the tests are fixed strings.

### Device checklist for the owner

1. Settings: download the 1.7B model (about 1 GB), then run Auto Caption on a
   short Korean or English clip.
2. Red wavy underline on a misspelt word: tap, pick a suggestion, Undo.
3. Dotted underline on a line with a spacing or punctuation fix: tap, compare
   "Current Line" and "Suggested Line", Accept, then Undo; on another line,
   Ignore.
4. After Accept or a manual edit, marks on the other lines stay; the edited
   line gets checked again a few seconds later.
5. Text art and emoticon lines carry no dotted underline.
6. Long video (30 minutes or more): time until marks appear, heat, and that
   recognition and export are not slowed.
7. Without the model: the dictionary check works as before and the popup
   points to the download.

## Remaining gates

- Device: quality, speed, heat and memory of the 1.7B model after recognition.
- Units 3-6 of `plan.md`.
