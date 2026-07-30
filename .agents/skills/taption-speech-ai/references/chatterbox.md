# Chatterbox candidate contract

Chatterbox is retained P2 research, not a shipping route.

- Pin Resemble AI's official upstream revision and preserve the MIT notice and
  PerTh watermark.
- Present voice learning as explicit local voice-profile enrollment from a
  consented recording, not device-side training.
- Keep reference audio and derived conditioning local by default. Provide
  preview, rename, re-record and irreversible delete.
- Put the runtime behind `VoiceSynthesisEngine`; do not embed an unsupported
  Python/PyTorch runtime.
- Gate Nano and Multilingual models separately for language support, download
  size, latency, peak RSS, thermal behavior and oldest-device support.
- Install successful output through the existing
  `VoiceScriptRecordingArtifact` path without changing subtitle text or timing.
- Require focused lifecycle, consent, deletion, reopen and export tests plus
  physical iPad/iPhone quality and interruption proof before exposure.
