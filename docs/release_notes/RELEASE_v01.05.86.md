# Taption 01.05.86 (618)

- Release app version: `01.05.86`
- Document version: `01.05.86-ios`
- App build number: `618`

## Overview first-input display-phase diagnostics

- Preserves the 617 timeline drag and preview behavior without changing
  product seek, selection, frame, or retained-surface semantics.
- Records how far after the previous physical display boundary each measured
  input begins and the full display interval that resolves that input.
- Separates an actual missed display interval from request-wall work so the
  remaining 0% overview first-seek hitch can be optimized against current
  physical-device evidence.
