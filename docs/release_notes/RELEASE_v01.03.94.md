# Taption 01.03.94 (426)

- Release app version: `01.03.94`
- Document version: `01.03.94-ios`
- App build number: `426`
- Bundle identifier: `com.taption.app`

## Scope

- Clean `main` USB iPad installation checkpoint carrying the PR20 D3 retained-playhead scrub route plus the bidirectional exact zoom-sweep benchmark.
- The D3 source change is a pure subtraction: during an intermediate global-canvas scrub-preview publish the retained `TimelineRenderSpine` CALayer leaf moves the playhead, so the `localPlayheadFrame` `@State` write is skipped and `TimelineViewportCanvas.body` does not re-evaluate per input. The committed frame still lands once on release, and the spine-off A/B lane keeps the legacy `@State` path.
- The DEBUG-only benchmark now sweeps BOTH real toolbar directions — every `zoomIn()` step from fit to maximum (22 scales) and every `zoomOut()` step from maximum back to fit (22 scales) — driving a real global-canvas intermediate scrub at each scale and failing closed unless both direction sequences and counts are exact.

## Verification

- Exact-head generic iOS build, simulator build-for-testing, connected USB iPad install/launch, and installed metadata readback are required before pushing this checkpoint.
- The bidirectional 22-step warm latency, ≥50% Canvas body-eval A/B reduction, and mid-scrub root-publish contract remain physical-device runtime gates owned by Dex; build/install proof does not close them.
- Runtime behavior and the open PR performance gates remain separate from build/install proof.
