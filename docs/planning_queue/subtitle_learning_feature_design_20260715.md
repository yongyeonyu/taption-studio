# "자막학습" (Subtitle Learning) feature — design & phased plan

Owner-directed 2026-07-15. Adds an in-app **자막학습** menu that ships the
owner-trained policies as the default and lets a user train their own per-
language custom policy from `(video, subtitle)` pairs. Extends — does not
replace — the existing `TaptionSubtitlePolicy` package (versioned bundle +
`language_policy_registry_v1` + fail-closed candidate gate).

## Locked owner decisions (2026-07-15)

1. **Training method**: on-device **statistical parameter fit + optional MLX
   neural adapter** (both). Statistical fit covers most of the policy; the MLX
   adapter is added where a neural ranker is genuinely needed (e.g. natural
   split-point scoring). Not literal AISS PyTorch training on device.
2. **Data locality**: **import/export capable.** Pairs and trained bundles must
   move in and out — the owner will also train externally and add bundles.
   On-device is the default path; export never happens without an explicit
   action.
3. **Base disable granularity**: **per lora/dl**, reusing the existing
   `language_specific_lora_enabled` / `language_specific_dl_enabled` registry
   flags.

## What the artifact actually is (grounding)

The shipped "LoRA/DL" is **JSON policy parameters, not neural weights**. AISS
trains a neural model on GPU/Python, then **distills** it to two per-language
policy files consumed by `WhisperRecognitionSkeleton`:

- `<lang>_lora.json` — segmentation/packaging: `packaging` (char/duration/CPS
  targets), `line_break`, `split`, `merge`, `boundary_lexicon`, `benchmark`.
- `<lang>_dl.json` — timing/text: `text_mutation_allowed`,
  `allowed_adjustments`, `timing_priority`, `selection`, `timing`, `gap_bridge`.

Therefore on-device "learning" = **fitting these same parameters** from the
user's aligned pairs (target chars ← subtitle length distribution, split points
← where the user breaks, merge gap ← merge behavior, CPS ← observed). Output
contract (JSON schema) and gate (Python/Swift parity, fail-closed) stay
identical to AISS; only the *method* is on-device.

## Reused existing infrastructure (already scaffolded)

- `PolicyArtifacts/language_policy_registry_v1.json` `extension_contract`:
  `language_key: ISO_639_3 lowercase`, `lora_policy_id: <language>_lora`,
  `dl_policy_id: <language>_dl`, `fallback: generic_policy`,
  `unknown_language_must_not_load_language_specific_lora_or_dl: true`. The
  owner's 3-letter prefix (KOR→`kor`, JPN→`jpn`, ENG→`eng`) IS this key.
- `generic_policy.json` `language_specific_lora_enabled` /
  `language_specific_dl_enabled` — the per-lora/dl disable switch already exists.
- `SubtitleLearningPolicyCandidate` — fail-closed promotion (parity, 52/52,
  `runtimeAutoReplace=false`, `mayReplaceActiveRuntime`, `progressFraction`).
- D1 edit-script detector (`ContentViewModel.timelineSpliceEditScript`) already
  diffs every edit into add/delete/split/merge/retime — a near-free source of
  labeled `(STT output → user correction)` training pairs.

## New: user-scoped custom policy layer

- **Namespace**: built-in policies stay in the package `PolicyArtifacts/`;
  custom policies live in the app document container under a user scope
  (`custom/<lang>_lora.json`, `custom/<lang>_dl.json`) with the SAME schema.
- **Registry overlay**: a runtime-merged registry = built-in registry +
  user-scoped entries. Resolution per language:
  `custom_<lang>` (enabled AND locally validated) → `builtin_<lang>` →
  `generic_policy`. Per lora/dl independently.
- **Disable**: a per-language, per-lora/dl `use_builtin` toggle. Turning the
  built-in off is only honored while the custom passes local validation; a
  failing custom auto-falls back to built-in (fail-closed).
- **Identity/provenance**: each custom bundle carries `language`, `source`
  (pair count, truth rows, source revision), `trained_on_device: true/false`,
  and a canonical SHA — so imported (owner-trained) and on-device bundles are
  distinguishable and gate the same way.

## `(video, subtitle)` pair training pipeline

1. Ingest a `(video, subtitle)` pair; parse the subtitle (SRT/existing loaders).
2. Run STT on the video → raw recognized segments (existing WhisperKit path).
3. **Align** raw STT segments to the user subtitle (time-overlap + text match)
   → `(raw → target)` row pairs. This is the training signal.
4. **Extract** policy deltas per pair (split points, merge decisions, char/CPS
   targets, timing adjustments) — reuses the D1 edit-script classification shape.
5. **Fit**: statistical estimators produce the `<lang>_lora`/`<lang>_dl` params;
   the optional MLX adapter trains the neural-ranked sub-part.
6. **Validate** against a held-out slice of the user's own pairs (Swift parity
   harness) before the custom may go active.

## Menu / UX ("자막학습")

- Per-language cards: `[기본 KOR ✓ 제공됨]` and `[+ 내 KOR 학습]`.
- Add `(video, subtitle)` pairs → pick learning language → train → creates
  `custom_kor` → reveals `기본 KOR 사용 안 함` toggles (lora / dl separately).
- Progress and gate state reuse the existing candidate `progressFraction` UI.
- **Import/export**: import an owner-authored/external bundle for a language;
  export a user's pairs (AISS training-input format) and/or their trained
  bundle. Export is always an explicit user action.

## Phasing

- **P1 (KPD, device-free, metadata-only)** — user-scoped registry overlay +
  resolution/enable-disable model + pair-alignment/extraction pipeline (pure,
  parity-tested), all behind a disabled feature flag so it cannot collide with
  the in-flight built-in `kor` 1.1.0 candidate 52/52 gate. No UI yet.
- **P2 (KPD design + Dex device)** — statistical parameter fit from aligned
  pairs; Swift/Python parity for the fitted output; local held-out validation.
- **P3 (Dex device)** — MLX Swift adapter for the neural-ranked sub-part on
  M-series iPad; thermal/battery/120Hz gating; low-end device exclusion.
- **P4 (KPD)** — import/export (pairs in AISS input format; bundles in/out;
  provenance + SHA); owner external-bundle authoring path.
- **P5** — "자막학습" menu UI, per-language cards, disable toggles, progress.

## Guardrails

- **Do not modify the AI Subtitle Studio repo** (queue rule); Taption gets
  metadata/parity/pipeline only.
- **Fail-closed**: custom active only on local parity pass; auto-rollback to
  built-in/generic on degradation; `runtimeAutoReplace` stays owner-gated.
- **No collision** with the built-in `kor` 52/52 candidate — P1 ships behind a
  disabled flag, metadata-only.
- **Licensing**: MLX Swift is MIT (on-device training allowed on Apple Silicon);
  no GPL training dependency. Confirm before adding the MLX package.
- **★120Hz / thermal / battery**: training yields during gestures
  (`BackgroundAnalysisInteractionGate`), runs under a charge+idle
  `BGProcessingTask`, and is capability-gated off low-end devices.
- Every source change: per-file, tests, `build-unverified`, Dex batch gate.

## Companion feature A — 단어교정노트 (word correction note)

Owner 2026-07-15: add AISS's word-correction note alongside subtitle learning.

- **What**: a user-maintained correction map (`{from → to}`) for terms STT
  mis-recognizes (names, jargon, preferred spellings). Distinct from
  `boundary_lexicon` (that is split-boundary learning, not term correction).
- **Model**: same versioned + registry + import/export + fail-closed pattern as
  the policy bundles. A note entry = `{scope(language|all), match(exact/prefix/
  suffix/word), from, to, caseSensitive}`; stored user-scoped, importable
  (owner can ship a default note; user extends). Per-language, per-note enable.
- **Apply**: post-STT auto-apply + an editor "re-apply corrections" one-tap; pure
  matching engine (device-free, parity-tested), applied to `text` only, never to
  timing (frame-grid seams untouched).
- **Synergy**: a correction pair `(heard → correct)` is a high-signal training
  pair — the note feeds the subtitle-learning statistical fit. Shared data model.

## Companion feature B — on-device text-enhancement harness (spell / translate)

Owner 2026-07-15: bundle connected AI tools (spell check, translation) inside
the iPad. **Platform reality: iOS forbids CLIs / subprocesses / external
binaries** (sandbox + App Store) — "harness" here is an IN-APP Swift service
chain, not external processes.

- **Stages (all on-device Apple frameworks)**: subtitle text →
  `[correction note]` → `[UITextChecker spell]` → `[Foundation Models grammar/
  rewrite, optional, device-gated A17+/M]` → `[Translation, optional]`.
- **Translation is ALREADY integrated** (`HelpScreenView` uses
  `TranslationSession`/`translationTask`) — extend the same framework to
  captions (offline after model download, free).
- **New APIs**: `UITextChecker` (spell), `NaturalLanguage` (tokenize/lang-id),
  `FoundationModels` (`SystemLanguageModel`, iOS 26, capability-gated).
- **Cloud AI (OpenAI/DeepL/…)**: NOT "on-device"; network + cost + privacy +
  review. Deferred as an explicit user opt-in only, never default.
- **AISS-connected desktop CLIs cannot run on iPad**; replace with the iOS-
  native stages above. Their DATA (correction rules, glossaries) imports like
  policy bundles.
- **Each stage is opt-in and reversible** (produces a preview/diff the user
  accepts), applies to `text` only, and respects 120Hz/thermal (runs off the
  interaction path).

## Ownership

KPD: registry overlay, resolution model, pair alignment/extraction, statistical
fit design, parity harness, import/export, correction-note engine, text-
enhancement service chain scaffolding, UI scaffolding (all device-free).
Dex: MLX on-device training, Foundation Models device-gating, thermal/battery/
device gating, install/A-B proof.
