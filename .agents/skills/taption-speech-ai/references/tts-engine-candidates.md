# Taption TTS provider candidate contract

Status: research only. No provider, model weight, remote service or generated
voice output is approved for a paid Taption release by this document.

## Product boundary

Every provider must remain replaceable behind `VoiceSynthesisEngine`:

```text
VoiceSynthesisEngine
├── PresetLocalEngine
├── CloneRemoteEngine
├── CloneLocalEngine
└── SystemFallbackEngine
```

UI, project storage and audio-track installation must not depend on a provider
package. Generated audio uses the owned Voice Clip installation path.

## Candidate lanes

- **Preset local:** Supertonic 3 is a compact ONNX/iOS candidate for fixed
  Korean-capable voices. Its official repository announced on 2026-07-23 that
  it will be archived and unsupported, so it may be evaluated only as an
  isolated replaceable provider. The code and model-weight licenses must be
  snapshotted separately; the open repository does not provide its own voice
  cloning pipeline.
- **Clone remote first:** Qwen3-TTS Base is the primary Korean voice-cloning
  research candidate for a consented Taption-operated server. Do not send a
  voice reference without explicit per-profile consent, deletion behavior and
  a current code-and-weight license audit.
- **Clone local beta:** an iPad-native Qwen port is not an approved dependency.
  A pinned fork must first prove the selected Base model, real PCM streaming,
  cancellation, background behavior, Metal packaging, memory, thermal state,
  long-form output and App Store archive parity on each supported device tier.
- **Long-term small local:** Piper Plus is a runtime/training candidate only.
  Its code supports Korean, but the currently advertised pretrained base does
  not include a Korean model. Taption would need commercially usable Korean
  data, owned model training and a separate weight license/provenance record.
- **ONNX adapter:** sherpa-onnx may be evaluated as a replaceable deployment
  runtime. Its license never overrides the separate license of a model run on
  top of it.
- **System fallback:** `AVSpeechSynthesizer` may be evaluated for preview or
  non-critical fallback only after the allowed commercial output and export
  terms are confirmed for the actual system voice.

Primary upstream starting points, rechecked 2026-08-08:

- https://github.com/supertone-inc/supertonic
- https://supertonic3.github.io/
- https://github.com/QwenLM/Qwen3-TTS
- https://github.com/ayutaz/piper-plus
- https://github.com/k2-fsa/sherpa-onnx

## Owner exclusions

Apple Personal Voice, OmniVoice public weights, F5-TTS public weights, XTTS-v2,
Fish Speech and `OHF-Voice/piper1-gpl` remain excluded from Taption. Do not
reconsider one without a fresh official code-license, model-weight, output,
redistribution and App Store compatibility audit plus explicit owner approval.

## Voice profile and privacy gate

Voice cloning is consented profile enrollment, not unspecified training.
`VoiceProfile` must retain a stable ID, display name, preset/cloned type,
provider/model ID, version and hash, language, protected reference-audio and
derived-prompt locations, consent receipt, license snapshot, creation time and
disclosure requirement.

- Record a guided consent phrase and reject clipped or noisy enrollment audio.
- Derive a reusable prompt from the cleanest bounded reference interval.
- Encrypt reference audio and derived data at rest and in transit.
- Make server use explicit before every first transfer.
- Irreversible profile deletion removes reference audio, derived prompts and
  server caches.
- Never include voice content or transcript text in diagnostics.

## Acceptance evidence

For every candidate record code and weight provenance, Korean quality,
pronunciation normalization, first-audio latency, real-time factor, peak RSS,
download size, cancellation, interruption recovery, offline behavior, thermal
state, 10-minute continuity, generated-output rights and deletion behavior.
Provider selection does not pass from a label, simulator build or sample clip.
