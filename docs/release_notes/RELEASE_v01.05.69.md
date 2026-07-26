# Taption 01.05.69 (601)

- Release app version: `01.05.69`
- Document version: `01.05.69-ios`
- App build number: `601`

## Exact terminal scrub and bundled notices

- Keeps exact-frame drag and release behavior while allowing the final scrub
  request to preempt an obsolete in-flight preview decode.
- Reuses an in-flight seek when it already targets the same frame and
  tolerance.
- Bundles named license and patent notices for Argmax OSS / WhisperKit 1.0.0,
  its swift-transformers-derived code, downloaded OpenAI Whisper model
  resources, libfvad, WebRTC audio processing, dav1d, libwebm, libvpx, and
  Opus.
- Documents that the shipping speaker-diarization engine is first-party and
  downloads no third-party diarization weights.
- Adds an artifact audit that fails when any required named notice is absent
  from the built app.
