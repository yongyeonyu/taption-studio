# Taption 01.03.78 (410)

- Release app version: `01.03.78`
- Document version: `01.03.78-ios`
- App build number: `410`
- Bundle identifier: `com.taption.app`

## Summary

- Materializes the newly targeted subtitle-editor row while a software-keyboard
  edit session follows a global-canvas or timeline-trackpad drag.
- Completes the existing release-time focus transfer against the materialized
  text view so the first drag after entering edit mode does not require a
  follow-up row tap.
- Centers the drag-selected editing row in the subtitle editor while preserving
  the existing in-place behavior for direct row taps and normal-mode selection.

## Validation boundary

- Focused policy and keyboard tests, connected-iPad build/install/readback, and
  current-session drag/focus logs are reported separately.
- No playback, export, frame timing or keyboard hide contract is changed.
