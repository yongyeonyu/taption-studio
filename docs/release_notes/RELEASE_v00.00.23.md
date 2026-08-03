# Taption 00.00.23 (24)

- Release app version: `00.00.23`
- Document version: `00.00.23-ios`
- App build number: `24`

This candidate keeps source FPS, frame boundaries, subtitle timing, project
data and export output unchanged. It corrects speaker-filter presentation,
keeps a bounded subtitle runway warm during fast timeline movement and makes
diagnostics export request a real iCloud Drive transfer off the input thread.

## Fixed

- Applied the selected speaker projection to both the SwiftUI subtitle list and
  its opaque retained transcript surface, including count, search and viewport
  cache identities.
- Reset the subtitle editor viewport when the speaker/search projection changes
  so stale rows cannot remain visible under a new filter.
- Retained an adaptive logical subtitle runway of eight, five or two viewports
  according to the live cache budget and refilled one page at a time in the
  direction of fast movement.
- Kept the physical GPU subtitle page bounded separately from the logical
  runway and invalidated the presentation when the adaptive cache budget
  changes.
- Moved interaction-log timestamp formatting to the writer queue while
  preserving sequence and flush ordering, and added pan-begin performance
  instrumentation.
- Replaced local-only diagnostics copies with a ubiquitous iCloud Drive
  transfer into `Taption Studio/TaptionLogs`, preserving the source package and
  existing remote files on failure or filename collision.
- Moved iCloud container lookup and transfer work off the main actor and report
  queued, uploading, uploaded, failed and unavailable-status states separately.

## Evidence status

- Static version, localization, diff and documentation validation: required for
  this candidate.
- Focused speaker-filter, retained-surface, materialization-window, diagnostics
  and version tests with a fresh xcresult: required for this candidate.
- Serialized signed iOS build: required for this candidate.
- Connected iPad install and bundle version/build readback: required for this
  candidate.
- Direct physical observation of speaker filtering, rapid timeline movement and
  iCloud upload completion: unproved until performed by the owner on
  representative media.
