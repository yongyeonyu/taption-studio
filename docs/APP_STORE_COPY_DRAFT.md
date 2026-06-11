# App Store Copy Draft

## Purpose

This document is the English App Store product-page draft for taption. It
keeps public copy aligned with the current iPad landscape editor while
separating review notes from user-facing metadata.

## Sources Checked

- Apple product page guidance: https://developer.apple.com/app-store/product-page/
- Apple App Metadata Specification: https://help.apple.com/asc/appsspec/en.lproj/static.html
- Checked date: 2026-05-27

## Metadata Limits Used

- App name: 30 characters.
- Subtitle: 30 characters.
- Promotional text: 170 characters.
- Keywords: 100 characters.
- Description: 4000 characters.

## Submission Metadata Draft

- Display Name / App Name: `taption`
- Bundle ID: `com.taption.app`
- SKU: `taption-ios-001`
- Primary Category: `Photo & Video`
- Age Rating: `4+`
- Pricing: `Free`
- In-App Purchase: `Remove Ads` non-consumable
- Current App Privacy label draft: `Data Not Collected`
  - release note: real AdMob/UMP shipping candidate 전에 반드시 privacy label을 재검토한다.

These values describe the current repo decision set. Enter them in App Store
Connect only after the Apple Developer Program/provider path is active.

## Product Page Draft

### App Name

taption

### Subtitle

Frame-Based Subtitle Editor

### Promotional Text

Edit SRT subtitles with a touch-first frame timeline, video preview, waveform,
split, merge, snap, and style controls built for iPad landscape.

### Keywords

subtitles,srt,caption,video editor,subtitle editor,timeline,waveform,iPad,video captions

### Description

taption is a touch-first subtitle editor for creators who need to repair
SRT timing quickly on iPad.

The first public release is optimized for iPad landscape so the editor,
player, waveform, ruler, playhead, and segment timeline stay visible together
during timing work.

Open a subtitle file, a video file, or a matching SRT and video pair. taption
keeps the subtitle editor, video preview, waveform, ruler, playhead, and
segment timeline synced by frame so timing edits feel like a lightweight video
editing tool.

Built for touch and Apple Pencil:
- Pan and pinch the timeline from a dedicated trackpad area.
- Drag arrows to trim start and end frames.
- Use diamond handles for connected subtitle boundaries.
- Snap subtitle edits to nearby segment edges.
- Split a subtitle from the playhead, then divide the original text in the popup.
- Merge subtitles or delete a covered subtitle with explicit proposal actions.
- Double-tap text when keyboard editing is needed.

The black neon interface is designed for long editing sessions, fast scanning,
and precise frame-based corrections. Style controls let you preview subtitle
text, border, shadow, and background settings before export.

taption uses a persistent one-line top banner in the free version. The free
version may also show ads around Help and export gates. Remove Ads is planned
as a one-time purchase that hides banner ads and skips short save, interstitial,
rewarded, and export-gate ads.

taption keeps user-selected subtitle and video files on device unless the
user shares or saves output through iOS.

## Review Notes Draft

- The current build is an on-device SRT subtitle editor for iPad.
- Public release scope is `iPad only` and `landscape only`.
- Open File accepts SRT, supported video files, matching same-basename SRT/video
  pairs, and staged desktop `.aissproj` editable `final.srt` tracks.
- Current user-visible export saves edited SRT through the iOS document exporter.
- Free SRT save uses a short export ad gate placeholder before the document
  exporter. Remove Ads skips the gate.
- Video export and subtitle-plus-video export are designed to use 30-second
  rewarded ads in the free plan when those outputs are enabled.
- Planned Apple Speech auto-caption beta is not user-visible in the current
  build and is intended as a separate future Pro feature, not part of Remove
  Ads.
- Ads must not interrupt playback, dragging, Apple Pencil split, text editing,
  or active rendering.
- The app does not upload user media, subtitle text, waveform data, or local
  diagnostics in the current build.

## Screenshot Captions Draft

- Edit SRT subtitles on a frame-based timeline.
- Trim segments with arrows, diamonds, snap points, and trackpad zoom.
- Pull the playhead down to split timing before dividing subtitle text.
- Keep video preview, waveform, editor, and playhead in sync.
- Style subtitle overlays with touch-friendly controls.
- Open matching subtitle and video files together.

## Screenshot Shot List Draft

Use the captions above with these six source surfaces when the final App Store
PNG set is refreshed:

1. Subtitle editor + video preview + waveform + global timeline overview
2. Arrow and diamond boundary editing on the segment track
3. Playhead split workflow with text-division popup
4. Save summary / direct save / numbered `Save As` flow
5. Style panel with subtitle preview controls
6. Same-basename subtitle + video open flow

Refresh the final App Store-sized PNG exports after the latest iPad manual QA
pass so the screenshots match the shipping UI exactly.

## Release Notes

- Do not mention enabled video burn-in export on the public product page until a
  user-visible AVFoundation export engine is connected and manually verified on
  iPad.
- Keep public copy in English for the global App Store target.
- Recheck metadata limits in App Store Connect before the final upload.
- Keep the bundle display name, App Store app name, and `AppUIStrings.editorTitle`
  aligned as `taption`.
- Support/Marketing/Privacy page structure and publishable draft copy now live
  in `Docs/SUPPORT_MARKETING_URL_DRAFT.md` and `Docs/PRIVACY_POLICY_DRAFT.md`.

## Public Support/Marketing/Privacy URLs (Prepared)

- Marketing URL: https://www.taption.app
- Support URL: https://www.taption.app/support
- Privacy URL: https://www.taption.app/privacy
