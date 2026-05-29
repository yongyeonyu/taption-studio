# Apple Speech Auto-Caption Plan

## Goal
- Keep Whisper/local custom STT out of the v1 iPad editor.
- Prefer Apple-managed speech recognition paths that fit the current OS, locale, privacy boundary, and editor workflow.
- Convert finalized speech results directly into the existing `SubtitleSegment` editor model without forcing an `.srt` file round-trip.

## Backend Order
1. `SpeechTranscriber` on iOS/iPadOS 26+ when the locale and device support it.
2. `DictationTranscriber` on iOS/iPadOS 26+ when `SpeechTranscriber` is unavailable for the locale or hardware.
3. `SFSpeechRecognizer` with `requiresOnDeviceRecognition = true` on iOS/iPadOS 18~25 or when newer SpeechAnalyzer modules are unavailable.
4. Server-backed `SFSpeechRecognizer` only after explicit owner approval and privacy copy/App Privacy updates.

## Why This Order
- Apple documents `SpeechTranscriber` as the new long-form, on-device transcription path managed through `SpeechAnalyzer` and `AssetInventory`.
- Apple documents `DictationTranscriber` as the older-device / dictation-style transcriber that still stays on-device, using the same family of models as on-device `SFSpeechRecognizer`.
- Apple documents that `SFSpeechRecognitionRequest.requiresOnDeviceRecognition` only works when `SFSpeechRecognizer.supportsOnDeviceRecognition` is true.
- Apple documents that `SpeechDetector` only works alongside `SpeechTranscriber` or `DictationTranscriber`, so VAD planning can stay in the SpeechAnalyzer branch and does not need a separate third-party dependency for Phase 8.

Official references:
- [Speech framework overview](https://developer.apple.com/documentation/speech/)
- [Bring advanced speech-to-text to your app with SpeechAnalyzer](https://developer.apple.com/videos/play/wwdc2025/277/)
- [DictationTranscriber](https://developer.apple.com/documentation/speech/dictationtranscriber)
- [AssetInventory](https://developer.apple.com/documentation/speech/assetinventory)
- [supportsOnDeviceRecognition](https://developer.apple.com/documentation/speech/sfspeechrecognizer/supportsondevicerecognition)
- [requiresOnDeviceRecognition](https://developer.apple.com/documentation/speech/sfspeechrecognitionrequest/requiresondevicerecognition)
- [SpeechDetector](https://developer.apple.com/documentation/speech/speechdetector)

## Editor Mapping Rules
- Only finalized speech results are promoted into editor subtitles.
- Volatile/intermediate results are reserved for future progress UI and should not overwrite editor rows.
- Each recognized phrase is normalized into one `SubtitleSegment` with:
  - sequential `index`
  - clamped `start`
  - minimum `0.1s` duration
  - trimmed multi-line text
  - optional `speaker`
  - `source` string such as `Apple Speech (ko-KR)` for later review

## Editor Handoff
- Auto-caption import should reuse the current editor/video session instead of forcing a save/open cycle.
- The current video stays loaded.
- Any file-backed subtitle selection (`selectedSrtURL`) is cleared because generated captions are not yet saved.
- Project reference tracks are cleared for the transient auto-caption result.
- The same reset path as `loadSrt` is used for undo/save baseline/history so the imported captions behave like normal editable rows immediately.

## Monetization Decision
- The current build does not expose Apple Speech auto-caption to either Free or `Remove Ads` users.
- `Remove Ads` stays an ad-removal entitlement only and does not unlock Apple Speech auto-caption beta access.
- When Apple Speech auto-caption beta is exposed, it is planned as a separate future `Pro` feature rather than part of `Remove Ads`.

## Non-Goals In This Slice
- No UI button, Speech permission request, or live recording flow yet.
- No VAD-only voice-input flow yet.
