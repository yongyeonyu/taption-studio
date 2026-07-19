# RELEASE v01.03.68

Release app version: `01.03.68`
Document version: `01.03.68-ios`
App build number: `400`

Status: `AISS_PRORES4444_SUBTITLE_MOV_ORIENTATION` /
`FOCUSED_VALIDATION_REQUIRED` / `NOT_UPLOADED`

## Scope

- Aligns transparent subtitle MOV output with AI Subtitle Studio's established
  ProRes 4444 plus alpha contract instead of preferring HEVC-with-alpha.
- Keeps the encoded subtitle track transform at identity because subtitle
  pixels are already rasterized in display orientation.
- Retains HEVC-with-alpha as a compatibility fallback when ProRes 4444 cannot
  be applied on a device.
- Adds an actual encode/decode regression test that verifies the MOV codec,
  identity transform, transparency, upright vertical placement and
  non-mirrored horizontal placement.

## Verification contract

- Run only the focused `SubtitleVideoExportRendererTests`; do not run the full
  `TaptionTests` suite because the retained `Import.swift:677` crash is outside
  this release scope.
- Run a generic iOS build.
- Build, install, launch and read back `com.taption.app 01.03.68 (400)` on the
  connected iPad. Do not change the connected iPhone.
- Treat build/install proof and the owner's actual exported-MOV visual review
  as separate gates.
