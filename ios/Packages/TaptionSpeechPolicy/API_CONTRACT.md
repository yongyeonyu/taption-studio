# TaptionSpeechPolicy API contract

`TaptionSpeechPolicy` is the UI-free source package for deterministic speech
input and recognition-selection policies. Its public contract is `01.02.00`.

The package may use Foundation value types only. It must not import UIKit,
SwiftUI, AppKit, AVFoundation, CoreML, WhisperKit, or the Taption application.
Apple Speech, microphone capture, VAD, model lifecycle, diagnostics, and UI
publication remain owned by the app.

## Public API

- `VoiceInputRecordingQuality`: a per-buffer quality verdict.
- `VoiceInputRecordingQualityPolicy`: deterministic RMS/peak classification.
- `VoiceInputRecordingQualityMonitor`: rolling warning hysteresis for capture
  clients.
- `PackagedWhisperRecognitionSTT2RegionalCatalog`: Codable catalog DTO for regional
  candidate slots and required acceptance proofs.
- `PackagedWhisperRecognitionSTT2SelectionPlanner`: app-language-aware, fail-closed
  regional STT2 selection. A regional artifact is eligible only when its
  commercial-use status is `accepted` and every required Boolean proof is
  `true`. Missing, malformed, or false proof falls back. Download/runtime/model
  lifecycle remain app-owned.

The app reaches this package through compatibility adapters under
`Taption/Core/Release/Speech/`. Those adapters preserve the existing app-facing
names while keeping capture, download and recognition runtime outside the
package.
