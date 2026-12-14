# Emoticons in Final Cut Pro and LumaFusion exports (design record)

Status 2026-12-14: the Final Cut part is in source (`FCPEMO1214`, see "Final
Cut implementation"); not yet imported into Final Cut on a Mac. LumaFusion is
deferred until a sample archive exists.

Owner request 2026-12-13 (`EMOSEG1213`): emoticons are separate from
subtitles, and they must reach Final Cut Pro and LumaFusion. "Study the FCPXML
format and find out how to apply it." This record is the research and the
proposal. It changed one product rule of `TEXT_STICKER_DECOR_DESIGN.md`
("decoration never changes FCPXML output"); the rule now names the Final Cut
emoticon clips.

## What the app writes today (source read 2026-12-13, `origin/main` a4f85d17d)

- Final Cut: `Core/Release/Export/FinalCutProjectExport.swift` writes FCPXML
  1.10 as text. Subtitles are `<title>` (Basic Title) or `<caption>` elements on
  lanes 1, 2, 3… packed greedily (`captionPlacements`). No still-image asset,
  no connected `<video>` clip and no `adjust-transform` exist yet.
  `FinalCutProjectBundleExport.swift` zips `<name>.fcpxml`, an optional `.srt`
  and a `Media/` folder; media can be referenced as `Media/<file>`.
- LumaFusion: `Core/Release/Export/LumaProjectExport.swift` writes the
  LumaFusion project archive itself (`.lfarchive` = one JSON object graph;
  a new project is a `.lfpackage` = uncompressed zip of that archive plus the
  media). Subtitles become title clips on an overlay track (`trackOffset` > 0).
  Video clips carry no transform; no picture clip type is written yet.
- Decoration reaches only the burned export (`BurnedSubtitleVideoExportRenderer`
  draws it under the subtitles). The transparent subtitle video
  (`SubtitleVideoExportRenderer`, HEVC with alpha) declares `decorData` but never
  draws it, although `TEXT_STICKER_DECOR_DESIGN.md` says it does. (Checked:
  the renderer has no reader of `decorData`.)
- `FinalierDecorRenderKit.DecorRenderer.draw(item:atFrame:in:environment:)`
  draws one item into any context, so one PNG per item is possible; the kit has
  no PNG encoder (ImageIO in the app is enough).

## Final Cut Pro: what FCPXML offers

From Apple's FCPXML reference (Story Elements, Timing Attributes,
adjust-transform, adjust-blend, Animation, Roles, Bundle Reference):

- A PNG with alpha is an `<asset hasVideo="1">` with a `<media-rep
  kind="original-media" src="…">`. It is placed as an anchored
  `<video ref lane="N" offset start duration>` inside the main clip. Higher
  lanes composite over lower lanes.
- `adjust-transform`: `position` is a percent of the frame **height** from the
  center, y up; `scale` is a factor (1 = 100 %); `rotation` is degrees,
  counter-clockwise. `adjust-blend amount` is opacity 0…1. Any of them can be
  keyframed (`<param name="position"><keyframeAnimation><keyframe time value
  interp/>`), time in the clip's local time.
- A clip's `role` (for example `role="Emoticons.Emoticons-1"`) is a role the
  user can show, hide and export separately in Final Cut's Timeline Index.
  Subtitles keep the Titles or caption roles, so emoticons stay separate.
- Optional: all emoticons in one compound clip (`<media><sequence>` +
  `<ref-clip>`), movable as one block and still editable inside.
- No FCPXML primitive exists for frame-by-frame motion (handwriting replay,
  typewriter, loops). Those need a short movie with alpha.

Proposal (Final Cut):

1. Each emoticon item → one PNG at the size it has on the export canvas
   (`DecorRenderer.draw` of that item alone, transform removed), copied into
   the bundle's `Media/`.
2. One anchored `<video>` per item, `role="Emoticons"`, on lanes above the
   highest subtitle lane, ordered by `layer` (back to front). Two overlapping
   items never share a lane.
3. `<adjust-conform type="none"/>` so scale 1 is the PNG's own pixels, then
   `adjust-transform position` = ((cx − 0.5) × W / H × 100, (0.5 − cy) × 100)
   from `DecorTransform.centerX/centerY` (0…1 from the top-left), `rotation` =
   −`rotationDegrees`, `adjust-blend amount` = `opacity`.
4. Entrance/exit fade, pop, zoom and slide → keyframes. Items whose motion has
   no keyframe form (handwriting replay, typewriter, loops) → one short
   HEVC-with-alpha movie per item instead of a PNG, same lane and role.
5. Unverified until tried in Final Cut: still `duration`/format form, bundle
   relative `src`, `adjust-conform` on a still. Acceptance needs an import into
   Final Cut on a Mac, not a document check.

## LumaFusion: what is possible

- LumaFusion exports FCPXML but has no documented FCPXML **import**, so the
  Final Cut file is not a route into LumaFusion.
- The app already writes LumaFusion's own project archive, which is the route.
  Emoticons would go on their own overlay track(s) above the subtitle track,
  as picture clips (one PNG per item) with position, scale, rotation and
  opacity, or as alpha movies for animated items.
- The archive format is not public. The picture-clip and transform keys are
  not in our code yet and must be read from a real LumaFusion archive: a
  project with one PNG on an overlay track that has been moved, scaled, rotated
  and faded, exported as a project archive. Guessing the keys risks a project
  LumaFusion refuses to open.
- Fallback that needs no new keys: one transparent movie of all emoticons on
  one overlay track (not editable per sticker).

## Owner decisions (2026-12-13)

1. Final Cut form: **one editable PNG clip per sticker with an "Emoticons"
   role** (choice 1-1). Not one flattened transparent movie.
2. Animated stickers: **keyframes where FCPXML can express the motion, a short
   alpha movie per item otherwise** (choice 2-1). Not a settled still.
3. LumaFusion: **later** (choice 3-1). The route is the app's own LumaFusion
   archive with emoticons on their own overlay track(s); it starts when a
   sample archive made in LumaFusion is available (one PNG on an overlay
   track, moved, scaled, rotated and faded, exported as a project archive) so
   the picture-clip keys are read, not guessed. Tracked in `ACTION_ITEMS.md`.

## Related fix found on the way

The transparent subtitle video did not draw decoration, contrary to
`TEXT_STICKER_DECOR_DESIGN.md`. Owner chose the renderer fix (2026-12-14,
`DECVID1214`): `SubtitleVideoExportRenderer.renderWithDiagnostics(decorData:)`
draws the same `DecorExportOverlay` bitmap as the burned export under the
subtitles. The sparse frame loop treats the decoration key as part of a
frame's content and stops at every item start/end, at an exit animation's
first moving frame and on every frame while an item moves
(`SubtitleVideoExportDecorSchedule`, `DecorExportOverlay.nextChangeFrame`).
Still open: a decoration-only project (no captions) is refused by
`makePlan` ("no subtitles"), and the encoded file is a device check.

## Final Cut implementation (`FCPEMO1214`, 2026-12-14)

- Owners: `Core/Release/Export/FinalCutDecorExportPlanner.swift` (pure plan:
  form, lanes, transform, keyframes, media size),
  `FinalCutDecorExportMedia.swift` (PNG through ImageIO, movie through the
  transparent subtitle video's HEVC-with-alpha encoder
  `SubtitleVideoExportRenderer.makeHardwareAlphaEncoder(width:height:fps:)`),
  the `decorations:` input of `FinalCutProjectExport.makeXML`, and the bundle
  bridge `ContentViewModel+FinalCutBundleExport.swift`. Only the Final Cut
  bundle passes decoration; every other FCPXML writer is unchanged.
- Visible items (not hidden, at least one frame, opacity above 0) in
  stacking order (`layer`, then document order). Each item's media is
  `Media/FINALiER-Emoticon-NNN.png` (or `.mov`), drawn by `DecorRenderer` with
  the item centred, its scale and flip kept, its position, rotation and
  opacity removed. The media is the item's natural box at its scale on the
  sequence frame plus room for outline, shadow and glow (0.2 × the longer
  natural side + 80 reference pixels a side), even sides, at most 8192.
- One anchored `<video>` per item (`role="Emoticons"`), lane = highest
  subtitle lane + the item's emoticon lane. Emoticon lanes: an item goes one
  lane above every earlier (further back) item it overlaps in time, so lanes
  keep the stacking and two overlapping items never share a lane.
- Each clip carries `<adjust-conform type="none"/>`, `<adjust-transform
  position="x y" scale="1 1" rotation="r"/>` with x = (cx − 0.5) × W / H × 100,
  y = (0.5 − cy) × 100, r = −rotationDegrees, and `<adjust-blend amount>` =
  opacity. Offsets follow the subtitles' rule: local to the spine element, an
  item crossing a cut is split, and each piece keeps the item's own time in
  `start` so keyframes stay in place.
- Form: still (no motion) → PNG. Fade, pop, zoom, bounce, stamp, spin and the
  four slides of the whole item → PNG plus keyframes sampled from the app's
  own `DecorAnimationEvaluator` at every frame of the entrance and the exit
  (linear interpolation), for position, scale, rotation and opacity; only
  parameters that move get a track. Loops, typewriter, write-on, blur, text
  moving by line/word/letter, animated images and handwriting replay → one
  HEVC-with-alpha `.mov` per item with the motion inside; its box is widened
  to the motion's reach.
- A project without decoration writes byte-identical FCPXML (test
  `projectWithoutDecorationWritesTheSameXML()`; existing FCPXML tests pass
  unchanged).
- Still unverified until imported into Final Cut on a Mac: the still asset
  form (`duration="0s"`, `FFVideoFormatRateUndefined`), `start` on a still,
  keyframe times in the clip's own time, `adjust-conform` on a still, the
  `Media/` relative `src`, and the HEVC-with-alpha movie's transparency.
