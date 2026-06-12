# Privacy Policy Draft

## Purpose

This is the publishable privacy-policy draft for the current Taption build.
It is written so the final public policy page can be posted at the future
privacy-policy URL without re-inventing the copy during App Store submission.

This draft must stay aligned with:

- `Docs/APP_PRIVACY_DRAFT.md`
- `Docs/ATT_DECISION.md`
- `Docs/SPEECH_PERMISSION_COPY.md`
- the current shipping SDK list

## Draft Policy

### Taption Privacy Policy

Effective date: `2026-05-27`

Taption is a subtitle editor for iPad. The first public release is optimized
for landscape. This policy explains how
the current app handles files, purchases, permissions, and app data.

### 1. What the app does

Taption lets you open subtitle files and video files, edit subtitles on a
frame-based timeline, preview video locally, and save subtitle output through
iOS file export flows.

### 2. Accounts

The current version of Taption does not create user accounts, sign-in
profiles, or cloud sync accounts.

### 3. Files and subtitle content

The app works with subtitle and video files that you choose. In the current
build, subtitle text, video playback state, waveform data, and edit history stay
on your device unless you explicitly save or share output through iOS.

### 4. Purchases

Taption uses Apple StoreKit for the current `Remove Ads` non-consumable
purchase and purchase restore flow. The app does not run a developer purchase
server or upload purchase records in the current version.

### 5. Advertising

The free version may show ad-related UI surfaces. The current build uses the
real Google Mobile Ads SDK and Google UMP SDK for the persistent top banner.
Export-gate ad flows remain placeholders. Before release, this policy must be
checked against the exact SDK privacy disclosures and selected AdMob settings.

### 6. Permissions

Taption may request:

- Photo Library access when you choose a video from Photos
- Speech Recognition permission when you explicitly start a speech feature
- Microphone permission when you explicitly start a live voice-input feature

The app does not request these permissions during basic subtitle opening,
timeline editing, saving, Help viewing, or purchase restore.

### 7. Speech and voice features

The current voice-input flows are user-initiated. In the current build, the app
does not add a developer-controlled cloud speech service or a server-backed
speech fallback.

### 8. Analytics, diagnostics, and crash reporting

The current version does not include third-party analytics, crash-reporting, or
remote telemetry SDKs such as Firebase or Crashlytics.

Development diagnostics may be written locally on the device during testing, but
the app does not upload those local logs in the current build.

### 9. Data sharing

The current build does not upload subtitle text, video, waveform data, voice
audio, or local diagnostics to the developer or third-party services.

### 10. Children

The current App Store submission plan uses an age rating of `4+`. The app is a
file-editing tool and the current build does not include accounts, behavioral
tracking, or social features.

### 11. Policy changes

If the app later adds real advertising SDKs, remote speech processing, cloud
sync, support-log upload, analytics, or crash reporting, this policy must be
updated before that version is distributed.

### 12. Contact

Privacy contact: `support@taption.app`

## Publishing Checklist

- replace the contact placeholder with the final public support email or form
- publish this text on the same public host used for the Support URL and
  Marketing URL
- recheck the draft against the final release binary's SDK list and privacy
  manifests
- update `Docs/APP_PRIVACY_DRAFT.md` if any shipped SDK or permission scope
  changes
