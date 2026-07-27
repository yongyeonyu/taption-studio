# Taption 01.05.94 (626)

- Release app version: `01.05.94`
- Document version: `01.05.94-ios`
- App build number: `626`

## NLE exact-seek preview assets

- Generates a reusable seek-optimized H.264 preview for each distinct NLE
  source after ten continuous seconds without timeline interaction.
- Uses a maximum 960-pixel long edge, a 0.2-second GOP, disabled frame
  reordering and the exact source FPS/frame count in the cache identity.
- Rebuilds only the player composition from cached preview assets. Waveform,
  project timing, edits and export continue to use the original source
  composition.
- Pauses background encoding while timeline interaction is active, supports
  cancellation when the project generation changes and bounds the managed
  cache to four entries and 3 GiB.

## Validation target

- Reopen the retained 643-subtitle, two-clip `How-to-Filter...` project after
  preview generation completes.
- Confirm cache reuse and exact immediate release-frame synchronization, then
  compare the AVPlayer exact-seek completion against the 100 ms decoder gate at
  0%, repeated 50% and 100% zoom.

## Current physical evidence

- The cache-miss build 626 run kept all five retained lanes functional with
  zero assertion failures on the 643-subtitle, two-clip project.
- Exact-seek decoder completion remained 194.97–203.50 ms across 0%, repeated
  50% and 100% lanes. This does not pass the 100 ms decoder gate and is not a
  performance acceptance result.
- Preview generation was interrupted before a cache entry could be read back,
  so a cache-hit benchmark remains required.
- App-internal snapshots cannot judge `AVPlayerLayer` pixels. Two physical
  system-compositor UI capture attempts stopped before app launch with
  `Timed out while enabling automation mode`; actual on-screen video output
  therefore remains a separate open gate.
