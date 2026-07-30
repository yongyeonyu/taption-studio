# Taption 01.06.50 (682)

- Release app version: `01.06.50`
- Document version: `01.06.50-ios`
- App build number: `682`

This candidate completes the queued editor, theme, speech and retained-surface
work on top of build 681's video-stage vertical gesture ownership.

## Editor interaction and retained presentation

- Edit-mode subtitle text keeps one stable caret host through keyboard-driven
  layout changes, and editor centering remains on the shared project frame.
- Scrub-transcript speaker badges resolve and cache built-in, custom and
  catalog images while preserving symbol and emoji fallbacks.
- Plain hardware-keyboard Up/Down moves to the previous/next subtitle row
  during text editing. Shift+Up/Down keeps its text-selection contract.
- Lasso range selection is exposed in the six-button default rail and keeps
  cover, merge, overwrite and delete actions on the existing selection engine.
- Subtitle text, boundary chrome and white-mode contrast use the corrected
  vector and theme palettes without publishing new per-frame model state.

## Speech and settings

- Apple Speech can execute as a real STT2 comparison/refinement lane after a
  Whisper STT1 pass, including full-file and bounded selective ranges.
- Unknown future accent-theme values now fall back to blue without resetting
  unrelated editor settings.
- The keyboard Help copy now documents row navigation, while plain
  Delete/Backspace remains the established text-or-selected-subtitle contract.

## Required gates

- Run version and localization validation plus the release checkpoint.
- Preserve the focused simulator evidence for caret hosting, editor centering,
  theme contrast, Apple Speech STT2, image avatars, settings, keyboard routing,
  lasso and Help.
- Pass a serialized generic iOS Release build.
- Commit and push the complete bump, then install that exact commit on the
  connected iPad and read back `01.06.50 (682)`.
- On-device, verify only the changed surfaces: editor row navigation, image
  avatars, theme contrast/settings persistence, Apple Speech STT2 and build
  681's still-pending video-stage vertical swipe isolation.

## Evidence status

- Focused simulator evidence already passed before the bump:
  - render-clock lifecycle: 8/8;
  - code-editor/theme: 78/78;
  - residual baseline: 66/66;
  - caret-host route: 35/35;
  - editor-center transition: 41/41;
  - Apple Speech STT2: 28/28;
  - scrub-transcript image avatars: 66/66;
  - settings and keyboard routing: 129/129;
  - lasso and Help: 45/45.
- Localization source and generated resources match.
- The serialized generic iOS Release build passed. Its log is
  `ios/Reports/release-build-682-20260731T060000Z/generic-release-build.log`.
- Pushed `main` commit `959a6b8d3` was built, installed and launched on the
  connected iPad. Device readback reported `01.06.50 (682)`.
- Owner-observed physical behavior remains pending for build 682.
