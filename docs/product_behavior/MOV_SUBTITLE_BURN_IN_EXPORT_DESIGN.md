# MOV Subtitle Burn-In Export Design

## Purpose
- Define the mobile design for future subtitle+video export after SRT export is stable.
- Keep the first implementation Apple-platform native, App Store friendly, and aligned with the desktop AI Subtitle Studio export behavior.
- Separate this design from the next implementation checks for `AVAssetExportSession`, `AVAssetWriter`, cancellation, retry, and Help/App Store copy.

## Desktop Reference
- Desktop source of truth:
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/renderer.py`
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/dialogs/export_dialog.py`
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio/tests/test_renderer_overlay.py`
  - `/Users/u_mo_c/Downloads/ai_subtitle_studio/tests/test_export_dialog_controls.py`
- Desktop lesson:
  - Direct FFmpeg `subtitles=` burn-in was brittle because path quoting/filter availability could fail.
  - The stable desktop fallback is to render a transparent subtitle overlay MOV first, then overlay that MOV on the source video.
  - Desktop `render_subtitle_overlay_video_gpu()` proves this route by asserting `overlay=` is used and `subtitles=` is not used.
  - Desktop subtitle+video output defaults to a new file named with the source basename plus `_자막입힘.mp4`.

## Mobile V1 Product Decision
- Mobile should not port the FFmpeg `subtitles=` filter path.
- Mobile should not bundle GPL, AGPL, or LGPL video encoders for v1.
- Mobile v1 burn-in should use AVFoundation first:
  - Fast/compatible path: `AVAssetExportSession` with an `AVMutableVideoComposition`.
  - Max-quality path: `AVAssetReader` + `AVAssetWriter` with per-frame subtitle compositing.
- The export clock must remain frame based. Subtitle start/end times, active subtitle lookup, style sampling, and progress should be derived from frame numbers, then converted to seconds only at AVFoundation boundaries.

## Export Modes

### Existing SRT Save
- Current SRT export remains the default save path.
- First public release users do not pass an ad gate because Taption is a
  paid-upfront/no-ad app.
- Any future free/ad-supported export policy must be reintroduced with App
  Privacy, Help, App Review notes, SDK/package, and account proof in a separate
  explicit batch.

### Future Subtitle Overlay MOV
- This is the mobile equivalent of the desktop transparent subtitle MOV source.
- It can be an internal intermediate for QA or a future advanced export option.
- It should carry alpha where the platform path supports it.
- It should use the same `SubtitleStyleSettings` model as the live video preview and Style panel.

### Future Subtitle + Video Burn-In
- This creates a normal video file where subtitles are permanently composited onto the image.
- The output should preserve source audio when possible.
- The output should keep source orientation, dimensions, duration, and FPS unless the user explicitly chooses a different output profile later.
- The default user-facing output name should follow the desktop intent, using the original basename plus a subtitle-video suffix. The exact localized filename suffix can be decided in the implementation item.

## Rendering Architecture

### Shared Inputs
- Source video URL from the loaded `MediaAsset`.
- Editable final subtitle array, excluding gap rows.
- `SubtitleStyleSettings` from the bottom Style panel.
- Frame clock from `VideoPresentationState.normalizedFPS`.
- Output destination selected through the iOS document/share flow.

### Subtitle Overlay Renderer
- Create a pure rendering component under `Core/Export/` or `Core/Media/Export/` when implementation starts.
- Input: frame number, output video size, style settings, and active subtitle text.
- Output: a composited overlay layer or pixel buffer for that frame.
- The renderer must reuse current text wrapping, border, shadow, background, vertical position, and alignment rules from `SubtitleStyleSettings`.
- Empty frames render transparent overlay content and must not invent subtitles from silence/gap rows.

### Fast Path: AVAssetExportSession
- Build an `AVMutableComposition` with source video and audio tracks.
- Attach an `AVMutableVideoComposition`.
- Use a subtitle overlay layer via `AVVideoCompositionCoreAnimationTool` if the layer approach proves stable on iPad/iPhone.
- Prefer compatible presets that keep quality close to source while avoiding unexpected codec failures.
- Use this path for normal paid-upfront users once feasibility is proven.

#### Feasibility Check Result
- Owner: `Taption/Core/Export/AVAssetExportSessionFeasibility.swift`.
- Unit proof: a generated tiny MP4 can be exported through `AVAssetExportSession` with a compatible preset.
- Unit proof: a CoreAnimation subtitle overlay `AVMutableVideoComposition` can be built with deterministic render size, frame duration, instructions, and animation tool.
- Limitation found: combining `AVAssetExportSession` with the CoreAnimation subtitle composition in the iOS simulator caused a VideoToolbox process restart during actual burn-in export. Do not make this the default subtitle+video export path until it passes real iPad/iPhone device validation.
- Current conclusion: `AVAssetExportSession` remains a possible fast/compatible path for plain video export and for subtitle overlay composition setup, but max-quality `AVAssetReader` + `AVAssetWriter` validation remains necessary before selecting the final mobile burn-in engine.

### Max-Quality Path: AVAssetReader + AVAssetWriter
- Read frames from the source asset.
- Composite subtitle pixels into each output frame at the exact frame index.
- Write video and audio with `AVAssetWriter`.
- This gives the most control for quality, progress, cancellation, and device-specific fallback.
- This path is heavier and must be verified separately on low-end iPad/iPhone before becoming a default or Pro-grade option.

#### Feasibility Check Result
- Owner: `Taption/Core/Export/AVAssetWriterFeasibility.swift`.
- Unit proof: a generated tiny MP4 can be read through `AVAssetReader`, copied frame by frame, overlaid with subtitle pixels using frame-index cue lookup, and written to a new MP4 through `AVAssetWriter`.
- Unit proof: the overlay renderer mutates the destination pixel buffer before encoding, so this path avoids the simulator instability seen when `AVAssetExportSession` directly owns the CoreAnimation subtitle burn-in.
- Current limitation: the proof focuses on video-frame subtitle compositing. Audio pass-through and final cleanup must still be connected to the export engine before this becomes a user-visible export command.
- Current conclusion: `AVAssetReader` + `AVAssetWriter` is the more controllable max-quality burn-in candidate for mobile, especially if `AVAssetExportSession` remains unstable for CoreAnimation subtitle composition on devices.

## Monetization Policy
- First public release export behavior is paid-upfront and no-ad: SRT save,
  video export, and subtitle+video export must not show banner, interstitial,
  rewarded, consent, or ad-removal purchase surfaces.
- Legacy free/ad export policy is not part of the first public release. If a
  future ad-supported build is approved, ads still must not interrupt editing,
  playback, timeline dragging, Pencil split, text editing, or export rendering
  once rendering has started.

## Export State Model Sketch
- Owner: `Taption/Core/Export/ExportStateModel.swift`.
- `idle`: no export in progress.
- `preparing`: validates media, subtitle count, style settings, destination, and
  disk space where possible.
- `adGate`: not used in the first public paid-upfront release. Keep this state
  only as a future/legacy regression boundary if an ad-supported build is
  explicitly reintroduced.
- `exporting`: AVFoundation rendering is active.
- `cancelling`: user cancellation requested; writer/export session is being stopped.
- `completed`: output URL exists and duration/frame sanity checks passed.
- `failed`: failure reason is captured for retry.
- `retryReady`: user can retry without losing edit state.
- Progress is stored as `currentFrame / totalFrames`; seconds are only a boundary conversion for AVFoundation calls.
- Cancelled or failed exports do not advertise an output filename until a later successful `completed` state.

## Logging And Privacy
- Logs should use event names already compatible with `docs/workflow_operations/AUTOMATION_LOGGING.md`.
- Planned event names:
  - `video_export_requested`
  - `subtitle_video_export_requested`
  - `export_state_changed`
  - `export_progress_updated`
  - `export_completed`
  - `export_failed`
  - `export_cancelled`
- Logs must record filename tails or generic labels only, not full user file paths.
- Logs should include output mode, ad placement, purchase state, current frame, total frames, codec/preset summary when available, and failure category.

## Verification Gates
- Unit tests:
  - First public release export policy picks no ad gate for SRT, video export,
    and subtitle+video export.
  - Legacy/free ad gate tests, if kept, remain regression-boundary tests and
    must not be reported as first public release runtime behavior.
  - Subtitle lookup for export is frame based and excludes gap rows.
  - Style settings normalize to deterministic renderer input.
- Integration tests:
  - Tiny local fixture exports a short subtitle+video file.
  - Output duration is close to source duration.
  - Output contains audio when the source contains audio.
  - First visible subtitle appears on the expected frame window.
  - Cancellation leaves no corrupt final output advertised to the user.
- Device checks:
  - Low-end iPad/iPhone render does not block the editor UI before rendering starts.
  - Export progress remains responsive enough to cancel.

## Out Of Scope For This Design Item
- Implementing AVFoundation export code.
- Choosing final App Store wording.
- Adding real AdMob SDK or real App Store Connect products.
- Defining a Pro subscription.
- Rewriting `.aissproj` project JSON for export metadata.

## Next Implementation Items
- Re-test `AVAssetExportSession` CoreAnimation subtitle burn-in on a real iPad/iPhone before enabling it as a default path.
- Connect `ExportStateModel` to the visible export UI and the selected AVFoundation rendering path.
- Update Help and App Store copy when the feature becomes visible to users.
