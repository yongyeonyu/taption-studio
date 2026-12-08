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

See "Runs" below.

## Remaining gates

- Device: quality, speed, heat and memory of the 1.7B model after recognition.
- Units 3-6 of `plan.md`.
