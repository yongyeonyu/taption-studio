# TaptionCoreEngine public API contract

`TaptionCoreEngine` is the UI-free Swift Package boundary for deterministic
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

Callers should use these types directly and keep media extraction, caching,
logging, display rendering, AVPlayer, CoreMedia and feature-store ownership in
the app adapters. The app adapters are source-compatible migration seams, not
additional package API declarations.

## Compatibility rules

The package test target includes client-facing tests that import the module
without `@testable`. A public API change is incomplete until those tests and
the package's own focused test suite pass. `WaveformPeakResult` is `@frozen` so
its stored-value layout is stable for clients; adding stored properties requires
a contract review and version bump.
