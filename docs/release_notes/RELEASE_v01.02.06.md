# RELEASE v01.02.06

Release app version: `01.02.06`
Document version: `01.02.06-ios`
App build number: `238`

## Changes

- Replaced the compatibility export fallback with an explicit Apple reader/
  writer mux: HEVC samples are passed through unchanged and decoded WebM audio
  is encoded as AAC.
- Retains the concurrent libVLC VP8/VP9 video and Opus-audio decode pipeline
  introduced in build 237.

## Validation

- Build 237 proved both decoders and mux execution reached `0.95`, but its
  export-session output failed the HEVC contract and was not promoted.
- Corrected generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-generic-debug-237-r2.log`).
- Connected-iPad VP8/VP9 execution: pending.
