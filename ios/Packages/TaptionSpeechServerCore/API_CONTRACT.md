# TaptionSpeechServerCore

This package is the UI-free macOS server boundary for Studio speech analysis.
Final subtitle cues are represented only in the canonical half-open integer
frame domain (`startFrame`, `endFrameExclusive`). The throwing seconds-based
initializer delegates to `TaptionCoreEngine.SubtitleCueFrameSchedule`; it
does not duplicate floor/ceil math.
It does not import WhisperKit, AVFoundation, CoreML, WebRTC, or any Apple UI
framework. A host executable supplies `TaptionSpeechServerRouteAdapter` and
must call the existing Studio routes in this order:

1. `AudioSpeechRegionExtractor` for VAD.
2. `WhisperKitRecognitionRuntime` for Whisper recognition.
3. `WhisperSubtitlePackagingPolicy` followed by
   `SubtitleTimingRefinementPipeline` for packaging and timing refinement.

The adapter is intentionally the only place that knows those implementations.
The pipeline validates request configuration and provenance, preserves the
route output, reports stage progress, and checks cancellation between stages.
Speaker IDs are optional metadata; avatar and speaker decoration are outside
this package.

`TaptionSpeechServerCLI` is a JSONL executable boundary. It accepts one
`TaptionSpeechServerRequest` per line and emits one JSON response per line.
`--preflight` exits with status 2 and reports `runtime_adapter_unavailable`
until a host target links the app-owned runtime adapter. This is intentional:
the standalone package cannot import Studio's internal Swift files or claim
that a different Whisper implementation is equivalent.

`TaptionSpeechAnalysisProvenance` must be populated by the adapter from the
actual engine/model/artifact and commit used for the job. The package never
claims that a substitute model or route is equivalent to Studio.
