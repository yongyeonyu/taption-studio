# Export and video-output boundaries

Loudness, WebVTT, AV1, subtitle rendering/overlay, jamo typing effect, subtitle emphasis, decor/emoticon export, burned and smart-cut export. Part of the [feature ownership contract](../FEATURE_BOUNDARIES.md).

## Burned-video loudness normalization

- `Packages/TaptionVideoOutputKit` (`StreamingLoudnessNormalizer.swift`) owns
  streaming integrated loudness, true-peak measurement and uniform PCM gain;
  the app file `Core/Release/Export/StreamingLoudnessNormalizer.swift` is a
  typealias adapter. The burned-video renderer measures the final edited audio, applies gain to the
  continuous export audio and reads the encoded result back. WebM Opus has a
  format-specific decoded readback in `AV1WebMExportCoordinator.swift`.
- `BackgroundBurnedExportJobStore.swift` owns the opt-in settings, input
  identity, measurement and single correction attempt in the durable job.
  The runtime orchestrates measurement, render, readback and fail-closed peak
  validation. `ContentViewModel+BackgroundBurnedExport.swift` only snapshots
  the app setting; Smart Cut's source-copy path is outside this feature.
- Streaming analyzer, job-store and settings tests own focused proof. A
  hardware export and listening/thermal check remain separate physical gates.

## WebVTT subtitle export

- `Core/Common/WebVTT/WebVTTFormatter.swift` owns the WebVTT header, cue
  timestamps, text escaping and per-line voice annotations. It consumes the
  existing FPS-corrected subtitle snapshot and preserves cue order, overlap
  and silent-gap filtering without changing the SRT serializer.
- `UI/Release/Features/Export/WebVTTExportDocument.swift` owns UTF-8 file delivery;
  `ContentViewModel+Export.swift` and the footer route only connect the
  existing subtitle snapshot to that document. Exporting VTT does not modify
  SRT style defaults or the native project schema.
- Formatter, model export and footer contract tests own direct proof. Safari
  subtitle-track playback is a separate simulator display gate.

## AV1 workflow boundary (`AV1R4M2Q7V`)

- `Core/Codecs/MediaIngestCodecPolicy.swift` owns content-derived import
  admission. `Core/Codecs/MediaCodecAV1OutputPolicy.swift` owns output preset,
  profile, rate-control and backend selection. Both are UI-free and fail closed;
  neither may create files, choose a silent HEVC substitute or claim a backend
  from a codec constant alone.
- Existing `Core/Release/Media/AV1*.swift` services own bounded compatibility
  derivatives. `AV1EncodedMediaCache.swift` owns exact source/policy identity,
  atomic publication and reuse. The original media remains canonical and is
  never replaced by a derivative.
- `Packages/TaptionDav1d/` owns the pinned permissive AV1 decoder.
  `Packages/TaptionWebMCodecs/` is the only Matroska/WebM parser and owns the
  narrow AV1/Opus packet and mux seam consumed by
  `Core/Release/Media/AV1WebMExportCoordinator.swift`. No libaom encoder is
  admitted; one may enter only as a separately pinned package after code,
  model-free artifact, patent, notice and reproducibility admission, and may
  not turn into a generic codec framework.
- `UI/Release/ContentViewModel+AV1Transcoding.swift` bridges the AV1 detection
  and transcoding prompt (`Core/Release/Media/AV1HEVCTranscodingService.swift`)
  to the current project and export snapshot; it owns no packet queues, encoder
  sessions, cache lifecycle or project persistence.
- WebM with AV1 video and Opus audio is the first AV1 output container. AV1
  output is opaque. Alpha remains an explicit HEVC-with-alpha route. Hardware
  AV1 is selected only after public session/profile probing and a short
  readback; otherwise only an admitted libaom backend may run. Unsupported
  profile, missing muxer, cancellation or failed readback publishes no partial
  output and may only offer, never auto-select, an HEVC alternative.
- Focused proof starts with `MediaIngestCodecPolicyTests`,
  `MediaCodecAV1OutputPolicyTests`, independent encoded-container readback,
  permissive dependency/private-symbol audits, cache/cancellation tests and
  physical frame, PTS, color, audio, memory and thermal evidence.

## Editing package extraction boundary

- `Packages/TaptionCoreEngine/SubtitleEditing/` owns the immutable UI-free
  subtitle interaction session, presentation delta, overwrite resolution,
  shared-seam decision and commit plan. Inputs and outputs are frame-native and
  `Sendable`; app subtitle models and native pointer coordinates do not cross
  this boundary.
- `PackagedSubtitleEditModeDecisionPolicy` owns only pencil/F2 edit-entry
  decisions and declares playback, zoom, recenter and commit intent. Keyboard
  prewarming, responder acquisition, Pencil touch filtering, SwiftUI mounting,
  diagnostics, document mutation, Undo and autosave remain in the app.
- The app engine adapter converts package DTOs once. It may forward a package
  result but must not retain a second executable copy of the state transition
  or overwrite policy.
- Focused proof starts with package session/controller and edit-entry tests,
  then app conversion, stale-revision, input-scene and callback-publication
  tests.

## Subtitle video-output package boundary

- `Packages/TaptionSubtitlePolicy/` owns the sole immutable render/canvas plan
  for style preview, player, fullscreen, transparent subtitle video and burned
  video. App and output adapters may rasterize the plan but may not calculate
  independent font size, placement, background, avatar or safety margins.
- Source package `Packages/TaptionVideoOutputKit/` owns app-independent DTOs,
  ordered half-open overlay layers, frame append/buffer bounds, source-fidelity
  encoding decisions, thermal scheduling and the required-hardware
  AVFoundation/Core Image/Metal/VideoToolbox runtime. It depends on
  `TaptionSubtitlePolicy` and never imports the app, SwiftUI, app settings,
  project stores or localized copy.
- App export bridges (`ContentViewModel+Export*.swift` and narrow adapters)
  own menus, security-scoped URLs, project snapshot conversion, progress/status
  publication, Photos/share delivery and cleanup. Unsupported H.264, HEVC or
  HEVC-with-alpha output fails before a destination file is created; no
  software encoder or export-session fallback is permitted.
- `Core/Release/Export/ExportThermalPacer.swift` owns the duty-cycle thermal
  window state both render loops pace through; each loop keeps its own pause
  wait, cancellation teardown and activity reporting.
  `Core/Release/Export/SubtitleExportFileNaming.swift` owns the shared file
  type, even render size and sanitized output stem.
- `VideoOutputSamplePipeline` owns bounded immutable in-flight pixels, ordered
  encoder callback consumption, writer backpressure and final drain. Transparent
  output uses at most three frames and a 64 MiB input-pixel budget (one-frame
  floor for larger canvases); encoder-internal allocations remain separate.
  The app renderer shares canonical drawing with still/burned overlays and
  draws transparent output directly into BGRA storage without an intermediate
  CGImage. Source FPS, sparse timestamps, alpha and explicit track end remain
  unchanged; completion is published only after mux and writer finalization.
- Focused proof starts with SubtitlePolicy geometry parity, then package
  overlay/append/encoding/thermal/hardware tests, public consumer and import
  boundaries, app export adapters, serialized generic build and separate
  physical H.264/HEVC/alpha parity.

## Background burned-video export boundary (`BGR920A001`)

- `Core/Release/Export/BackgroundBurnedExportJobStore.swift` owns only the
  versioned Codable job snapshot, durable state, immutable input references,
  atomic chunk publication and recovery validation. Job payloads are app
  support data, excluded from cache eviction and backed up only according to
  the export-workspace policy; it does not modify project schema.
- `UI/Release/Features/BackgroundBurnedExport/BackgroundBurnedExportCoordinator.swift`
  owns one app-wide output job, run-generation admission, target-project lock,
  pause/resume/cancel ordering, app-relaunch recovery and the separate OS
  continued-processing/GPU capability adapter. It does not share analysis job
  state or move rendering policy into `ContentViewModel`.
- `ContentViewModel+BackgroundBurnedExport.swift` captures the export request
  once and bridges the coordinator to the existing project/media APIs. Runtime
  AVFoundation objects are never persisted: source media, clip/frame mapping,
  transitions, audio mapping, captions, style, canvas and reference width must
  be frozen into a reopenable local snapshot before the job becomes resumable.
- `BurnedSubtitleVideoExportRenderer.swift` owns frame-range rendering and
  continuous timeline audio; `AV1WebMExportCoordinator.swift` owns WebM packet
  assembly. Video chunks publish atomically only after encoder/writer close,
  frame-range/count and format validation. AAC/Opus remain one continuous
  stream; incomplete audio or assembly restarts only that stage.
- App-root presentation owns the persistent small progress indicator and
  detail controls. Localization and semantic theme tokens remain the UI
  owners. Photos/file delivery retains the completed output until the result
  state is durable.
- Focused proof covers job-store crash points, single-job/project-lock state,
  stale run-generation callbacks, user/system pause precedence, chunk boundary
  content, continuous audio/priming, MP4/MOV/WebM reassembly and output
  delivery. Physical iPad/iPhone background and screen-lock behavior remains a
  separate gate; unsupported GPU/OS paths pause at a safe boundary.
- Resume is single-flight: a second resume while chunks are validated is
  ignored, and the record is re-checked after validation. Stored clip source
  URLs are absolute; `loadJob` re-roots a `file://…/<jobID>` prefix that points
  into a previous data container, and `loadActiveJob` removes an active job
  whose manifest cannot be read so it cannot occupy the single export slot.
  Entering the background only stops a job that is rendering; paused, failed,
  recovery and delivery-confirmation states keep their own state.

## Smart-cut (lossless) cut-video export boundary (`LLC929F253`)

- `Core/Release/Export/SmartCut/SmartCutVideoExporter.swift` owns the
  AVFoundation/VideoToolbox engine: source sample table, whole-GOP copy plan,
  container media-to-presentation PTS/DTS mapping, cut-GOP re-encode with
  keyframe decoder preroll, ready-track interleaving, sample-exact Float32 PCM
  audio and the soft `tx3g` subtitle track. Decoder preroll is trimmed before
  writing; reader failures never become silent successful exports. A delayed
  audio track's intentional silence is emitted in bounded chunks. Original
  sample rate/channel count are retained; mixed audio formats and non-linear
  compressed edit mappings are rejected. It holds no app or project state.
- `Core/Release/Export/SmartCut/SmartCutTimelineRequestBuilder.swift` owns the
  timeline contract: main-track video clips back to back from frame 0 with no
  gaps or overlaps, frame-exact source/output times, and cue extraction.
  Output boundaries use the explicit project timeline FPS; source boundaries
  use each source FPS. Exact rational duration equality rejects implicit
  retiming, invalid rates and overflow before an export can start.
  Transitions and filler are rejected by the caller before export.
- `Core/Release/Export/SmartCut/SmartCutExportNameStore.swift` owns persisted,
  actor-serialized `<source>_cut_01.mov` ordinal reservations. Reservations
  survive cancellation and restart; existing staging names are skipped and
  the engine refuses to overwrite an existing file. Filename sanitation and
  the bounded Unicode stem remain in the request builder. External Files
  delivery still uses the existing user-mediated destination flow.
- `ContentViewModel+ExportVideo.swift` only resolves runtime assets and reuses
  the shared export session, progress popup and Photos/file delivery; it adds
  no stored state. GPL LosslessCut/FFmpeg code is not used, only the technique.
- Lossless means bit-exact copied video GOPs and no additional lossy audio
  encode. Re-encoded video at arbitrary frame cuts is not bit-exact source
  video; do not describe every smart-cut output as fully lossless.
- Two differences from BOKKI Editor's cut engine are deliberate, not drift.
  (1) A cut inside a GOP is re-encoded from the preceding keyframe with decoder
  preroll, so FINALiER can cut on any frame; BOKKI copies whole packets and cuts
  on packet boundaries. (2) Audio is decoded and rewritten as sample-exact
  Float32 PCM with the original sample rate and channel count; BOKKI copies AAC
  packets. The first buys frame-exact cuts with a few re-encoded frames, the
  second buys a sample-accurate audio grid with a larger file. Neither is a
  defect, and neither may be "fixed" toward the other without a product
  decision.
- Container metadata is reduced on purpose. Only `mdta` capture provenance
  (`creationdate`, `location.ISO6709`, `make`, `model`, `software`) is carried,
  and only when every segment comes from one source. Identifiers that pair or
  flag the original — Live Photo content identifier, cinematic/spatial flags,
  `full-frame-rate-playback-intent` — would misdescribe a cut and are dropped.
  Measured on an iPhone 18 Pro Max 4K HEVC original: ten `mdta` keys in, five
  out (`ios/Reports/BOKKIALIGN/p23/result.json`).
- Tracks the cut cannot retime are dropped *and reported*, never silently lost.
  `mebx` per-frame camera/detection metadata (the payload Apple uses for
  Cinematic re-focus), extra audio tracks and timecode land in
  `SmartCutVideoExportDiagnostics.omittedSourceTracks` as `mediaType/codec`.
  Same measurement: six `mebx` tracks in, none out. The diagnostics are the
  contract; surfacing them as user copy is a separate, not-yet-approved change.
- Original sample rate, channel count and, above two channels, the source
  channel layout (`AVChannelLayoutKey`; the source format description's layout
  when it matches the channel count, otherwise the standard layout for that
  count) are written to the PCM output. Sources whose audio tracks disagree on
  sample rate, channel count or layout are rejected as `audio_format`.
- Spatial audio (`apac`) is not measured yet. Only the first audio track is
  decoded to PCM and the channel count is preserved, so a 4-channel spatial
  source would keep its channels and lose its spatial signalling. No `apac`
  original exists on the build machine, so this remains a code reading, not a
  proof — do not cite it as one.
- Focused proof: generated H.264/HEVC B-frame frame-ID/PCM/packet-hash oracle,
  30-minute minute cuts, reordered/deleted clips, filename reservations,
  subtitle track and builder mapping tests (`LLC003S297`). Physical playback in
  Photos/QuickTime/Final Cut and device timing remain separate gates.

## Unified subtitle rendering boundary

- `Packages/TaptionSubtitlePolicy/Sources/TaptionSubtitlePolicy/SubtitleRendering.swift`
  owns one immutable authored-style input
  and one immutable layout/raster plan. The plan resolves the canonical
  3840px-wide 4K/16:9 reference canvas, rounded horizontal-width scale,
  line/background/speaker geometry and glyph/effect safety insets. It has no
  SwiftUI, CoreText, AVFoundation, project or device dependency.
- Style preview, editor player, fullscreen, subtitle-only video and burned
  video must all request this same plan. The preview treats its visible frame
  width as 100%; every other surface supplies its actual visible or output
  width and aspect crop. No consumer may independently scale fonts, padding,
  corner radii, outline, shadow, spacing or speaker/avatar geometry.
- App adapters may resolve platform fonts and colors, draw the returned plan,
  cache rasters and composite media. Raster allocation must include the
  package-provided ascender, descender, outline, shadow and antialias safety
  margins before any final canvas crop. Speaker/avatar data remains optional
  input and is included only by the consumer that requests it.
- Authored style and existing project persistence remain unchanged. Focused
  proof compares normalized geometry and pixel bounds across preview, normal
  player, fullscreen, subtitle-only and burned output for every supported
  aspect ratio, including top-edge ascenders and maximum outline/shadow.

## Subtitle overlay presentation boundary

- `SubtitleStyleSettings` owns the persisted authored background width and
  height. The optional height decodes as `0` for legacy projects and remains
  independent from background margin; `SubtitleStylePopupView` owns the draft
  controls and commits both values through the existing style transaction.
- `SubtitleOverlayPresentationMetrics.swift` owns the canonical horizontal
  width projection. The style preview treats the configured video width as
  100% of its preview frame, while the editor player uses the visible video
  width and fullscreen uses the fullscreen video width. Text, background,
  outline, shadow, spacing and avatar metrics use that same rounded scale;
  placement and clipping continue to share the source/project canvas plan.
- `StyledSubtitleTextView.swift` and `SubtitleVideoExportRenderer.swift`
  consume the projected background width and height so preview, player,
  fullscreen and burned output preserve the same authored appearance.

## Ordered export-overlay and hardware-encoding boundary

- `Core/Release/Export/ExportOverlayComposition.swift` owns one immutable
  canvas plus ordered timed layers. Every layer carries stable identity, a
  half-open frame range, canvas geometry, opacity and z-order. The initial
  subtitle adapter declares text, background and avatar components; adding a
  sticker, free-text or video adapter may add layer payloads but must not
  replace the composition coordinator or alter canonical subtitle timing.
- Subtitle-only export starts with a transparent canvas at the selected project
  resolution and aspect ratio. Burned export starts with the transformed video
  frame at that same canvas. Both consume the same subtitle raster geometry and
  ordered-layer plan, so alpha output, preview, fullscreen and burned placement
  cannot derive separate coordinates.
- `BurnedSubtitleVideoEncodingPolicy.swift` scans every contributing source and
  derives one effective codec/profile/bit-depth/color/rate-control request from
  the highest-fidelity evidence. The selected canvas and frame-exact project FPS
  remain authoritative; missing source evidence cannot promote SDR to HDR,
  eight-bit to ten-bit or a low-resolution source to higher source quality.
- The final encoder is a required-hardware VideoToolbox session. The exact
  codec, profile, color and alpha configuration is prepared and its effective
  hardware flag and encoder identifier are read before an output file is
  created. An unsupported configuration is a localized blocking result; there
  is no software-capable encoder, AVAssetWriter codec fallback or
  AVAssetExportSession fallback.
- `TaptionEncoderHardwarePipelinePolicy` (alias of `HardwareVideoPipelinePolicy`
  in `BurnedSubtitleVideoExportRenderer.swift`) and the renderer own the bounded asynchronous compression
  handoff shared by burned and transparent-alpha output. Its scheduling values
  are adopted from the owner's first-party Taption Encoder repository at the
  recorded revision in the encoding-optimization audit. Studio continues to
  own quality selection, layer composition, HDR/color/alpha, audio, thermal
  response and positive hardware confirmation; no Taption Encoder UI, ads,
  software codec or third-party binary enters this boundary.
- Burned and flattened final H.264/HEVC output use one immutable internal
  `fast_hardware` performance mode. The direct encoder must have Apple's
  speed-priority property accepted before any output workspace is created;
  failure remains a blocking hardware-unavailable result. The mode does not
  change the selected canvas, project FPS, source-derived codec/profile/bit
  depth/bitrate/color or audio path, and it has no project persistence or UI
  state. Transparent HEVC-alpha subtitle output remains on the existing
  quality-preserving mode.
- `CANVENC1201`: final HEVC output takes its rate control from
  `TaptionVideoOutputKit` `BokkiHEVCWriterEngine.swift`, a provenance-pinned
  copy of the BOKKI Encoder (`yongyeonyu/taption-encoder` `8034ef7`) HEVC
  writer rule: `max(2 Mbps, width × height × fps × 0.25)` as the base rate
  (the source-scaled floor and 120 Mbps cap stay), and a one-second maximum
  keyframe interval set on the
  VideoToolbox session. Only the encode decision is copied; BOKKI Encoder's
  file-to-file reader, FFmpeg/libVLC fallback and ads/Stars gates are not.
  H.264 output and transparent HEVC-alpha output keep their existing rule.
  ADR: `docs/product_behavior/CANVAS_EXPORT_ENCODER_DESIGN.md`.
- Focused proof starts with overlay ordering/activation and canvas tests,
  adaptive mixed-source policy tests, required-hardware failure tests and
  subtitle preview/export parity, followed by physical H.264, HEVC and
  HEVC-with-alpha output evidence.

## Captions used for video output

`BatchCaptionQueueRunCoordinator` owns one transient existing/new-caption choice
for a Start intent when subtitle or burned video is selected and the queue has
completed captions. SRT-only and cut-only runs keep their existing route. Reuse
does not reset completed items; missing captions follow normal processing. New
generation protects the current editor, asks the queue store for proof-checked
immutable edited inputs, and admits new revisions only after destination and
authorization preflight. `BatchCaptionQueueSubtitleRegeneration` preserves old
revision artifacts and validates the original item against the current queue.
The new revision is processed once before the selected outputs run serially.

`SubtitleVideoCaptionChoiceCoordinator` owns the standalone editor's pending
choice/task. `ContentView` supplies document identity and existing export actions;
`ContentViewModel+ExportCaptionRegeneration` awaits the existing canonical run
and rejects failed, cancelled or superseded recognition before export. Regeneration
enables captioning for this invocation and retains edited cuts. Both flows use
`SubtitleVideoCaptionChoiceMenu` and the shared popup card. No new project schema,
persistent setting, renderer, or speech engine is introduced.

## Jamo typing effect boundary (`JAM1125A01`)

A presentation layer over selected caption lines. Caption text, timing and
ids never change.

- **Engine:** `Packages/TaptionSubtitlePolicy/.../JamoTypingEffect.swift` owns
  the two-set (두벌식) key model, the input-method automaton, the rhythm and
  the frame cue planner. It is UI-free and deterministic.
- **Value:** `Core/Common/TypingEffect/SubtitleTypingEffectSettings.swift` owns
  the per-project selection (line ids plus speed) and
  `SubtitleTypingEffectPresentation` (the preview text at a frame, and the
  export rows).
- **Persistence:** its own generation blob `subtitle-typing-effect.json`
  (`FinalierProjectPaths.subtitleTypingEffectRole`), written only when a line
  has the effect. The `settings.json` key set is the format kit's contract
  with the sibling app, so it is not used. A project without the blob has no
  effect. Stale ids are pruned at save.
- **Bridge:** `ContentViewModel+SubtitleTypingEffect.swift` handles the toggle
  and its Undo. The `SubtitleEditHistory` before/after snapshots and the
  dirty flag follow the canvas-settings pattern.
- **Preview:** the player overlay shows the typing state for the current
  frame (`VideoPlayerLocalizedSubtitleOverlay`, `TYPEFX1128`), the same state
  the burned export draws. The editor row keeps the full text.
- **Export:**
  - Overlay, burned and smart-cut video export receive cumulative rows from
    `subtitlesApplyingTypingEffectForExport`.
  - The user's SRT export is cumulative. The project's own SRT, autosave and
    backups keep one cue per caption.
- **Editor:** one settings menu,
  `UI/Release/Features/TypingEffect/SubtitleTypingEffectSettingsMenu.swift`
  (add; or a stepped speed slider over the four presets
  `SubtitleTypingEffectSpeedPreset` 0.75, 1, 1.5, 2, with remove bottom-left
  and cancel bottom-right). It opens from three places: the speaker popup's 타자 효과
  row, the row's double-tap menu and the timeline badge. The speed is one value
  per project, shared by every line, and a change is one Undo step.
- **Marks:** a typed line's editor text uses the green
  `SubtitleEditorRowTextRole.typingEffect` (overlap and unsaved colors win).
  Its timeline block shows a keyboard badge at the top-left
  (`SubtitleTypingEffectTimelineBadge.swift`); the badge posts
  `SubtitleTypingEffectCommandNotification`, which `ContentView` applies.
- **Edits:** the effect stays until the user turns it off. Text and timing edits
  keep the line id, so the export recomputes. Split and merge pass it on through
  `SubtitleTypingEffectSettings.inheriting(from:into:)` in the three
  `registerSubtitleEdit` paths; this is not a separate Undo step.

## Subtitle emphasis boundary (`EMPHDS1213`)

A presentation layer over caption words
([`SUBTITLE_EMPHASIS_DESIGN.md`](../../product_behavior/SUBTITLE_EMPHASIS_DESIGN.md)).
Caption text, timing, ids and speakers never change.

- **Value:** `Core/Common/Emphasis/SubtitleEmphasis.swift` owns the spans
  (line, phrase, occurrence, style, colour from a palette apart from the
  speaker colours), anchor matching, pruning, split/merge inheritance and the
  SRT tag writer `SubtitleEmphasisSRT`.
- **Persistence:** its own generation blob `subtitle-emphasis.json`
  (`FinalierProjectPaths.subtitleEmphasisRole`), written only when a caption
  has emphasis; spans whose words are gone are pruned at save. Autosave
  copies and close-restore carry it like the typing effect.
- **Bridge:** `ContentViewModel+SubtitleEmphasis.swift` adds and removes spans;
  each change is one `SubtitleEditHistory` step (`beforeEmphasis`/`afterEmphasis`).
- **Export:** only the user's SRT export writes tags
  (`srtExportContent(appliesEmphasis: true)`), inside the speaker
  `<font color>` wrapper of `SRTSpeakerColorCodec`. The project's own SRT,
  autosave and backups stay plain. Typing-effect rows carry no emphasis.
- **Preview and video (stage 4):** `SubtitleVideoExportRenderer` carries the
  spans on each rendered line and draws bold (next heavier face, or a
  same-colour outline pass when the family has none, as for the default bold
  caption), italic (slanted when the font has no italic face), underline and
  colour on every pass, so the player
  overlay raster, subtitle-only export and burned export look the same.
  ContentView injects the emphasis with the typing effect in one modifier
  (`SubtitleTextLayersEnvironment`); the background burned job carries it in
  its snapshot (`subtitleEmphasis`, nil for older jobs). Typing-effect lines
  and text art carry no emphasis.
- **AI proposals (stage 3):** `ExternalAIEmphasisTask` on the shared
  proposal engine sends caption lines only and keeps an answer only when the
  phrase is on that line, is not the whole line, crosses no span and leaves
  at most two places per line; colour proposals take the first emphasis
  colour. Accepting goes through `ProposedChapterMarkerBridge.applyEmphasis`
  (no new ContentView environment) into the emphasis owner, one Undo;
  typing-effect lines are skipped. Section in the AI settings AI Agent Connection tab.
- **Manual (stage 5):** selecting words in the editing field puts
  "Emphasize" (bold, italic, underline, four colours) first in the edit menu
  (`SubtitleEmphasisEditMenu`, `SubtitleEmphasisSpan.selection` keeps the
  exact occurrence); the row menu and its accessibility twin get "Remove
  emphasis" when the line has some. Both go through
  `ProposedChapterMarkerBridge` (`applyEmphasis`, `removeEmphasis`), one Undo
  each; typing-effect lines get no menu.
- **SRT import (stage 6):** `SubtitleEmphasisSRTImport` reads `<b>`, `<i>`,
  `<u>` and an inner `<font color>` in an emphasis colour as spans
  (`SRTParser.parseWithEmphasis`); a `<font>` wrapping the whole line stays
  the speaker for `SRTSpeakerColorCodec`. Every b/i/u tag leaves the caption
  text, so `SRTParser.parse` callers get clean text too. `loadSrt` adopts the
  emphasis as the saved state (`adoptImportedSubtitleEmphasis`). Export then
  import round-trips; text art keeps none.
- **Proof:** `SubtitleEmphasisTests`, `ExternalAIEmphasisTests`,
  `SubtitleEmphasisManualTests`, `SubtitleEmphasisSRTImportTests`,
  `SubtitleEmphasisRenderTests` (raster
  pixels), `ContentViewModelTests` emphasis tests; physical preview/export
  proof is separate.

## Decoration and emoticon export boundary (`FCPEMO1214`, `DECVID1214`)

- **Final Cut bundle (`FCPEMO1214`, `FCPSTY1214`):**
  `Core/Release/Export/FinalCutDecorExportPlanner.swift` and
  `FinalCutDecorExportMedia.swift` place decoration/emoticon clips on
  `Emoticons` role lanes above subtitles as PNGs or short HEVC-with-alpha
  movies, keeping DTD-valid `text-style-def` placement.
- **Transparent subtitle video (`DECVID1214`):**
  `UI/Release/Features/Decor/DecorExportOverlay.swift` is consumed by
  `SubtitleVideoExportRenderer.swift` so transparent HEVC-with-alpha subtitle
  exports render decoration under subtitles with sparse-loop stops at decor
  boundaries and motion.

