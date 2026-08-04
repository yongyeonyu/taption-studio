# Taption 00.00.27 (28)

- Release app version: `00.00.27`
- Document version: `00.00.27-ios`
- App build number: `28`

This candidate removes the frame-zero playhead corruption on edit-mode entry,
lands owner batch round one across the editor chrome, and replaces the accent
palette with the fifteen-theme premium set. Source FPS, frame boundaries,
subtitle timing, project data and export output remain unchanged.

## Fixed

- Rejected the paused time-zero tick a video-player re-attachment emits during
  the edit-mode remount. Adopting it recentered every timeline lane on frame 0
  (contentOffsetX +viewportWidth/2) and painted the document's intro subtitles
  over the current window until the next scrub; a deliberate jump to the start
  still lands through the committed-frame path.
- Kept the whole-move contract intact: the moving segment keeps its live-
  position diamonds while canonical chrome hides; an over-broad host-side
  selection suppression was reverted under the retained-surface tests.

## Changed (owner batch 2026-08-04)

- Silence editor rows drop the "Row"/"Cap" pills for one red "+" that converts
  the silence into a subtitle through the existing New-subtitle placeholder
  path, mirrored on the scrub-time retained surface.
- The Project popup rises bottom-up from its menu with the shared Canvas card
  chrome; the Learning popup leaves its UIKit sheet and presents through the
  same in-canvas overlay family as every other popup.
- Timeline subtitle and clip arrows gain the shared 1.2 pt corner rounding on
  the retained CAShapeLayer surfaces, matching the SwiftUI fallback shape.
- The voice speech panel pins to the opposite edge of the special-button
  column and its width now reserves the column's span.
- The iCloud log alert reads as a background completion and the upload
  monitor follows the transfer for up to two minutes, recording the terminal
  state.
- The accent system is rebuilt as fifteen themes: Obsidian Gold (default),
  Papaya, Viper Green, Sky Blue, Silver Teal and Scuderia Red on deep-neutral
  dark ramps; Ivory Gold, BWT Pink, Racing Green, Bull Navy, Enstone Blue and
  Kannapolis Red on warm-white ramps with no pure white anywhere; Gold Split,
  Petronas Split and Bull Split. Persisted raw identifiers are unchanged and
  removed split themes fall back to the default.

## Evidence status

- Static version, diff and Swift parse validation: required for this
  candidate.
- Focused battery (release checkpoint, editor keyboard/mode suites, retained
  segment surface suites, popup/string/visual contracts and the three accent
  theme suites) with a fresh xcresult: required for this candidate.
- Serialized signed Release iOS build: required for this candidate.
- Connected iPad install and bundle version/build readback: required for this
  candidate.
- TestFlight upload with delivery state: required for this candidate.
- Physical representative-project observation of edit-mode entry (no frame-0
  jump), whole-segment move chrome (blue original-position border), keyboard
  Hide, the new silence-row "+", popups, arrows, voice panel and the fifteen
  themes remains unproved until performed on the connected iPad; compare
  against `ios/Reports/20260804-p0-editmode-keyboard-churn-diagnosis/` and
  `ios/Reports/20260804-owner-batch/`.
