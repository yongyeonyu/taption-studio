# TXTDCR1205 — Text stickers and decoration (`FEAT-034`)

## Request

Owner, 2026-12-05: keep subtitles as they are; add a separate, very detailed
text-sticker and text-decoration feature (ready-made and user-made stickers,
sticker effect, handwriting, graphic elements). Decisions the same day: shared
package for FINALiER and BOKKI Editor, stages 1 to 3 together, Fluent Emoji, a
tab inside the subtitle style panel.

## Solution

- Contract: `docs/product_behavior/TEXT_STICKER_DECOR_DESIGN.md`.
- `finalier-kit` (local repository, no remote): `FinalierDecorKit` (document,
  codec, bounds, animation, cut/attachment rules, handwriting replay, library,
  30 text presets, 13 shapes) and `FinalierDecorRenderKit` (text layout and
  effects, backdrops, shapes, ink, picture stickers, hit testing). Commits
  `0bdd413`, `bbd4cde`; kit `main` fast-forwarded to `bbd4cde` on 2026-12-08.
- App, owner `DecorCoordinator` (`FEATURE_BOUNDARIES.md`):
  - `decor.json` in the project; every change is one undo step in
    `SubtitleEditHistory` (`beforeDecor`/`afterDecor`).
  - On-video canvas (`DecorCanvasOverlay`): tap, drag, pinch, rotate with
    snapping; previews every frame, commits once on release.
  - 꾸미기 tab in the subtitle style panel (`DecorTabView`): text stickers,
    60 Fluent Emoji (MIT, notice added), shapes, My Stickers
    (`DecorLibraryStore`, Application Support), caption to sticker, selected
    item controls, handwriting sheet (`DecorHandwriting.swift`).
  - Export: `decorData` rides in the background burned-export snapshot;
    `DecorExportOverlay` is composited under the subtitles on the frames that
    have decoration.
- Fix found by the first test run: with no video loaded the item end was
  clamped to frame 1; it now keeps the caption's own end.

## Evidence

- Kit: `swift test --filter FinalierDecor` on macOS, 2026-12-06: 66 tests
  passed; hollow-fill test failed with its fix disabled.
- `unit2` (2026-12-08, merged with origin/main `2a8cfdcba`): build passed,
  37 tests in 4 suites, 1 failure (`aCaptionBecomesAStickerOverTheSameFramesAndStaysACaption()`:
  end frame 1, expected 60).
- `unit3` after the fix: 37 tests in 4 suites passed (all six decor
  selectors of `ContentViewModelTests`, `DecorExportOverlayTests`,
  `DecorHandwritingCaptureTests`, `HelpContentTests`).
- `unit4` regression: 1108 tests in 67 suites (every suite whose tests pin a
  file this change edits, plus export job, edit history and strings suites);
  one failure, `CustomFontLibraryStoreTests/storeImportsRegistersAndReloadsOTFFace()`:
  its fixture `/System/Library/Fonts/Supplemental/NotoSansCanadianAboriginal-Regular.otf`
  does not exist on this Mac (macOS 27.2); unrelated to this change.
- `mut1`: with the export overlay forced empty and the handwriting padding
  removed, `overlayCoversOnlyTheItemsFramesAndDrawsAtItsPlace()` and
  `theDrawingIsCutToItsInkAndKeepsSizeTimingAndPressure()` failed; code
  restored byte for byte afterwards.
- Build flags for Xcode 27.2: `OTHER_SWIFT_FLAGS='$(inherited) ...'` and
  `ENABLE_USER_SCRIPT_SANDBOXING=NO` (`run_unit.sh`).

## Remaining gates

- Physical iPad: gestures, Pencil capture and replay, caption to sticker,
  My Stickers after relaunch, reopen, burned export compared with the
  preview, and whether the style panel hides the video (ACTION_ITEMS 2A).
- Release main-stack check before the next upload.
- Not built: photo cutout and animated stickers, sticker pack
  export/import, stickers following a caption's later edits, remapping
  stickers after a cut, timeline bars (wait for `LAYDRG1205` layers).
- BOKKI Editor has not adopted the kit modules.
