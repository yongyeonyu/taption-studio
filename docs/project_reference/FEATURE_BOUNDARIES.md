# Taption feature ownership contract

This contract applies to every net-new feature after the current stabilization
baseline. It prevents feature state, async lifecycle, persistence and UI
coordination from accumulating in the app-wide `ContentViewModel` extension
set.

## Boundary files

Feature sections live by area; open only the one that matches the work.

| File | Covers |
|---|---|
| [`boundaries/architecture.md`](boundaries/architecture.md) | Component registry, dependency graph and the thermal workload ladder. |
| [`boundaries/editor-timeline.md`](boundaries/editor-timeline.md) | In-place clip reorder, caption and decoration links, touch widget, transitions, hidden clips (stored/drawn timeline), undo/redo, signed time editing, silence segments and playback rate. |
| [`boundaries/editor-ui.md`](boundaries/editor-ui.md) | Help, keyboard, project browser, popups, proofreading, find/replace, style presets/Brand Kit, theme and the iPhone portrait state/tool dock. |
| [`boundaries/speech-analysis.md`](boundaries/speech-analysis.md) | VAD, STT (unified model list, Cohere 8 GB gate, opt-in cloud STT), learning, translation tracks, AI settings sub-tabs, AI assist (filler/silence cleanup, `AIASST1128`), external AI connection (`FEAT-028` Phases 1–4), audio enhancement, cut analysis, shared speech runtimes and Auto Caption ownership. |
| [`boundaries/export-video.md`](boundaries/export-video.md) | Loudness, WebVTT, AV1, subtitle rendering/overlay, jamo typing effect, subtitle emphasis, decor/emoticon export (`FCPEMO1214`, `DECVID1214`), burned and smart-cut export. |
| [`boundaries/project-storage.md`](boundaries/project-storage.md) | FINALiER package (`finalier-kit`), project settings, Files-visible storage, storage breakdown, temp/cache routing, offline review package, queue traces and problem reports. |
| [`boundaries/batch-queue.md`](boundaries/batch-queue.md) | `QUE930F258` queue ownership. |

## Sibling app boundary (BOKKI Editor)

BOKKI Editor is a separate app, not a module of this one. Both read and write
the same `.finalier` package, so the shared surface is a file format and a Swift
package, never app code.

| Owner | Covers |
|---|---|
| FINALiER (this repo) | Caption and subtitle pipeline, speech analysis, smart-cut (lossless) export, project browser and package persistence. |
| BOKKI Editor (`~/Documents/BOKKI Editor`) | Multi-track NLE editing: video/overlay/audio lanes, per-clip volume and speed, transitions, its own cut engine and rendered verifier. |
| `finalier-kit` (`~/Documents/finalier-kit`, shared) | `timeline.json` clip record and schema names, `FinalierTimelineMapping`/`FinalierTimelineGeometry` (deleted-clip display), `settings.json` keys, package layout and codec. |
| `finalier-kit` → `FinalierDecorKit` / `FinalierDecorRenderKit` (shared, `FEAT-034`) | Text stickers and decoration: the `decor.json` document and codec, animation, cut/attachment and handwriting-replay rules, built-in presets, and the one text-layout and drawing path both apps use. Contract: `docs/product_behavior/TEXT_STICKER_DECOR_DESIGN.md`. |

- The kit is consumed as a git-tracked symlink (`ios/Packages/FinalierProjectFormatKit`
  → `../../../finalier-kit`). A format change is therefore a kit commit and a
  tag, never an edit under `ios/`.
- Neither app writes a second copy of a kit algorithm. If the kit does not expose
  what one app needs, extend the kit — the sibling app then gets the same
  behaviour by construction.
- Owner decision 2026-12-05 (`LAYDRG1205`): FINALiER grows timeline layers
  (overlay lanes and sound lanes, any number of them) in stages; the record is
  `docs/product_behavior/TIMELINE_LAYERS_DESIGN.md`. This replaces the earlier
  rule that overlay and music/SFX lanes stay in BOKKI. Lane data is a kit
  format change with both readers, never an app-private key. Conversely BOKKI
  does not grow the caption/speech pipeline.
- Text stickers and decoration (`FEAT-034`, owner 2026-12-05): both apps show
  them, so their data, rules and drawing live in the kit and each app adds only
  its own screens. FINALiER state belongs to `UI/Release/Features/Decor/`,
  reached through one thin `ContentViewModel+Decor.swift` bridge; timeline bars
  belong to the multi-layer timeline owner, which consumes `DecorLayerBar`.
  Until that owner exists the Emoticon Canvas row (`EMOCNV1209`) is its first
  consumer: `DecorEmoticonCanvasLayout` (one-row stacking order, frame-to-x
  on any mapping, touch and drag rules), `DecorEmoticonCanvasView` (the bars
  and the menus shown in the subtitle editor's place) and
  `DecorEmoticonSegmentRowView` (the row on the zoomed timeline, drawn through
  the shared `TimelineViewportCanvas`, `EMOSEG1213`), `DecorHandwriting.swift`
  and `DecorHandwritingInkEngine.swift` (nearly full-screen handwriting pad
  opting out of stage gestures via `VideoSurfaceControlExclusion`, One-Euro
  filtering, variable-width calligraphic outlining, Catmull-Rom/RDP, QuickShape
  snapping, stroke eraser and writing-effect replay speeds, `HWDONE1213`,
  `HWUX1215`),
  `DecorAddMenuTab.swift`, `DecorEmojiPack.swift` and `DecorStudioAssets.swift`
  (392 original illustrations in 43 categories plus an all-stickers view, with stable asset keys independent of menu grouping) stay in
  `UI/Release/Features/Decor/`. `SubtitleSegmentsPanelView`
  only places the row and the emoticon lane inside the global canvas box, and
  `SubtitleSegmentsPanelLayoutMetrics` only gives it height; which menu is
  open is `DecorCoordinator` state, never `ContentViewModel`'s.
- `STKGRD1227` keeps preview grid visibility and spacing in
  `VideoPlayerPanelView`. During video adjustment its original guides take
  precedence. `DecorCanvasGridPolicy` supplies lines and snapped centers in
  canvas coordinates to the preview and `DecorCanvasOverlay`. Only the final
  item transform reaches the document. Both timeline lanes use
  `DecorEmoticonCanvasLayout.depthBands` for five shades of visible overlap.
  The Studio artwork and catalog are generated from
  `ios/Scripts/studio_stickers/`. Keep existing bundled keys and the Fluent
  resources readable through `DecorImageProvider` for older projects.
- `EMOXFM1227` keeps screen-space selection handles, proportional sizing
  and two-touch geometry in `DecorCanvasTransform`. `DecorCanvasUIView`
  owns finger tracking and the gesture baseline. `DecorCoordinator`
  supplies the live transform to the preview through `canvasTransformChanged`.
  Timeline and property edits retain their published preview. The last
  touch commits one existing `DecorTransform` through the decoration binding.
  Cancellation, document replacement and read-only mode discard the preview.
  Handles and guides stay out of the saved project and exported video.
- CNVNLE1227 keeps bubble placement, style selection, ink sequencing and
  displayed-frame time edits in DecorStudioPolicy. DecorTabView previews
  transient styles. ContentViewModel+Decor commits through DecorCoordinator.
  The NLE registration in ContentViewModel+SubtitleEdit records both decor
  snapshots in the clip edit. FinalierDecorKit stores optional CaptionBubble
  settings, and FinalierDecorRenderKit measures soft lines and draws the
  resolved backdrop. A bubble copies a cue and leaves subtitle data intact.
- `EMOTXT1227` keeps the text being composed in `DecorCoordinator` by
  sticker ID. `DecorStickerTextInput` forwards keyboard changes, including
  marked text. `DecorCanvasOverlay` uses the draft for drawing and selection
  bounds and shows the whole text during an entrance effect. `DecorTabView`
  consumes the draft once on focus loss, selection change or dismissal.
  Only committed text reaches undo history, the project and export.
- Handwriting sound uses the existing drawing preset ID and recorded ink.
  `DecorHandwritingPenMonitor` owns transient pad audio for real touch samples
  only. `DecorHandwritingStrokeAudioEngine` owns tip contact, friction and
  motion mapping. `DecorHandwritingSoundPlayer` owns auditions and editor
  players. `DecorHandwritingAudioMixComposer` keeps overlapping export cues
  on independent tracks. Bank layout and CC0 sources live in
  `ios/Scripts/generate_handwriting_sfx.py`.
- A format change needs both readers. `readableSchemas` is a set, and an older
  reader must treat a missing optional key as its documented default
  (`is_deleted` absent means "nothing was deleted").
- Proof for a format change is a byte-level round trip plus one shared project
  opened by each app. A green build in one app proves nothing about the other;
  `docs/project_reference/boundaries/project-storage.md` owns the package side
  and [`boundaries/export-video.md`](boundaries/export-video.md) owns the
  smart-cut differences that are deliberate.

## Define the boundary before source edits

Before implementation, add the feature's exact primary owner and focused tests
to `CODEMAP.md`. Select one owner for each required layer:

| Responsibility | Default source shape |
|---|---|
| UI state, intents, presentation model and coordinator | `ios/Taption/UI/Release/Features/<Feature>/` |
| UI-free policy, timing, algorithms and resource decisions | the closest `Core/Engine/`, `Core/Release/` or `ios/Packages/` domain |
| Project schema, codec and migration | the closest `Core/Common/Project/` owner |
| App composition bridge | a narrow `ContentViewModel+<Feature>.swift` adapter |
| Focused proof | matching unit tests plus the required simulator or physical lane |

Use only the layers the feature actually needs. A feature folder is an ownership
boundary, not permission to create duplicate policy or storage.

Worked example, the optional Cohere Transcribe engine (`CTR1208A03`): the
choice is the Auto Caption list's STT1 pick (`STTUNI1213`; the list's rules
live in `Core/Release/Speech/SpeechRecognitionModelList.swift`); the run,
its text rules and the device gate are UI-free owners in
`Core/Release/Speech/Cohere/`; the model files have one persistence owner,
`CohereTranscribeModelInstaller`; the run gate and the download center live in
`UI/Release/Features/CohereRecognition/`. `ContentViewModel` holds the gate and
routes one armed run into the existing chunk-to-subtitle path; it owns no
download, retry or timing rule of the engine. Nothing is written to the
project format.

## ContentViewModel boundary

`ContentViewModel` may:

- construct the feature owner from existing app dependencies;
- route user intent into the feature coordinator;
- project immutable feature presentation state into existing views;
- apply an explicit feature result to the owning project/document API.

`ContentViewModel` must not become the feature's:

- state machine or navigation lifecycle;
- model-download, analysis-job or cancellation owner;
- cache, retry, debounce or resource-pressure policy;
- persistence schema, codec or migration implementation;
- algorithm or duplicate source of timing/frame truth.

Feature-owned async work must have cancellation, stale-result rejection,
memory/thermal handling and a single publication owner before it is connected
to the app model.

## Target app composition

Grow the app through independently testable owners rather than additional
shared mutable `ContentViewModel` state. Introduce only the owners needed by an
approved feature, using this target composition as the direction:

```text
AppCoordinator
├── ProjectStore
├── MediaStore
├── TimelineStore
├── TranscriptStore
├── SubtitleStore
├── SpeechAnalysisStore
├── SpeakerStore
├── StyleStore
└── ExportStore
```

- Stores own domain state and mutations through explicit commands.
- Cross-feature reads use immutable snapshots with a named generation.
- Cross-feature writes route through the destination owner's command API.
- A presentation packet may combine snapshots for one screen, but it may not
  become a second mutable document.
- Transcript, Subtitle, Script, Translation, edit decisions, Voice Clip and
  Word Motion remain separate domain meanings even when one derives another.

Extract an existing responsibility when an approved feature or reproduced bug
needs that boundary, or in a staged behavior-preserving wave the owner approved
(`FEAT-013`). Project persistence and canonical Transcript are the first
extraction candidates; do not start a whole-app rewrite.

## Integration gate

A net-new feature is not ready to merge until:

1. `CODEMAP.md` names its owners and focused proof;
2. the feature can be tested without constructing unrelated app subsystems;
3. its app bridge contains composition and result application, not hidden
   feature state;
4. project-format changes have explicit compatibility and migration behavior;
5. disabling or removing the feature restores the prior workflow without stale
   tasks, caches or UI state;
6. source FPS, frames, subtitle timing, project data and export truth remain
   unchanged unless the owner explicitly approved that product-contract change.

## Existing code

Do not perform a wholesale legacy refactor merely to satisfy this contract.
Keep stable behavior intact. Apply the boundary when a new feature begins, and
extract an existing responsibility when that feature, a reproduced bug or an
owner-approved wave (`FEAT-013`) requires the same owner. Each extraction remains
its own reviewed change.
