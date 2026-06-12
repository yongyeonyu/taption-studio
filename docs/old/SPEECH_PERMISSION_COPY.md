# Apple Speech Permission Copy

## Purpose

This document is the permission-copy source of truth for Apple Speech
auto-caption planning and the current live voice-input placeholder-fill flow.
It defines the English purpose strings, review notes, and UX boundaries used by
the current build.

## Apple Requirements Checked

- `NSSpeechRecognitionUsageDescription`: Apple documents this key as the
  message that explains why the app requests to send user data to Apple's speech
  recognition servers.
- Apple says apps should add `Privacy - Speech Recognition Usage Description`
  before using Speech framework APIs and call speech authorization only when the
  feature is about to be used.
- `NSMicrophoneUsageDescription`: required when the app uses the device
  microphone.
- Checked date: 2026-05-26.

## Info.plist Purpose String Drafts

Use these exact English strings for the current Apple Speech and live voice
input implementation.

### `NSSpeechRecognitionUsageDescription`

`Taption uses Apple Speech to turn selected audio into editable subtitle text.`

### `NSMicrophoneUsageDescription`

`Taption uses the microphone only when you choose voice input or live dictation for a subtitle segment.`

## Review Notes Draft

- Apple Speech auto-caption should request Speech Recognition permission only
  when the user starts an auto-caption flow.
- Microphone permission is requested only for user-initiated voice input or live
  dictation, not for opening existing video files.
- Existing video-file transcription should not request Microphone permission
  unless the implementation records new live audio.
- When Apple Speech is enabled, selected speech audio may be processed by Apple
  speech recognition services unless an on-device recognition path is available
  and selected.
- The current editor build requests Speech Recognition and Microphone
  permission only when the user starts live voice input for a selected
  `Voice input pending` placeholder segment.
- The current live placeholder-fill path requires on-device recognition; if
  on-device recognition is unavailable, the app reports that state instead of
  silently falling back to a network-backed path.

## UX Rules

- Request Speech Recognition permission only after the user taps an
  auto-caption or live speech-to-text control.
- Request Microphone permission only after the user taps a live voice-input or
  live-dictation control.
- Do not ask for either permission during basic SRT/video opening, playback,
  waveform extraction, timeline editing, save, Help, or Remove Ads purchase.
- If permission is denied, keep the editor usable and show an English status
  message that asks the user to enable permission in Settings.

## App Privacy Draft Delta

The current editor build includes the real top-banner ad SDK, so do not reuse
the placeholder-ad `Data Not Collected` answer for release. Subtitle content,
microphone audio, and speech diagnostics still should not be uploaded to
developer or third-party services by the speech flow.

With the current live voice-input path, recheck App Store Connect App Privacy
answers for:

- Audio Data or User Content if speech audio is transmitted or made available to
  Apple speech recognition services beyond the current on-device-only boundary.
- Diagnostics only if speech-related logs are uploaded, which is not planned.
- Microphone permission if voice input or live dictation records new audio.

## Implementation Gate

The current build already includes the Speech/Microphone purpose strings and
requests runtime permission only from the live placeholder-fill flow. Keep that
scope narrow: do not request either permission during file open, playback,
timeline editing, save, Help, or Remove Ads purchase, and do not add a
network-backed speech fallback without updating privacy/review docs first.
