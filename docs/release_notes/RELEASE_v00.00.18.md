# Taption 00.00.18 (19)

- Release app version: `00.00.18`
- Document version: `00.00.18-ios`
- App build number: `19`

This candidate makes subtitle-speaker classification available from the
subtitle list at overview zoom without opening the rest of the editing surface.
It also constrains marker and warning previews to their measured text content.
It does not change source FPS, frame boundaries, subtitle timing, project data
or export output.

## Fixed

- Kept the non-gap subtitle speaker badge as an independent, touchable metadata
  control while text, time, marker, delete and context-menu editing remain
  read-only at overview zoom.
- Removed the redundant flexible height from the marker/warning preview so the
  card grows only to its measured wrapped text height and scrolls only when it
  reaches its existing safe viewport cap.
- Reused the existing completed-record selector in the STT quality analyzer and
  removed an unused localization-script helper without changing their outputs.

## Evidence status

- Focused source-policy coverage, Python script tests, documentation validation
  and static diff validation: passed before this candidate cut.
- Serialized signed generic iOS build: required for this candidate.
- Connected-iPad install, launch and bundle readback: required for
  `com.taption.app`, `00.00.18 (19)` on iPad Pro 12.9-inch (6th generation).
- Physical-device speaker selection and marker/warning preview interaction:
  unproved until directly observed on representative media and subtitles.
