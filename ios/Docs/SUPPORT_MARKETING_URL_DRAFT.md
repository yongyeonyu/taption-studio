# Support And Marketing URL Draft

## Purpose

This document prepares the public-facing content and path plan for the App Store
`Support URL` and `Marketing URL` fields. It is currently prepared against the
owner domain `taption.app` and can be directly published once the web pages are
created.

## Current Status

- current repo decision set:
  - product name: `taption`
  - bundle ID: `com.taption.app`
  - current App Store metadata owner: `Core/AppStore/AppStoreProductPageCopy.swift`
- missing external owner inputs:
  - host: `taption.app`
  - support contact email: `support@taption.app`
  - optional legal/company display name for the footer

Until the pages are published, this document acts as the prepared page copy with
final paths already aligned to the target host.

## Recommended Final Paths

Use these path shapes once the owner chooses the public host:

- Marketing URL: `https://www.taption.app`
- Support URL: `https://www.taption.app/support`
- Privacy Policy URL: `https://www.taption.app/privacy`

Keep the product slug aligned to the root domain or taption subpath.

## Marketing URL Page Draft

### Page Goal

Explain what taption currently does without overstating hidden beta or
future export capabilities.

### Required Sections

1. Product name: `taption`
2. One-sentence summary:
   `A touch-first frame-based subtitle editor for SRT and video timing repair on iPad landscape.`
3. Current features:
   - open subtitle files, video files, or matching same-basename pairs
   - edit subtitle timing and text on a frame-synced timeline
   - use waveform, ruler, playhead, arrows, and connected diamond boundaries
   - save directly to the current SRT or create numbered `Save As` copies
   - inspect detailed `Video Info` metadata
   - use temporary Voice placeholder, live speech fill, and current live voice capture workflow
4. Monetization summary:
   - free app with a real AdMob top banner and placeholder export-gate ad surfaces in the current build
   - `Remove Ads` is the first non-consumable purchase
   - future Apple Speech auto-caption beta is planned as a separate `Pro` feature
5. Privacy summary:
   - subtitle and video editing stay on device in the current build
   - current App Privacy label draft still says `Data Not Collected`, but this must be rechecked before any AdMob-enabled release candidate
6. Links:
   - Support
   - Privacy Policy

### Draft Page Copy

#### Headline

`taption`

#### Supporting copy

`taption is a touch-first subtitle editor for creators who need fast SRT timing repair on iPad.`

#### Body

`Open a subtitle file, a video file, or a matching SRT and video pair. taption keeps the subtitle editor, video preview, waveform, ruler, playhead, and segment timeline synced by frame so timing edits feel precise without moving to a desktop editor.`

`The current app focuses on frame-based subtitle editing, direct save plus numbered Save As, detailed video metadata, and touch-first segment editing. Current voice workflows stay bounded to user-initiated placeholder creation, live speech fill, and the existing live voice capture flow.`

`taption keeps subtitle and video work on device in the current build unless you explicitly save or share an exported file through iOS.`

## Support URL Page Draft

### Page Goal

Give App Store reviewers and users a stable support destination that explains
what the app does, how to get help, and what information should be included in
a support request.

### Required Sections

1. Product name and version line:
   - `taption`
   - `Current release baseline: 00.00.04`
2. Short support summary:
   - `Help for opening files, editing subtitles, saving SRT output, voice input, and purchase restore on iPad.`
3. Contact section:
   - owner support email or support form URL is still required
4. Self-service topics:
   - opening subtitle/video files
   - same-basename file pairing
   - direct save vs `Save As`
   - `Remove Ads` purchase and restore
   - permission help for Speech Recognition and Microphone
5. Troubleshooting checklist:
   - app version
   - device model and iOS version
   - subtitle/video file type
   - whether the issue happens during open, edit, save, or voice input
6. Privacy note:
   - ask users not to send private media unless the owner later adds a secure
     support-upload flow

### Draft Support Copy

#### Intro

`taption support covers subtitle file opening, timeline editing, SRT save and export flows, purchase restore, and the current voice-input features.`

#### Contact placeholder

`Support contact: support@taption.app`

#### Troubleshooting prompt

`When you contact support, include the app version, iPad model, iPadOS version, and the step where the issue happened. For example: opening files, editing timing, saving SRT, or using voice input.`

#### Purchase help

`Remove Ads is the current non-consumable purchase. If a purchase does not appear, use Restore Purchases first and then contact support with the product name and device details.`

#### Permission help

`Speech Recognition and Microphone permission are requested only when you explicitly start a voice-input action. If access is denied, enable the permission in Settings and reopen the feature.`

## Release Checklist For These URLs

- choose a public host or domain
- replace `support@taption.app` with owner-specific mailbox if needed
- publish Marketing, Support, and Privacy pages on the chosen host
- verify the live pages open on iPad and desktop/mobile browsers
- copy the final public URLs into App Store Connect
- update this document and `ACTION_ITEMS.md` if the final host path changes
