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

## Remaining gates

- Device: quality, speed, heat and memory of the 1.7B model after recognition.
- Units 3-6 of `plan.md`.
