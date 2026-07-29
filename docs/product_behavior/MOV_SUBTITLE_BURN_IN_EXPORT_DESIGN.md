# MOV Subtitle Burn-In Export Design

> **현행 상태(2026-07-29 코드 재확인):** 번인 export는 설계 단계를 지나 구현되어
> 있고 **사용자에게 노출돼 있다** — Style 패널의 export 버튼
> (`ios/Taption/UI/Release/SubtitleStylePanelView+Export.swift:92,104`), 진행/취소 팝업
> (`ios/Taption/UI/Common/SubtitleVideoExportProgressPopupView.swift`, 취소 버튼 `:70`),
> 실행 경로 `ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift:210+`.
> 따라서 아래 본문의 `Future ...` 제목은 **역사적 표현**이며, 지금 구현할 일이 아니다.
>
> 소스 오너는 `ios/Taption/Core/Release/Export/`의 `BurnedSubtitleVideoExportRenderer.swift`,
> `SubtitleVideoExportRenderer.swift`, `SubtitleVideoExportFrameAppendPlan.swift`,
> `HEVCExportSettingsBuilder.swift`, `HEVCExportBitratePolicy.swift`다.
>
> **알려진 함정 3개 — 재작성 시 반드시 유지할 것 (전부 실측 확인):**
>
> 1. **video/audio 인터리브 필수.** `AVAssetReader`+`AVAssetWriter` 경로에서
>    "비디오 전부 쓰고 그다음 오디오 전부" 방식은 **약 49프레임에서 데드락**한다
>    (실제 버그였음). 두 입력을 번갈아 채워야 한다 —
>    `BurnedSubtitleVideoExportRenderer.swift:534`의 주석과 `:542`의 결합 루프.
> 2. **시뮬레이터에는 HEVC 인코더가 없다.** `VTCompressionSessionCreate`로 실제 세션
>    생성을 시도해 감지하고 **H.264로 폴백**한다
>    (`:696` `#if targetEnvironment(simulator)` 단축, `:700` 세션 생성 검사,
>    `:422`/`:722` `h264FallbackVideoOutputSettings`).
>    주의: `VTCopyVideoEncoderList`는 *capability 카탈로그*라 시뮬레이터에서도 HEVC를
>    보고하므로 판정 근거로 쓰면 안 된다.
> 3. **writer 루프는 bounded여야 한다** — `:542`의 `while !(videoFinished && audioFinished)`.
>    무한 대기 조건을 만들지 말 것.
>
> HEVC 코덱 실동작과 시각적 orientation은 기기 전용 검증 항목이다.
> 아래 본문은 설계 근거·계약의 기록이다.

## Purpose
- Define the mobile design for subtitle+video export after SRT export is stable.
- Keep the first implementation Apple-platform native, App Store friendly, and aligned with the desktop AI Subtitle Studio export behavior.
- Separate this design from the next implementation checks for `AVAssetExportSession`, `AVAssetWriter`, cancellation, retry, and Help/App Store copy.

## Desktop Reference
- Desktop source of truth (all four paths verified present 2026-07-29; they live
  outside this repo, so treat them as an external reference that can disappear):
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
- Monetization: see `MONETIZATION_AND_HELP_POLICY.md` — that document is the single
  source for the paid-upfront / no-ad contract. Export adds no exception to it.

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
- Implemented. The renderers live under `ios/Taption/Core/Release/Export/` — not the
  `Core/Export/` or `Core/Media/Export/` locations this design originally proposed.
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
- Owner: `ios/Taption/Core/Release/Export/AVAssetExportSessionFeasibility.swift`.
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
- Owner: `ios/Taption/Core/Release/Export/AVAssetWriterFeasibility.swift`.
- Unit proof: a generated tiny MP4 can be read through `AVAssetReader`, copied frame by frame, overlaid with subtitle pixels using frame-index cue lookup, and written to a new MP4 through `AVAssetWriter`.
- Unit proof: the overlay renderer mutates the destination pixel buffer before encoding, so this path avoids the simulator instability seen when `AVAssetExportSession` directly owns the CoreAnimation subtitle burn-in.
- Current limitation: the proof focuses on video-frame subtitle compositing. Audio pass-through and final cleanup must still be connected to the export engine before this becomes a user-visible export command.
- Current conclusion: `AVAssetReader` + `AVAssetWriter` is the more controllable max-quality burn-in candidate for mobile, especially if `AVAssetExportSession` remains unstable for CoreAnimation subtitle composition on devices.

## Monetization Policy

Owned by `MONETIZATION_AND_HELP_POLICY.md`. Only the export-specific consequence
is restated here: SRT save, video export, and subtitle+video export show no
banner, interstitial, rewarded, consent, or purchase surface.

## Export State Model Sketch
- Owner: `ios/Taption/Core/Release/Export/ExportStateModel.swift:121`.
- ⚠️ Still unwired as of 2026-07-29: the only non-test reference to
  `ExportStateModel` is its own definition (tests at
  `ios/TaptionTests/Core/Export/ExportStateModelTests.swift`). The shipping export
  UI drives its own progress/cancel state, so the state names below are a design
  sketch, not the running model.
- `idle`: no export in progress.
- `preparing`: validates media, subtitle count, style settings, destination, and
  disk space where possible.
- `exporting`: AVFoundation rendering is active.
- `cancelling`: user cancellation requested; writer/export session is being stopped.
- `completed`: output URL exists and duration/frame sanity checks passed.
- `failed`: failure reason is captured for retry.
- `retryReady`: user can retry without losing edit state.
- Progress is stored as `currentFrame / totalFrames`; seconds are only a boundary conversion for AVFoundation calls.
- Cancelled or failed exports do not advertise an output filename until a later successful `completed` state.

## Logging And Privacy
- Logs use stable, machine-readable event names and remain free of user media
  content.
- Planned event names:
  - `video_export_requested`
  - `subtitle_video_export_requested`
  - `export_state_changed`
  - `export_progress_updated`
  - `export_completed`
  - `export_failed`
  - `export_cancelled`
- Logs must record filename tails or generic labels only, not full user file paths.
- Logs should include output mode, current frame, total frames, codec/preset summary when available, and failure category.

## Verification Gates
- Unit tests:
  - Export policy exposes no ad or purchase gate for SRT, video export, and
    subtitle+video export.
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

Historical scope fence from when this was a design item. The first bullet is now
obsolete — the AVFoundation export code exists and ships. The rest still hold:

- ~~Implementing AVFoundation export code.~~ (done — see the header note)
- Choosing final App Store wording.
- Adding ad SDKs (banned permanently) or real App Store Connect products.
- Defining a Pro subscription.
- Rewriting project JSON for export metadata.

## Remaining Implementation Items
- Re-test `AVAssetExportSession` CoreAnimation subtitle burn-in on a real iPad/iPhone before enabling it as a default path (the simulator VideoToolbox restart above is still the only evidence).
- Connect `ExportStateModel` to the visible export UI and the selected AVFoundation rendering path, or delete it if the shipping UI's own state is the intended model.
- Update Help and App Store copy — the feature is already user visible, so this is now overdue rather than conditional.
