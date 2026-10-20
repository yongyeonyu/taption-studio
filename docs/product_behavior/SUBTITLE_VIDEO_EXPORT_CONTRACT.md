# Subtitle video export contract

This document is the shipping product contract for subtitle video export.

## User surface

- The subtitle style footer (`EditorCanvasView.onSaveAndExportSubtitleStyle`,
  destination `SubtitleStyleFooterExportDestination`) and the bottom menu's
  subtitle export action open the same export popup
  (`EditorCanvasView.isSubtitleStyleExportPopupPresented`).
- `SubtitleVideoExportProgressPopupView`, presented from
  `EditorCanvasView+Popups.swift`, shows progress and cancellation.
- `ContentViewModel+ExportVideo.swift` owns request, save and user-facing result
  state. `ContentViewModel+BackgroundBurnedExport.swift` owns the background
  burned-subtitle export session and the project lock that rejects mutation of
  a project while its background export runs.
- User-visible strings and accessibility labels are owned by the matching
  `Language/screens/*.json` files.
- SRT save remains available from the same bottom menu.
- `MONETIZATION_AND_HELP_POLICY.md` is the sole monetization source. SRT,
  video, overlay and burned-subtitle export add no ad, consent, purchase or
  subscription surface.

## Product behavior

- Subtitle+video export permanently composites the current editable subtitles
  onto a normal video.
- Overlay-only export produces the subtitle render surface without changing the
  subtitle document.
- The export uses the current `SubtitleStyleSettings`, including text wrapping,
  font, border, shadow, background, position and alignment.
- Gap rows and empty frames never invent subtitle text.
- Source orientation, dimensions, duration, FPS and audio are preserved.
- Subtitle lookup, progress and render timing remain frame based. Conversion to
  seconds occurs only at AVFoundation boundaries.
- Export never mutates subtitle timing, text, selection, project history or the
  editor's current frame.

## Burn-in pipeline

The burn-in route uses `AVAssetReader` and `AVAssetWriter` with per-frame
subtitle compositing.

- Video and audio writer inputs advance through one bounded interleaved loop.
  Never drain the entire video track before servicing audio.
- The loop terminates when both available inputs finish or when cancellation,
  writer failure or the bounded progress guard fires.
- The renderer composites into the destination pixel buffer before encoding.
- Audio is retained whenever the source contains a readable audio track.
- The final frame is appended according to
  `SubtitleVideoExportFrameAppendPlan`; duration and subtitle boundaries remain
  exact.

## Codec contract

- HEVC is preferred only when a real `VTCompressionSessionCreate` capability
  check succeeds for the selected settings.
- Encoder catalog presence alone is not capability proof.
- H.264 is the required fallback when HEVC session creation is unavailable,
  including simulator execution.
- Codec choice must not change geometry, subtitle timing, audio inclusion or
  cancellation semantics.
- HEVC encoder behavior and output orientation require physical-device proof.

## Progress, cancellation and failure

- Progress is `currentFrame / totalFrames`.
- Cancellation reaches the active render/writer loop and removes or withholds
  incomplete output.
- A cancelled or failed export never advertises a final filename or a successful
  save.
- The failure category remains available for retry without discarding editor
  state.
- UI progress stays responsive enough for the user to cancel.

## Logging and privacy

- Burn-in events use the `video_with_subtitles_export_*` family.
- Overlay-only events use the `subtitle_video_export_*` family.
- Each family may report `requested`, `start`, `rendered`, `saved_to_photos`,
  `completed`, `failed` and `end` as applicable.
- Logs may include output mode, frame counts, codec summary, duration and
  failure category.
- Logs never contain subtitle text, media contents or full user file paths.

## Validation

Focused tests must prove:

- frame-based subtitle lookup excludes gap rows;
- style normalization is deterministic;
- the append plan reaches the exact final frame;
- audio/video interleaving terminates;
- HEVC failure selects H.264;
- cancellation does not publish partial output.

A representative integration export must prove:

- output duration and FPS match the source within the frame contract;
- source audio remains audible;
- first, middle and last subtitle frames contain the expected styled text;
- orientation and dimensions match the selected source;
- cancel and retry leave the project unchanged.

Physical iPad and iPhone checks must prove HEVC/H.264 selection, orientation,
audible audio, visual subtitle quality, responsive cancellation, peak memory
and thermal behavior. Build or simulator success cannot close those gates.

## Maintenance

Open release work belongs in `docs/planning_queue/ACTION_ITEMS.md`. Update this
file only when the shipping export contract changes.
