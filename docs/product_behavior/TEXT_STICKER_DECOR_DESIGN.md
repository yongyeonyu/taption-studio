# Text stickers and decoration (`FEAT-034`, `TXTDCR1205`)

Status 2026-12-13: in the app (`TXTDCR1205`, 2026-12-08) and reached from the
Emoticon Canvas (`EMOCNV1209`, PR #55), which replaced the 꾸미기 tab described
below; since `EMOSEG1213` the canvas is one emoticon row under the subtitle
segments plus an emoticon lane inside the global canvas box. Not yet proved on a device. This file is
the contract the implementation follows; `ACTION_ITEMS.md` (`FEAT-034`) carries
the open work and gates.

## What the owner decided (2026-12-05)

1. One shared package serves FINALiER and BOKKI Editor.
2. Stages 1 to 3 are built together, handwriting included.
3. The bundled emoji sticker art is Fluent Emoji (MIT).
4. The entry point is the Emoticon Canvas (이모티콘 캔버스), a row directly under
   the global canvas (owner, 2026-12-09, `EMOCNV1209`; it replaces the tab in
   the subtitle style panel). Each item is a bar on the global canvas's time
   axis, overlapping items stack in lanes, and the kind is told apart by
   [Superseded 2026-12-13, `EMOSEG1213`: the bars are in ONE emoticon segment
   row directly under the subtitle segments, on the zoomed timeline's time
   axis; items that overlap in time overlap in that row, the front item
   (larger layer, then later in the document, the selected item on top) drawn
   last and taking the touch. A thin read-only emoticon lane inside the global
   canvas box shows the same bars on the whole-video axis. Emoticons stay
   separate from subtitles. Final Cut Pro and LumaFusion export of emoticons:
   `EMOTICON_INTERCHANGE_DESIGN.md`.]
   brightness and a small picture as well as hue. The add button on the row
   and a tap on a bar open the add menu or that item's menu where the subtitle
   editor is; the back button returns to the subtitle list. An item is treated
   as a picture layer (size, position, opacity); text stickers and speech
   bubbles keep their text and color. Photo and GIF files are out of scope.
   No new bottom-menu icon.

Subtitles stay as they are. Decoration is a separate feature and separate data.

## Product rules

- Decoration never changes subtitle text, timing, translation, SRT/WebVTT,
  the subtitles' FCPXML elements, or the lossless smart-cut path. It appears in
  rendered video (burned export and the transparent subtitle video) and, since
  `FCPEMO1214` (owner 2026-12-13, choices 1-1 and 2-1), in the Final Cut Pro
  bundle as its own clips: one PNG per item with the "Emoticons" role on lanes
  above the subtitles, keyframes for entrance and exit motion, a short alpha
  movie per item for motion FCPXML cannot express
  (`EMOTICON_INTERCHANGE_DESIGN.md`). A project without decoration writes the
  same FCPXML as before.
- One immutable plan drives the editor preview, reopen and export, so the three
  cannot disagree. All motion is a pure function of the frame number; there is
  no clock, no random source and no per-device state.
- Sizes are reference pixels on the 3840-wide canvas the subtitle renderer
  already uses; positions are fractions of the canvas. The same sticker
  therefore looks the same at every export size and on both apps.
- Reduce Motion calms the editor preview only. The exported video keeps the
  authored motion.
- Original names and looks only. No competitor preset names or copied visual
  identity; no SF Symbols in video output.

## Data

- Generation blob `decor.json`, schema `finalier.decor.v1`, beside the other
  per-project blobs. A project without the blob has no decoration.
- `DecorDocument { items, unreadItems }`. An item the reader does not
  understand (a newer kind, a broken or duplicate record) is kept verbatim in
  `unreadItems` and written back, so an older app never destroys a newer app's
  work.
- `DecorItem`: id, half-open frame range `[start_frame, end_frame_exclusive)`,
  layer, transform (center, scale, rotation, flip), opacity, lock, hide,
  optional attachment to a subtitle segment, animation, content.
- Content kinds: `text` (`DecorTextSticker`), `image` (`DecorImageSticker`,
  from a content-addressed blob or a bundled pack), `drawing` (`DecorDrawing`,
  timed strokes), `shape` (`DecorShape`).
- User library `finalier.decor-library.v1` (`DecorLibraryDocument`): saved
  stickers and imported packs. Merging never overwrites an existing entry.
- Imported images are content-addressed blobs in the project package; the
  bundled pack is referenced by pack and asset name, never copied into projects.

## Owners

| Concern | Owner |
|---|---|
| Value types, codec, bounds, animation, timeline and handwriting-replay rules, built-in presets | `finalier-kit` → `FinalierDecorKit` (Foundation only) |
| Text layout and drawing (Core Text, Core Graphics) shared by both apps | `finalier-kit` → `FinalierDecorRenderKit` |
| FINALiER state, undo, save/open of the blob, selection | `ios/Taption/UI/Release/Features/Decor/` (`DecorCoordinator`) |
| The only `ContentViewModel` surface | `ContentViewModel+Decor.swift`, a thin bridge |
| Export | a decoration adapter into `ExportOverlayCompositionPlan` (`TaptionVideoOutputKit`), ordered main video → overlays → decoration → subtitles |
| Timeline bars | the multi-layer timeline owner (`LAYDRG1205`). Decoration supplies `DecorLayerBar` and the move/trim/cut rules; it does not edit timeline core files |

`ContentViewModel` holds no decoration state. The editor canvas hosts the
decoration surface as one retained UIKit layer host so the SwiftUI view depth
of the `ContentView` chain does not grow (1 MB main-stack budget).

## Timeline behaviour

- A cut removes its frames from every item: an item wholly inside the cut is
  dropped (and reported so undo can restore it), one that straddles it is
  shortened, later ones shift left.
- An attached item follows its subtitle segment with its lead and tail offsets.
  If the segment is deleted the item stays where it was and becomes free.
- Move keeps the length and stays inside the project; trim keeps at least one
  frame.

## Stages (built together, verified in this order)

1. Text stickers (font, fill, outline, shadow, backdrop, sticker edge), 30
   original presets, Fluent Emoji pack, kaomoji, shapes and hand-drawn marks;
   place, scale, rotate, snap, order, lock, hide; save/reopen; preview; export.
2. Gradient and hollow fills, up to three outlines, glow, extrusion, curved
   text, per-letter variation, speech bubbles and labels; in/out/loop animation
   by whole, line, word or letter; my stickers; photo subject cutout (Vision);
   subtitle line copied into a sticker.
3. Apple Pencil handwriting with replay in the order and speed written
   (PencilKit capture, own stroke model); the write-on reveal for fonts
   (reading order, not real stroke order: no commercial-use Hangul stroke-order
   data exists); animated image stickers (GIF/APNG); sticker pack export/import.

Later, not in this batch: Lottie/vector animation packs, 3D text, tracking a
sticker to a moving subject.

## Licences

Apple frameworks only for layout, drawing and capture. Bundled assets must be
MIT, Apache 2.0 or OFL and each gets a notice under
`Resources/ThirdPartyNotices`. Excluded: GPL editor code, OpenMoji (CC BY-SA),
KanjiVG and Make Me a Hanzi data, libass.

## Proof required before it ships

- Kit: byte-level round trip, unknown-item preservation, bounds, animation
  endpoints and determinism, cut/attachment rules (`FinalierDecorKitTests`).
- Render: the same plan produces the same pixels for preview and export at two
  sizes.
- App: save/reopen round trip; export frame check; undo of every edit.
- Physical device: gestures on the video, Pencil capture and replay, export
  watched on the iPad, one shared project opened by BOKKI Editor.
