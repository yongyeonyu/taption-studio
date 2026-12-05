# TXTDCR1205 — Text stickers and decoration (`FEAT-034`)

## Request

Owner, 2026-12-05: keep subtitles as they are; add a separate, very detailed
text-sticker and text-decoration feature (ready-made and user-made stickers,
sticker effect, handwriting, graphic elements). Decisions the same day: shared
package for FINALiER and BOKKI Editor, stages 1 to 3 together, Fluent Emoji, a
tab inside the subtitle style panel.

## Solution so far

- Contract: `docs/product_behavior/TEXT_STICKER_DECOR_DESIGN.md`.
- `finalier-kit` branch `decor-kit-1205`, commit `0bdd413` (local repository,
  no remote; not merged into the kit's main yet):
  - `FinalierDecorKit`: `decor.json` document and codec, bounds, animation,
    cut/attachment rules, handwriting replay, library document, 30 text presets
    and 13 shapes.
  - `FinalierDecorRenderKit`: text layout (lines, vertical, curve, per-letter
    variation), fill/outline/shadow/glow/depth/texture/sticker edge, 14
    backdrops, shapes and hand-drawn marks, handwriting ink, picture stickers,
    hit testing.

## Evidence

- `swift test --filter FinalierDecor` on macOS, 2026-12-06: 41 tests in
  `FinalierDecorKitTests` and 24 in `FinalierDecorRenderKitTests` passed.
- Fails without the fix: with the even-odd clip of the hollow fill disabled,
  `hollowFillKeepsTheInsideOfLettersTransparent()` failed; restored, it passed.
- `preset-sheet-1.png`: the 30 built-in presets rendered at 1920x1080. Note:
  that sheet was rendered while the clip was disabled, so two hollow presets
  show a stray rectangle that the shipped code does not draw.
- Build note: SwiftPM on `/Volumes/TaptionScratch2` stalled in the index-store
  rename; builds use `--disable-index-store`.

## Remaining gates

- Not connected to the app: no save/open, preview, export, screen or
  localization yet. No Xcode build, no simulator, no device run.
- Kit branch must be merged and the kit version raised before the app imports
  the new modules; BOKKI Editor has not opened anything.
- Fluent Emoji assets and notice not added yet.
- Physical device: gestures, Pencil capture and replay, watched export.
