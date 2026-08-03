# TaptionSpeechPolicy API contract

`TaptionSpeechPolicy` is the UI-free source package for deterministic speech
input policies. Its first public contract is `01.00.00`.

The package may use Foundation value types only. It must not import UIKit,
SwiftUI, AppKit, AVFoundation, CoreML, WhisperKit, or the Taption application.
Apple Speech, microphone capture, VAD, model lifecycle, diagnostics, and UI
publication remain owned by the app.

## Public API

- `VoiceInputRecordingQuality`: a per-buffer quality verdict.
- `VoiceInputRecordingQualityPolicy`: deterministic RMS/peak classification.
- `VoiceInputRecordingQualityMonitor`: rolling warning hysteresis for capture
  clients.

The app reaches this package through
`Taption/Core/Release/Speech/VoiceInputRecordingQualityPolicy.swift`. That
adapter preserves the existing app-facing names while keeping capture and
recognition runtime outside the package.
