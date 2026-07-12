# RELEASE v01.02.07

Release app version: `01.02.07`
Document version: `01.02.07-ios`
App build number: `239`

## Changes

- Pumps HEVC video and PCM audio samples into the Apple writer concurrently so
  interleave backpressure cannot stall either track.
- Adds a fail-closed 15-second per-track writer-stall timeout.

## Validation

- Build 238 identified the sequential mux backpressure stall and was not
  promoted.
- Corrected generic iOS Debug build: PASS
  (`ios/Reports/Logs/webm-transcode-generic-debug-238-r3.log`).
- Connected-iPad VP8/VP9 execution: pending.
