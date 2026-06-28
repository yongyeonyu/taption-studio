# Handoff Report — AV1HEVCTranscodingService AV1 Engine Split Risk Audit

`DEX_REVIEW_READY`

## 1. Observation
- Static analysis was performed on [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift) to assess architectural risks when splitting its various internal transcoders (`AV1ReaderWriterHEVCTranscoder`, `AV1ImageGeneratorHEVCTranscoder`, `AV1VLCVideoOnlyHEVCTranscoder`, and `AV1VLCFrameWriterContext`) into separate dedicated files.
- The service acts as a centralized facade managing AVFoundation direct/composition tracks, software asset reader/writer fallbacks, frame generator fallbacks, and VLC media player software decoding fallback pipelines.

## 2. Logic Chain
- **Access Control & Encapsulation Leakage**:
  - Currently, all configurations (`AV1HEVCReaderWriterConfiguration`, `AV1HEVCVLCConfiguration`) and transcoders are scoped to the same file (`private` or `fileprivate`).
  - Splitting them into separate files will force access level promotions. Promoting them to `public` blindly leaks internal decoding configuration details. They must strictly remain at `internal` visibility to enforce encapsulation inside the media processing submodule.
- **CLibVLC C-Style Callback Visibility & Thread Safety**:
  - `AV1VLCVideoOnlyHEVCTranscoder` relies on C-style callback hooks (`av1VLCFormatCallback`, `av1VLCCleanupCallback`, `av1VLCLockCallback`, `av1VLCUnlockCallback`, `av1VLCDisplayCallback`) marked `nonisolated` to handle VLC player threads.
  - VLC's internal threads bypass Swift's default actor/thread isolation model. When these callbacks are moved out of the monolithic file, their reference lifecycle pointers (`Unmanaged.fromOpaque` conversions targeting `@unchecked Sendable` `AV1VLCFrameWriterContext`) must be kept encapsulated to prevent manual retain-count/releasing memory corruption or race conditions on the decoding frame pools.
- **Cancellation Propagation Loss**:
  - `AV1ReaderWriterHEVCTranscoder` and VLC-based decoders poll `Task.isCancelled` via `throwIfCancelled()` inside their write loops.
  - Moving these transcoders to external structures risks breaking the clean cancellation chain if the parent asynchronous task context's cancellation is not properly handled within asynchronous blocks, or if `AV1VLCFrameWriterContext.requestCancellation()` is not reliably cleanup-called in the calling service's `defer` blocks.
- **Failure Context Object De-synchronization**:
  - The transcoder functions return specific system domain error codes (e.g., `-60` through `-77`) for localized failures.
  - An engine split might result in error objects being genericized, preventing `AV1HEVCTranscodingService.lastFailureContext` from recording precise `errorCode` and `errorDomain` values.

## 3. Caveats
- This is a static code review and architectural analysis. No source code changes or functional patches are applied.
- All testing and compilation status remains clean on the current branch.

## 4. Conclusion
- Splitting `AV1HEVCTranscodingService.swift` into modular engine files is structurally viable but requires:
  1. Enforcing strict `internal` module visibility (no `public` keywords for transcoders and configuration DTOs).
  2. Encapsulating C-style VLC callbacks and their pointer conversions to prevent thread-safety decay or memory leaks.
  3. Ensuring that cancellation checking via `throwIfCancelled()` is propagated down to the low-level loops.
  4. Preserving the exact error throwing contract to ensure telemetry/failure tracking remains unbroken.

## 5. Verification Method
- Execute clean simulator build:
  ```bash
  xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
  ```
- Run the full media test suite:
  ```bash
  xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -quiet
  ```
