# Taption 01.05.60 (592)

- Release app version: `01.05.60`
- Document version: `01.05.60-ios`
- App build number: `592`

## Sudden editor slowdown

- Fixes the physical-iPad memory governor classifying healthy headroom as
  warning or critical. The attached 8 GB iPad log still had 1.63–1.87 GB
  available and Taption used only 302–347 MB, but desktop-sized absolute
  thresholds repeatedly reduced the editor to the low tier, shed warm caches
  and restarted work. Periodic sampling now uses conservative iOS-scaled
  ratios and real kernel/application memory warnings remain authoritative.
- An unavailable `host_statistics64` sample can no longer manufacture a
  critical-pressure state from zero bytes. Future budget-transition records
  identify kernel, application and periodic-sample sources and include the raw
  available-memory and resident-memory values.
- A warning trims only the oldest half of waveform and speech-region memory
  caches. Critical pressure still cancels in-flight work and purges all caches.
- Timeline input diagnostics no longer become the workload they measure. The
  attached package contained 1,410 full editor traces averaging 4.38 KB each,
  or 6.18 MB, with two full state snapshots around many scrub callbacks.
  Intermediate traces now use a compact 10 Hz sample; final interaction truth
  is always retained.
- Pinch-scale mutation logging is removed from the touch-rate property setter.
  Frame-to-X cache diagnostics are rate-limited without delaying the actual
  O(1) cache update or any visible frame.
- Main-thread stall attribution now measures observed busy run-loop passes
  only. Time spent holding a finger while the run loop sleeps is excluded.
- Subtitle-editor exact row indexing now performs its 250 ms cancellation gate
  before mapping the full subtitle document. Obsolete panel widths no longer
  map all 648 subtitles on the main actor before their tasks are cancelled.

## Timeline and subtitle presentation

- Playback, direct drag and touch-widget navigation keep the complete playhead
  fixed at the shared center X while ruler, waveform, clips, subtitle segments,
  subtitle text, video preview and subtitle-editor focus advance from the same
  project frame.
- Normal-mode navigation uses a retained virtualized subtitle transcript.
  The focused row and surrounding rows move together, remain centered during
  and after drag, and hand off the exact release-frame selection without a
  flash or double highlight.
- Subtitle fill, text and neutral borders remain resident in bounded
  GPU-backed pages. Selection, overlap, trim and editing chrome stay as thin
  dynamic layers, so text and outlines do not disappear during movement.
- The experimental translated `UIHostingController` route remains disabled
  because model-layer transforms did not prove visible pixels. The shipped
  retained route uses the physically proven isolated content translation and
  retains a complete SwiftUI fallback.
- AVPlayer preview seeks pause once per scrub session and coalesce to the
  newest frame on a user-interactive serial queue. Repeated pause/display-link
  teardown is removed from intermediate decoded frames.
- Intermediate scrub seeks and finger-up use the same exact frame request.
  Finger-up reuses an identical in-flight decode instead of cancelling it and
  issuing the same random seek a second time.
- Adjacent cuts that remain continuous in the same source and at the same
  playback rate stay as separate editable clips but share one continuous
  AVComposition video segment. Scrubbing near an ordinary cut no longer forces
  the decoder through an artificial media boundary.
- The video-panel `ㄴ` resize handle immediately updates the retained
  playhead-tail origin and height in both normal and edit modes.

## Editor UI corrections

- Restores CANVAS button interaction and keeps outside-tap dismissal in four
  disjoint regions that never cover the menu.
- Bottom status messages use three fixed non-overlapping lines. The newest
  message appears at center and older messages move upward.
- Subtitle-editor delete chrome appears only on the selected row; the visible
  circle and X are 20% smaller while retaining the touch target.
- Gap rows no longer receive selection fill during timeline navigation.
- Software-keyboard editing keeps the existing row text position and presents
  only the edit caret rather than vertically duplicating or recentering text.
- Subtitle-editor filename, count, warning details, linked warning font size,
  search/close sizing and marker previews follow the current editor layout.
- Clip delete controls stay above the playhead tail, clip titles start after
  trim arrows, and playback controls remain centered on the touch widget.
- Bottom menus, marker actions, time/frame editing, split-popup dismissal,
  project menus and keyboard shortcut help retain English/Korean localization.

## Project, waveform and export integrity

- Native project opening restores saved waveform assets instead of starting a
  fresh decode when the valid project cache exists.
- Project cards retain ten evenly sampled thumbnails plus title, saved date,
  project location and video location. Import accepts folders and reports
  `Project is empty.` for an invalid or empty project folder.
- Subtitle overlay export keeps CoreText's coordinate flip local to the text
  rectangle, producing upright non-mirrored subtitles.
- Physical actual-project validation uses the retained
  `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide` project, its 643
  non-empty subtitles, two clips and real Photos-backed media. Synthetic black
  media is not accepted for the final 0/50/100% interaction gate.
