# NLE Project Compatibility Gate Design

## Purpose

This document closes the local research/design slice for
`nle-project-compatibility-and-multiclip-editing`.

It does not implement external project import/export. It fixes the safe
compatibility boundary before implementation:

- prefer documented interchange formats
- preserve Taption project truth in a native package/manifest
- reject private third-party project bundles unless documentation, permission,
  or user-owned sample evidence makes the format legally and technically safe
- prove every import/export path with round-trip loss reporting

## Source Review

Sources checked on `2026-07-04`:

- Apple Final Cut Pro XML transfer guide:
  https://support.apple.com/guide/final-cut-pro/use-xml-to-transfer-projects-verdbd66ae/mac
- Apple FCPXML Reference:
  https://developer.apple.com/documentation/professional-video-applications/fcpxml-reference
- Apple FCPXML Bundle Reference:
  https://developer.apple.com/documentation/professional_video_applications/fcpxml_reference/fcpxml_bundle_reference
- Apple Final Cut Pro workflow importing guide:
  https://developer.apple.com/library/archive/documentation/FinalCutProX/Conceptual/FinalCutProXWorkflowsGuide/Importing/Importing.html
- Apple Final Cut Pro captions workflow:
  https://support.apple.com/guide/final-cut-pro/captions-workflow-ver2387d892c/mac
- LumaFusion Reference Guide:
  https://luma-touch.com/wp-content/uploads/2020/07/LumaFusion-Reference-Guide.pdf
- VLLO official FAQ:
  https://www.vllo.io/faq
- VLLO official product page:
  https://www.vllo.io/

## Compatibility Matrix

| Target | Supported research result | Safe Taption path | Blocked path |
| :--- | :--- | :--- | :--- |
| Final Cut Pro | FCPXML is documented as the supported media/project metadata interchange path. Current Final Cut can also use FCPXML bundles for keeping XML and referenced files together. | Keep FCPXML as the first external interchange target. Gate on schema/structure validation, media relinking, caption timing, and import proof. | Do not write Final Cut library bundles or private internal library data. |
| LumaFusion | Public guide documents user export/import of `LumaFusion Project Package` / `.lfpackage`, including full original media or trimmed media choices. The internal package schema is not documented in the checked official guide. | Treat `.lfpackage` as user-owned import/reference evidence only until a documented schema or permission exists. For Taption export, prefer rendered video plus SRT/FCPXML sidecars, or a Taption-native package. | Do not synthesize or mutate `.lfpackage` as a private project bundle. |
| VLLO | Official FAQ/product pages describe in-app projects, media references, exports, and missing-media behavior, but no checked official project interchange schema. FAQ also says project/app data is not automatically synced. | Keep VLLO support as rendered-video/SRT compatibility or manual user workflow notes unless official project export documentation or user-owned samples become available. | Do not claim VLLO project import/export support from undocumented app storage. |
| Generic NLE interchange | XML/FCPXML is the documented current strong path in this repo family. EDL/XML may be useful only after a chosen spec and validator are pinned. | Add format-specific gates only after the chosen format's source, validator, and loss report are defined. | Do not add a generic "project compatibility" pass without per-format field checks. |

## Taption Native Package Draft

Name is intentionally draft-only until product exposure is approved:
`TaptionProjectPackage v0`.

The package should be a directory or zip-like archive with a small manifest and
separate artifact files. Normal saves preserve external media references; a
future portable archive may copy media only when the user explicitly requests it.

```text
TaptionProject/
  manifest.json
  timeline/timeline.json
  media/sources.json
  captions/captions.json
  captions/final.srt
  artifacts/waveform/*.json
  artifacts/vad/*.json
  artifacts/stt/*.json
  history/edit-log.jsonl
  exports/settings.json
  compatibility/*.json
```

Minimum manifest fields:

- `schema_version`
- `project_id`
- `created_app_version`
- `last_saved_app_version`
- `timeline_timebase`
- `duration_frames`
- `primary_language`
- `media_reference_policy`: `external_reference` or `portable_copy`
- `compatibility_targets`: format names and generated report paths

Minimum media source fields:

- stable `source_id`
- original filename and user-visible short name
- duration, natural size, frame rate, codec/container summary
- partial/full content hash where available
- security-scoped bookmark status for local iOS reopen
- relative package path only when the package owns a portable copy
- missing-media recovery status

Minimum timeline fields:

- tracks with stable IDs and type (`video`, `audio`, `caption`, `speech`)
- clips with source ID, source in/out, timeline start/end, playback rate, and
  transform metadata
- strong cut boundaries and clip seams
- selected clip ID and current playhead frame
- caption segments with text, language, source, frame range, confidence/source
  metadata, and clip/cut association
- waveform/VAD/STT artifact references by ID, not embedded blobs

Minimum history/export fields:

- undo/edit log checkpoints sufficient for recovery and diagnostics
- export render settings
- last successful compatibility reports
- explicit loss reports for unsupported fields

## Import/Export Gate Design

Every compatibility path must produce a machine-readable report under
`docs/validation_evidence/` or the run's report directory.

Required common fields:

- `format`
- `format_version`
- `source_document_sha256`
- `generated_document_sha256`
- `media_relink_status`
- `clip_order_status`
- `clip_boundary_status`
- `timeline_timebase_status`
- `caption_text_status`
- `caption_timing_status`
- `round_trip_loss_count`
- `loss_report`
- `validator_status`
- `manual_app_import_status` when a real external app proof is required

FCPXML first gate:

- Generate FCPXML from the current Taption multiclip timeline.
- Validate XML structure and known required attributes before export.
- Prove media references are either relative to the FCPXML/FCPXML bundle or
  intentionally missing with a clear loss report.
- Prove caption text/timing survives parse-back.
- When Final Cut Pro is available, import the generated file and record app-side
  import result separately from local XML validation.

Taption package first gate:

- Save a multiclip package fixture.
- Reopen it through Taption's local reader.
- Assert clip order, clip boundaries, caption timing/text, cut-boundary links,
  waveform/VAD/STT artifact IDs, selected clip, and export settings survive.
- Emit a loss report even when the count is zero.

LumaFusion/VLLO gates:

- Keep as `blocked_undocumented_project_format` until a documented schema,
  vendor permission, or user-owned export samples are accepted.
- Allow rendered video, SRT, and FCPXML sidecar workflows as separate export
  paths if they do not claim native project compatibility.

## Next Implementation Slices

1. Add a local Taption package round-trip fixture and report writer.
2. Add an FCPXML compatibility report around the existing FCPXML export path.
3. Add import/export loss-report tests for media relinking, clip order, clip
   boundaries, timebase, caption text, and caption timing.
4. Keep connected-device multiclip touch proof as a separate physical
   interaction gate.
