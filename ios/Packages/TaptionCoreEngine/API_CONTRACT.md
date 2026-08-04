# TaptionCoreEngine public API contract

`TaptionCoreEngine` is the UI-free Swift Package boundary for deterministic
frame, interval, subtitle-editing, interaction-budget, cache-allocation,
waveform and playback policy calculations. It must not import UIKit, SwiftUI,
AppKit, AVFoundation, CoreMedia, or the application target.

## Contract version

`TaptionCoreEngineVersion.current` is the package contract version. It is
independent from `AppVersion` and from the app's release/build number. The
canonical Git tag is `engine-v<version>`, for example `engine-v01.00.00`.
Create or move that tag only after the corresponding package API and focused
tests have landed on the integration branch.

The version is bumped when a public symbol, signature, default, semantic
guarantee, or package boundary changes. Internal implementation and compatible
performance improvements do not require a version bump.

## Supported public surfaces

- `TaptionCoreEngineVersion`: contract version and canonical tag name.
- `WaveformPeakResult`: immutable, `Equatable`, `Sendable` waveform result.
- `WaveformPeaks`: peak reduction, normalization and display downsampling.
- `WaveformPeakPersistenceCapPolicy`: persisted-peak byte and cap policy.
- `PlaybackRefreshRatePolicy`: display cadence normalization and observer rate
  policy.
- `FrameRoundingMode`, `FrameTimeRate`, `FrameTimeQuantizer`: exact rational
  frame-rate and Foundation-time conversion. CoreMedia conversion remains in
  the app adapter.
- `TimelineIntervalIndex`: immutable frame-domain overlap and point queries.
- `InteractionFrameBudgetPolicy`: synchronous work, presentation and stall
  budget calculations.
- `AdaptiveCacheConsumer`, `AdaptiveCacheCategory`,
  `AdaptiveCacheByteAllocationPolicy`: deterministic cache-byte partition and
  retained-LOD selection. The live resource governor remains in the app.
- `SubtitleRippleTimingPolicy`: frame-exact whole-segment ripple move
  calculation.
- `SubtitleDragFrameSmoother`: frame-domain drag jitter filtering profiles.
- `SubtitleSnapFrameCandidateProtocol`, `SubtitleSnapFrameCandidate`,
  `SubtitleSnapFrameResult`, `SubtitleFrameSnapping`: raw frame/kind DTO seam,
  magnetic snap lookup and candidate deduplication. Subtitle, VAD, cut and
  project-model candidate generation remains in the app adapter.
- `SubtitleTimelineStaticSurfaceCarryOverPolicy`: deterministic static-raster
  carry-over adoption rule and per-role carry-over byte budget across a lane
  host swap. The bounded carry-over store, the raster images and the host
  lifecycle remain in the app.

Callers should use these types directly and keep media extraction, cache
storage, live resource reads, logging, display rendering, AVPlayer, CoreMedia,
subtitle/VAD/project candidate generation and feature-store ownership in the
app adapters. The app adapters are source-compatible migration seams, not
additional package API declarations.

## Compatibility rules

The package test target includes client-facing tests that import the module
without `@testable`. A public API change is incomplete until those tests and
the package's own focused test suite pass. `WaveformPeakResult` is `@frozen` so
its stored-value layout is stable for clients; adding stored properties requires
a contract review and version bump.

## Frozen XCFramework distribution

The local Swift package source remains Taption's canonical app integration.
`ios/Scripts/build_taption_core_engine_xcframework.sh` provides an explicit
distribution artifact for a consumer that needs the frozen public contract; it
does not alter `taption.xcodeproj` or silently replace the app's source-package
dependency.

Run the script with `--verify` to emit arm64 iOS device and simulator slices,
library-evolution module interfaces, and a typecheck of
`TaptionCoreEngineBinaryConsumer.swift` against each generated binary slice.
The artifact records its contract version, `engine-v<version>` tag, and source
revision in each framework's metadata. The contract tag must exist before a
binary is emitted; the embedded source revision identifies the exact source
that produced that artifact.

Only the public surfaces listed above may be consumed from the binary. A new
or incompatible public API requires a contract review, version/tag update, and
a newly generated artifact. The binary contract version remains independent
from the installable app version and build number.
