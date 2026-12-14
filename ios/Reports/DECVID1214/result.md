# DECVID1214: emoticons in the transparent subtitle video

Owner, 2026-12-14: "투명 자막 영상에 이모티콘" (multiple choice, recommended).

## Cause

`SubtitleVideoExportRenderer` (the transparent HEVC-with-alpha subtitle
video) never received the decoration: `SubtitleVideoExportRenderResources.decorData`
is set only for the background burned export, and the transparent renderer's
frame loop draws subtitles only. Its loop is sparse (appends a frame only when
the subtitle signature changes, and jumps between subtitle boundaries), so a
sticker would also be skipped even if drawn.

## Solution

- `ContentViewModel+ExportVideo.swift`: the subtitle-only export passes
  `decorData: decorExportData`.
- `SubtitleVideoExportRenderer.swift`: `renderWithDiagnostics(decorData:)` builds a
  `DecorExportOverlay` at the render size; each content frame draws the
  decoration bitmap first (`drawDecor`, upright in the unflipped buffer) and
  the subtitle over it, as the burned export does. The content signature
  includes the decoration key, and `SubtitleVideoExportDecorSchedule.nextFrame`
  takes the earlier of the subtitle schedule and the decoration's next change.
- `DecorExportOverlay.swift`: `nextChangeFrame(after:)` (item start/end, the
  first moving frame of an exit, every frame while an item moves) and
  `cgImage(atFrame:)` (same cache as `overlay(atFrame:)`).
- Projects without decoration run the previous path (nil overlay → same
  signature and schedule).

## Acceptance criteria

1. A sticker shown with no caption on screen still gets frames at its start
   and end.
2. A moving sticker is evaluated every frame; a still one only at changes.
3. An exit animation starts being evaluated at its first moving frame.
4. The decoration is drawn upright (top of the image = top of the frame).
5. Without decoration, signature and schedule are unchanged.

## Evidence (simulator, EMOCNV1209-iPad, Debug, build lock held)

- `dv1`: `DecorTransparentVideoTests` (5 new), `DecorExportOverlayTests`,
  `SubtitleVideoExportFixedRenderWidthTests`,
  `SubtitleVideoExportThermalNoticeTests` — 19/19 passed (xcresult).
- Negative proof `dvneg` (decor signature, decor schedule, `nextChangeFrame`
  and `drawDecor` disabled): `DecorTransparentVideoTests` failed, 5/5 tests,
  11 issues; the real code was restored (byte-identical to the saved copy).
- `dvreg`: 13 suites (the new and decor suites, every suite that reads the
  changed files' source, architecture boundaries) — 197 tests, 196 passed,
  1 failed. The failure is not from this change: `TaptionArchitectureBoundaryTests`
  "app reaches TaptionCoreEngine through Core/Engine adapters" flags
  `Core/Release/Export/FinalCutDecorExportMedia.swift` (added by PR #94,
  FCPEMO1214, already on main f0487643e); none of the DECVID1214 files
  reference TaptionCoreEngine.

## Remaining gates

- Device: the encoded `.mov` (simulator has no HEVC-with-alpha encoder; the
  renderer returns a test stub under XCTest). Checklist item in
  `ACTION_ITEMS.md`.
- A decoration-only project (no captions) is still refused by `makePlan`.
- The batch caption queue's `renderSync` path does not pass decoration
  (unchanged; it has no decor document).
