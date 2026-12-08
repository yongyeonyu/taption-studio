# QWNOPN1208: open the local Qwen3 model beyond translation

Owner decision 2026-12-08 (card): "번역 외 기능에도 열기". Owner question the
same day: "Qwen3는 번역, 교정, 음성인식, 학습 등 다양하게 못 쓰나?"
Source basis: `origin/main` `1e1525c67`.

## Why the local model is "not admitted" today

- `AIProviderCapabilityRegistry` registers `downloadedLocalLLM` with
  `availability: .notAdmitted` for every capability. That value dates from the
  first read-only AI settings surface (`8954c7bdc`, 2026-08-30) and was kept by
  `c00406c87` (2026-11-30, BYOA phase 1).
- No record of a rejection for quality, license or memory was found in
  `docs/`, `ACTION_ITEMS.md` or the boundaries. The registry simply never
  gained a shipped local feature other than translation, and translation
  publishes its own install state through `AITranslationProviderCoordinator`.
- Related owner decisions that still hold: every AI result is a proposal the
  user accepts (`FEAT-006`); the Settings AI tab stays closed in Release until
  the release batch that opens it (2026-11-30).

## Uses of Qwen3, one by one

| Use | State | Plan |
|---|---|---|
| Translation | Shipped: `LocalLLMTranslationRuntime`, 30-cue batches, validated proposal | No change |
| Correction (polish) | Only Claude with the user's key (`ExternalAIPolishCoordinator`, `ExternalAITextPolishing`) | Units 1-2 |
| Speech recognition | Qwen3 here is a text model; it cannot transcribe audio | Unit 3: post-processing only (re-check low-confidence cues, misrecognition, punctuation, spacing). The existing low-confidence review asks Apple Foundation Models to approve one-word replacements (`WordCorrectionAppleReviewRuntime`); Qwen3 can be a second reviewer behind the same gate where Apple's model is unavailable |
| Learning | LoRA adapters are already Qwen3-bound (`SubtitleLearningArtifactProposalRuntime`, `LocalLLMRuntime.generate(adapterDirectory:)`) | Unit 4: polish runs with the installed personal adapter when one is active for the language. No automatic collection, no upload |

## Owner decisions 2026-12-08 (after the first plan)

- "자막 글 교정 맞춤법, 영어 철자등을 qwen3가 기본으로 하게 하자": the local
  model is the default corrector for subtitle text.
- No model installed: the existing dictionary-based check runs as before and
  the correction screen points to the model download (about 1 GB). No automatic
  download, no bundling.
- Where it shows: local correction is public first, in a place that is open in
  Release. Claude polish and the Settings AI tab stay closed (2026-11-30).

## Where it lands

The Release-visible spelling surface already exists: after recognition the
`SubtitleProofreadingScanCoordinator` marks suspect words in the subtitle
editor and the proofreading popup applies a replacement the user picks (one
undoable edit). It has an unused `localLLMProvider` seam and a `.localLLM`
finding source. So the default path is:

1. the deterministic rules and the system text checker run first, unchanged;
2. when a model is installed and recognition/export are idle, the local model
   reads the same cues, and each word it changed in place becomes one more
   candidate on the same surface (source `local_llm`);
3. the coordinator validates range and word again; a line the model rewrote,
   re-spaced or re-ordered gives no candidate.

No silent overwrite, no new default provider for translation, nothing sent.
Devices under the memory floor and installs without a model behave as before.

## Units

1. **Local polish core.** `LocalLLMPolishRuntime` conforms to
   `ExternalAITextPolishing`: sub-batches of 12 cues, strict JSON answer, a
   malformed batch rejects its chunk, typed failures. Fake-generator tests.
2. **Default in the proofreading scan.** `LocalLLMProofreadingProvider` and the
   scan coordinator's second pass; waits behind recognition/export, unloads the
   model when done.
3. **Download pointer and copy.** "On this device, nothing is sent" and the
   model download pointer in the proofreading popup; English source and
   authored Korean; Release-visibility test (local entry shown, Claude polish
   and AI tab hidden); Help backlog and review-note drafts.
4. **Recognition post-processing beyond words** (spacing, punctuation,
   low-confidence cues as whole-line proposals).
5. **Personal adapter in correction.**
6. **Claude / on-device choice inside the closed AI tab polish section.**

## Not verifiable here

Real output quality of the 1.7B model, speed, heat and memory on an iPad: these
need a downloaded model and a physical device. Tests cover format and
validation paths only.
