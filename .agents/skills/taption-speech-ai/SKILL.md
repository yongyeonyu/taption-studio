---
name: taption-speech-ai
description: Implement, diagnose, or review Taption speech and AI features, including Whisper or Apple Speech STT, Auto Caption, VAD, speaker diarization, speaker identity or emoji, Voice input, TTS, Chatterbox, model lifecycle, privacy, and code/model license suitability. Use whenever a speech runtime, model, third-party AI dependency, recognition quality gate, or voice feature changes; do not use for unrelated timeline rendering.
---

# Develop Taption speech and AI safely

## Establish the current route

1. Preserve the dirty worktree and inspect the selected source.
2. Read the matching recognition or speaker owner in
   `docs/project_reference/CODEMAP.md`.
3. Read only the relevant unfinished item in
   `docs/planning_queue/ACTION_ITEMS.md`.
4. Open only the matching reference below when the task needs it.
5. Treat menu exposure, runtime selection, actual model execution, generated
   subtitles and physical quality as separate facts.

Do not infer a runtime from a model label, toggle, successful build or
simulator result. A secondary route reports `not_run` until it actually
executes.

## Preserve the current STT contract

- User-facing menu: `Auto Caption` (`kor` = `자동 자막`).
- Public release: paid upfront, no ads, on-device recognition included.
- Unified model list (`STTUNI1213`): Auto Caption presents one list with an
  on-device group (Apple Speech, Whisper via `WhisperKitRecognitionRuntime`,
  Cohere Transcribe 2.0 Nano/2.0) and an opt-in cloud group (Deepgram,
  ElevenLabs Scribe, Cartesia Ink). Tap order assigns STT1 then STT2; Cohere
  and cloud engines are STT1-only.
- STT2 is enabled by picking a second model in that list (there is no separate
  timeline `Use STT2` switch); the cross-validation switch stays
  (`toggle.stt_popup.full_stt2_comparison`). Diagnostics must name the
  effective source.
- VAD is visible for automatic recognition, but runtime fields stay `not_run`
  until a real VAD or secondary recognition route executes.
- Existing audit tokens include `stt_menu_actions`, `whisper_model_action`,
  `whisper_disk_cleanup_verified` and
  `stt_menu_generated_subtitle_cyan`.

## Load a focused reference

- Regional STT2 slots:
  `references/stt2-regional-model-catalog.json`
- Recognition backend candidates:
  `references/recognition-backend-alternatives.json`
- Current Medium lifecycle acceptance flags:
  `references/model-lifecycle-acceptance.json`
- Fail-closed VAD benchmark slots:
  `references/whisper-vad-benchmark-gate.json`
- Linked VAD/APM license boundary:
  `references/audio-third-party-licenses.md`
- Standalone RNNoise provenance and blocked policy:
  `references/rnnoise-review.md`
- Retained Chatterbox research contract:
  `references/chatterbox.md`
- TTS provider candidates, exclusions and VoiceProfile gate:
  `references/tts-engine-candidates.md`
- Speaker-diarization backend candidates:
  `references/speaker-diarization-backend-alternatives.json`
- Subtitle-learning base-model admission matrix (audited by
  `audit_subtitle_learning_model_table.py`):
  `references/subtitle-learning-model-matrix.json`
- VAD word-boundary candidate matrix:
  `references/vad-word-boundary-candidate-matrix.md`

These files contain current policy or legal provenance, not run history.
Current generated proof stays under `ios/Reports/`.

## Preserve subtitle truth

- Keep source FPS, frame boundaries, subtitle timing and editable text exact.
- Treat speaker identity, confidence, color and emoji as attributes layered on
  subtitles; do not rewrite canonical timing or text.
- Keep gaps and recognition provenance explicit.
- Preserve project reopen and export behavior.

## Apply the license gate

Taption is a paid closed-source App Store product.

- Do not integrate GPL or AGPL code or model terms.
- Treat LGPL on iOS as a relinking/distribution risk that requires explicit
  owner and legal approval.
- Audit code license and model-weight license separately.
- Record official source URL, pinned revision/version, license text,
  attribution duties, redistribution terms, model-card restrictions,
  click-through requirements and download provenance.
- Do not rely on remembered license terms; verify current primary upstream
  sources.
- Keep required notices and Help/App Store disclosure in the same release
  change.

Speaker diarization ships the first-party route alongside the owner-approved
FluidAudio `0.18.6` (`Diarizer` trait only) route. Do not silently enable
unapproved traits (`TTS`/`NemoTextProcessing`) or restore a previously rejected
third-party route.

Run the matching deterministic guard when one of these boundaries changes:

```bash
python3 ios/Scripts/audit_stt2_regional_model_catalog.py --require-pass
python3 ios/Scripts/analyze_recognition_backend_alternatives.py
python3 ios/Scripts/audit_medium_model_enablement_gate.py --require-accepted
python3 ios/Scripts/audit_whisper_vad_benchmark.py --require-accounted
python3 ios/Scripts/audit_rnnoise_release_surface.py --require-pass
python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass
python3 ios/Scripts/audit_subtitle_learning_model_table.py
```

Pass an explicit current `ios/Reports/` artifact to evidence analyzers when a
new run is being judged; never copy its dated result into this skill.

## Protect privacy and device resources

- Prefer on-device processing.
- Never upload source media, subtitle text or voice references by default.
- Require explicit consent for any external provider action.
- Treat voice cloning as consented local voice-profile enrollment, not
  unspecified training.
- Provide irreversible deletion for stored voice references and derived data.
- Gate new models on device support, peak RSS, thermal behavior, download size,
  task expiration, cancellation and offline fallback.

## Implement through existing boundaries

- Keep runtime engines behind the current recognition, speaker or synthesis
  protocol instead of coupling UI directly to a package.
- Reuse the existing subtitle and audio-document installation path.
- Put every visible or accessibility string through `$taption-localize-ui`.
- Add stable diagnostics that identify requested route, effective route,
  model/version, provenance, lifecycle, result count and failure category
  without logging user subtitle or voice content.

## Validate

Use `$taption-validate-change`.

- Run focused owner tests before broad suites.
- Use representative media and expected subtitles for recognition quality.
- Prove actual physical runtime execution and generated subtitle output on
  supported devices.
- Report accuracy/quality, latency, real-time factor, peak RSS, thermal state,
  cancellation, interruption recovery and offline behavior separately.
- Keep license approval, build, menu exposure, runtime execution and user
  quality as separate gates.
