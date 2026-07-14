# RELEASE v01.02.31

Release app version: `01.02.31`
Document version: `01.02.31-ios`
App build number: `263`

## Changes

- Isolates partial and final waveform presentation snapshots in a leaf-owned
  observable store so waveform loads no longer invalidate the root editor model
  and its sibling SwiftUI surfaces.
- Preserves the existing off-main waveform cache preparation, visible-range LOD
  window, 120Hz display contract, detached NLE composition build and
  partial-waveform cut-analysis readiness path.
- Registers AI Subtitle Studio LoRA policy `1.1.0` as metadata-only candidate
  while retaining active runtime and Help policy `1.0.0` / `c32ba642…`.
  Candidate promotion and runtime auto-replacement remain fail-closed.

## Validation

- Connected-iPad focused waveform leaf-isolation, partial/final load, Help active
  policy, NLE composition and frame-grid tests PASS.
- On the 30-minute / 1,000-subtitle fixture, STT-prewarm heartbeat p95/max fell
  from `58.21/97.13 ms` to `45.24/74.77 ms`; analyzer failures are empty.
- Dense-playback post-waveform CPU p50/p95/max is `40.4/59.6/59.6%`, display and
  observer remain `120Hz`, dropped frames are `0`, and pressure stays normal.
- P2 current-device clip-delete composition build is detached; total wall time is
  `55 ms` while main-actor apply is `2 ms`. P3 cut analysis starts `7–14 ms`
  after first partial waveform, before the final waveform arrives.
- Candidate source, truth batch, high bundle and retrieval index SHA-256 values
  match the AI handoff. Swift package parity/segregation tests PASS; active
  runtime remains release eligible and candidate remains ineligible.
- Generic/Release builds and connected-iPad Release install/launch/readback PASS.
  Archive/export/upload PASS; IPA SHA-256
  `48300c1838c9decfb3c0fc68eabe2d32e25aad05f8998d14121b5c66bbc26ba7`.
  App Store Connect is `VALID / INTERNAL_ONLY`, delivery UUID
  `20243e51-a8a0-4284-ae70-8e714fc83b32`.
- TestFlight remains internal-only; public App Store distribution remains on
  the existing legal/product HOLD.
