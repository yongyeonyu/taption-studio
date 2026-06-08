# Project: Taption iOS Optimization and Build Verification

## Architecture
- Swift-based iPad application.
- `DeviceResourceManager` handles device classification (low, medium, high performance tiers) and supplies hardware-dependent configurations.
- `VideoPreviewPerformancePolicy` reads resource profiles to dynamically adjust player buffer durations and waveform delays.
- UI elements in `Taption/UI/Release/` render player panels and timeline canvases using these performance profiles.

## Milestones
| # | Name | Scope | Dependencies | Status |
|---|------|-------|-------------|--------|
| 1 | R1: Unused Variables Cleanup | Remove unused `palette` in `SubtitleGlobalCanvasView.swift`, `previousMuted` in `VideoPlayerPanelView.swift`, and `bottomBorderExtension` in `VideoTimelinePanels.swift`. | None | DONE |
| 2 | R2: Performance Profiling Tuning | Update high-tier configurations in `DeviceResourceManager.swift` and `VideoPreviewPerformancePolicy.swift` as requested. | None | DONE |
| 3 | R3: Verification and Clean Build | Update assertions in `DeviceResourceManagerTests.swift`, run tests, and run a clean build of `Taption` scheme for iOS destination. | M1, M2 | DONE |

## Interface Contracts
### Performance Profiling Configurations
- `DeviceResourceProfile.preferredForwardBufferDuration` is reduced to `0.0` for high performance tier.
- `DeviceResourceProfile.waveformExtractionPointsPerSecond` is increased to `120` for high performance tier.
- `DeviceResourceProfile.waveformExtractionFrameStride` is reduced to `1` for high performance tier.
- `VideoPreviewPerformancePolicy.deferredWaveformSpeechRegionLoadDelayNanoseconds` is reduced to `0` for high performance tier.

## Code Layout
- `Taption/UI/Release/SubtitleGlobalCanvasView.swift` - Subtitle global timeline canvas view.
- `Taption/UI/Release/VideoPlayerPanelView.swift` - Video playback panel and overlay controls view.
- `Taption/UI/Release/VideoTimelinePanels.swift` - Timeline tracks and main trackpad control panel view.
- `Taption/Core/Common/Utilities/DeviceResourceManager.swift` - Hardware resources and performance profile manager.
- `Taption/UX/Release/VideoPreviewPerformancePolicy.swift` - Video preview tuner.
- `TaptionTests/Core/DeviceResourceManagerTests.swift` - Unit tests for DeviceResourceManager.
