# Emoticons in Final Cut Pro and LumaFusion exports (design record, not shipped)

Status 2026-12-13: owner decided Final Cut form and animation (see "Owner
decisions"); LumaFusion is deferred until a sample archive exists.

Owner request 2026-12-13 (`EMOSEG1213`): emoticons are separate from
subtitles, and they must reach Final Cut Pro and LumaFusion. "Study the FCPXML
format and find out how to apply it." This record is the research and the
proposal. Nothing here is implemented. It changes one product rule of
`TEXT_STICKER_DECOR_DESIGN.md` ("decoration never changes FCPXML output").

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

The transparent subtitle video does not draw decoration, contrary to
`TEXT_STICKER_DECOR_DESIGN.md`. Either the renderer gains the decoration
overlay or the document is corrected; owner's choice, tracked in
`ACTION_ITEMS.md`.
