# Taption 01.05.95 (627)

- Release app version: `01.05.95`
- Document version: `01.05.95-ios`
- App build number: `627`

## NLE seek-preview cache hardening

- Invalidates a seek-preview cache entry when a file source's byte size,
  modification time or duration changes.
- Removes partial, corrupt, missing and empty cache entries and stages each
  completed preview atomically before publishing its metadata.
- Normalizes preview audio to stereo 48 kHz PCM before AAC encoding and removes
  temporary output after success, failure or cancellation.
- Deduplicates generation for clips that share one Photos source while keeping
  waveform and export compositions on their exact original assets.
- Records eligible/cached clip and source counts, miss reasons, request
  outcomes, media sample counts, encode time, output size and player cache
  activation in runtime and physical-test evidence.

## Offline validation

- Real MP4 integration coverage verifies exact valid video-frame count, source
  FPS and duration, GOP spacing, disabled frame reordering, audio/video decode
  and playable cached output.
- Focused simulator coverage also verifies source-revision invalidation,
  partial/corrupt cleanup, entry/byte eviction, cancellation cleanup, shared
  source deduplication and player-only cache substitution.
- Focused simulator tests passed `13/13` in
  `ios/Reports/Tests/nle-seek-preview-hardening-627-r4-20260727.xcresult`.
- Version validation, the representative local fixture check and the generic
  iOS build passed.

## Remaining physical validation

- The iPad was locked and unavailable while this build was prepared. No build
  627 install, readback, visible preview-pixel check, cache-hit measurement or
  240 Hz acceptance claim has been made.
- After unlock, install and read back build 627, let generation finish, reopen
  the retained 643-subtitle two-clip project, confirm a cache hit and repeat the
  0%, repeated 50% and 100% zoom lanes.
