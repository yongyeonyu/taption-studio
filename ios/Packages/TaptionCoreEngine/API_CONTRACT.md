# TaptionCoreEngine public API contract

`TaptionCoreEngine` is the UI-free Core Engine library for deterministic frame,
interval, NLE, subtitle-editing, interaction-budget, cache-allocation, waveform,
playback, input-routing, surface-placement, color, speech-gating and caption-queue policy
calculations. Taption integrates the library as a local Swift Package product.
The library must not import UIKit, SwiftUI, AppKit, AVFoundation, CoreMedia, or
the application target. `Foundation` and `CoreGraphics` are the only permitted
system dependencies.

## Contract version

`TaptionCoreEngineVersion.current` is the library contract version. It is
independent from `AppVersion` and from the app's release/build number. The
canonical Git tag is `engine-v<version>`, for example `engine-v01.00.00`.
Create or move that tag only after the corresponding library API and focused
tests have landed on the integration branch.

The current source contract is `01.32.00`. Its tag and frozen XCFramework are
published only by the separate engine release gate; until then, source-package
consumers use the checked-out implementation and the previous frozen artifact
remains `01.18.00`.

The version is bumped when a public symbol, signature, default, semantic
guarantee, or library boundary changes. Internal implementation and compatible
performance improvements do not require a version bump.

## Supported public surfaces

- `TaptionCoreEngineVersion`: contract version and canonical tag name.
- `TaptionCaptionQueuePhase`, `TaptionCaptionQueueItemPhase` and
  `TaptionCaptionQueuePolicy`: persisted raw phase values, cold recovery,
  selection, one-retry admission and finite elapsed-time arithmetic. App DTOs,
  retry ledger persistence, foreground-resume authority and execution stay in
  app adapters. Existing raw strings remain unchanged.
- `TaptionOutputProgressPolicy`: finite, monotonic active progress capped at
  `0.99`; terminal success alone returns `1`. File delivery and cancellation
  remain coordinator-owned, and the policy never infers completion from a
  progress callback.
- `WaveformPeakResult`: immutable, `Equatable`, `Sendable` waveform result.
- `WaveformPeaks`: peak reduction, normalization and display downsampling.
- `WaveformPeakPersistenceCapPolicy`: persisted-peak byte and cap policy.
- `PlaybackRefreshRatePolicy`: display cadence normalization and observer rate
  policy.
- `FrameRoundingMode`, `FrameTimeRate`, `FrameTimeQuantizer`: exact rational
  frame-rate and Foundation-time conversion. CoreMedia conversion remains in
  the app adapter.
- `SubtitleCueFrameInterval`, `SubtitleCueFrameSchedule`: deterministic
  half-open cue ownership with floor-start, ceil-end and one-frame minimum
  behavior shared by preview and export.
- `PackagedTimelineFrameXTransform`: the shared linear frame ↔ content-space mapping, explicitly named to avoid colliding with the app compatibility adapter.
- `PackagedBatchCaptionQueuePanelLayout`: deterministic queue placement around
  measured transport rectangles and the reserved Special column, including wide
  portrait rows and measured collapsed height. UI rendering and queue work remain
  caller-owned.
- `PackagedBatchCaptionQueueMediaFormatting`: finite-safe duration/FPS display
  strings. Formatting never changes source frame rate, media time or project data.
- `PackagedBatchCaptionQueueProgressSummary`: single-pass counts, aggregate
  progress and sample-based ETA. Archived results remain in totals and samples;
  pending/failed runnable counts exclude archived cards. Unknown or nonfinite
  durations keep ETA unknown. Queue lifecycle, persistence and UI remain app-owned.
- `TimelineIntervalIndex`: immutable frame-domain overlap and point queries,
  including allocation-free candidate windows and sorted interval access for
  retained presentation surfaces.
- `PackagedWidgetRepositionGesturePolicy`, `PackagedWidgetRepositionModeState`
  (01.32.00): hold-to-reposition timing, 44 pt snap, the five playback-widget
  slots and the one-active-widget state. Gesture recognition, drawing and the
  saved slot stay app-owned.
- `PackagedSubtitleKeyboardToolbarPlacement`,
  `PackagedSubtitleKeyboardToolbarPlacementPolicy` (01.32.00): home/drag/release
  geometry of the floating keyboard toolbar, kept inside the caller's bounds.
  The `Codable` keys `unitCenterX`/`unitCenterY` are persisted by the app and do
  not change.
- `NLETimelineClip`, `NLETrackIdentity`: frame-only clip and track values that
  intentionally exclude URLs, media objects, UI state and persistence data.
  `NLETimelineClip.isDeleted` (01.29.00) marks a clip that is hidden in place
  rather than removed. It is carried and preserved by `remapped`, which is what
  gap-closing calls, so compaction cannot turn a tombstone back into footage
  behind the caller's back. `remapped` also takes an `isDeleted:` argument, and
  that is the supported way to set or clear the flag. Since 01.31.00 the library
  both produces it (`NLESingleVideoTrackCommand.markDeleted`) and reads it
  (`NLETimelineIndex`), so it is no longer a field carried for a future rewrite.
  What is still not true: no renderer consults it, so a hidden clip occupies its
  display width as a hole; and `delete` remains a removal that closes the gap,
  which is why the two are separate commands. Adding the field changed the
  initializer signature and the layout of a `@frozen` struct, which is why the
  contract version moved; the parameter is defaulted, so existing callers and
  the frozen consumer fixture compile unchanged.
- `NLETimelineIndex`: immutable timeline index with one-pass ordered-input
  construction, `O(1)` ID lookup and `O(log n)` frame lookup. Duplicate clip
  identifiers fail closed to an empty index rather than returning an ambiguous
  interval or ID winner. Since 01.30.00 it reads `NLETimelineClip.isDeleted`:
  a tombstone is indexed but not visible — `clip(id:)` still returns it (restore
  needs the value), `videoClip(at:)`/`videoClipID(at:)` answer `nil` anywhere
  inside its hole including the hole's first frame, `totalFrames` still measures
  the full extent so a deleted trailing clip does not shorten the timeline,
  `videoClipCount` keeps counting every video clip and the new
  `visibleVideoClipCount` counts the rest. No timeline without tombstones
  changes behaviour.
- `NLEClipEditProjectionCache`: a persisted archive, so its `isDeleted` key
  (01.30.00) decodes as `decodeIfPresent ?? false` — an archive written before
  the key existed describes a project in which every clip was footage, and
  defaulting the other way would turn a whole old project into tombstones.
- `NLEClipTransition`, `NLEClipTransitionPair`,
  `NLEClipTransitionDetails`, `NLETransitionEffectParameter`,
  `NLEResolvedClipTransitionDetails`,
  `NLEClipTransitionDetailsResolver`, `NLETransitionVideoStrategy`,
  `NLETransitionEffectDescriptor`, `NLETransitionEffectDispatch`,
  `NLEProjectedTimelineClip`,
  `NLEClipTransitionOverlap`,
  `NLEClipTransitionProjection`, `NLEClipTransitionMutation`,
  `NLETransitionSubtitleSplit`, `NLEClipTransitionPlanner` and the frame-plan
  values `NLETransitionVideoFramePlan`, `NLETransitionFrameComposite`,
  `NLETransitionMaskPlan`, `NLETransitionMaskField`,
  `NLETransitionLumaKeyPlan`, `NLETransitionLayerPlacement` and
  `NLETransitionRGBColor` (01.28.00: 13 known effects, one per-frame video
  definition with exact A on the first and exact B on the last overlap frame,
  shared by preview, playback and export renderers): stable ordered
  clip-pair transition records, versioned asymmetric placement and open
  effect-parameter records, exact frame-domain overlap projection,
  remaining head/tail budget enforcement, reorder invalidation and
  non-overlapping subtitle split ranges. Kind and audio-mode identities are
  nonempty raw-string values: known cases are listed by `allCases`, while an
  unknown future kind survives decode/save and is retained as a hard cut;
  unknown audio survives decode/save and renders as no audio dissolve until a
  consumer implements it. `unsupportedTransitions` separates those retained
  records from rejected corrupt records. Canonical clips remain non-overlapping;
  media composition, audio ramps, document mutation, undo and persistence
  remain in app adapters.
- `NLESingleVideoTrackCommand`, `NLESingleVideoTrackEngine` and their result,
  direction, edge and failure values: fail-closed immutable trim, split, move,
  delete and — since 01.31.00 — `markDeleted`/`restore` operations for one video
  track. `markDeleted` hides a clip where it stands: frames, order and source
  range are untouched, so the hole is exactly the clip's own span and the
  timeline keeps its length; `restore` reverses it. Both report
  `NLESingleVideoTrackOutcome.visibilityChanged` carrying
  `NLEClipVisibilityResult` (clip ID, resulting clips, the direction that was
  applied, the full `timelineTotalFrames` and `visibleVideoClipCount`).
  Repeating either in the same direction fails with `.operationUnavailable`
  rather than succeeding as a no-op. The commands that cannot preserve holes
  fail closed while any tombstone exists: `move` and `moveToIndex` repack from a
  positionally indexed gap list and would consume a hole by index, and `trim`
  and `addCut` would resize or split a hidden clip. `delete` stays coherent with
  holes because it shifts every later clip, tombstones included, so a hole
  travels with its clip instead of being closed. A timeline consisting only of
  tombstones is valid output, not an empty track. The app adapter reattaches
  media metadata and owns undo, save, player, waveform and visible publication.
- `TaptionEditingDocumentIdentity`, `TaptionEditingSnapshot`,
  `TaptionEditingCommandBatch`, `TaptionEditingCommandLimits`,
  `TaptionEditingCommandPlanner`, `TaptionEditingProposal`,
  `TaptionEditingChangeReceipt` and their clip-change, rejection, plan and
  acceptance values: a transport-free, bounded clean-room adapter over the
  existing NLE command owner. Dry runs are immutable and revision stamped;
  acceptance reconstructs the exact receipt, requires the exact previewed
  snapshot and rejects any direct or indirect change to a locked clip. App
  publication, Undo, save, rendering, persistence and external transports
  remain outside.
- `NLEClipReorderModeSnapshot`, `NLEClipReorderModePolicy` and failure values:
  stable-ID reorder sessions with an immutable convenience API plus a uniquely
  owned in-place permutation path for high-frequency input. Document preview,
  mutation, Undo and persistence remain in the app coordinator.
- `NLEClipEditSessionSnapshot`, `NLEClipEditSessionPolicy`,
  `NLEClipEditSubtitleSlice`, `NLEClipEditCommitPlan` and failure values:
  immutable select, reorder, staged delete, exact boundary slicing,
  neighboring focus, reset/cancel and final one-transaction diff decisions.
  Thumbnails, gestures, scrolling, app models and document effects remain in
  app adapters.
- `NLEClipEditProjectionCache` and
  `NLEClipEditProjectionMaterialization`: reusable frame-only Clip Edit
  projection state whose archive and reorder/delete materialization preserve
  valid transition-detail records and reject duplicate, detached or
  kind-mismatched detail collections before any pair index is formed.
- `InteractionFrameBudgetPolicy`: synchronous work, presentation and stall
  budget calculations.
- `AdaptiveCacheConsumer`, `AdaptiveCacheCategory`,
  `AdaptiveCacheByteAllocationPolicy`: deterministic cache-byte partition and
  retained-LOD selection. The live resource governor remains in the app.
- `SubtitleRippleTimingPolicy`: frame-exact whole-segment ripple move
  calculation.
- `SubtitleDragFrameSmoother`: frame-domain drag jitter filtering profiles.
- `SubtitleSnapFrameCandidateProtocol`, `SubtitleSnapFrameCandidate`,
  `SubtitleSnapFrameResult`, `SubtitleFrameSnapping`: raw frame/kind DTO seam,
  magnetic snap lookup and candidate deduplication. Subtitle, VAD, cut and
  project-model candidate generation remains in the app adapter.
- `SubtitleTimelineStaticSurfaceCarryOverPolicy`: deterministic static-raster
  carry-over adoption rule and per-role carry-over byte budget across a lane
  host swap. The bounded carry-over store, the raster images and the host
  lifecycle remain in the app.
- `PackagedSubtitleSegmentLongPressPolicy`,
  `PackagedSubtitleBoundaryArrowLongPressState` and their direction/edge
  values: the shared body-or-boundary hold thresholds and the timer-free
  Trim-to-Reorder promotion lifecycle.
- `PackagedSubtitleSegmentFrameRange`,
  `PackagedSubtitleSegmentSplitResult`,
  `PackagedSubtitleSegmentEditPolicy`,
  `PackagedSubtitleSegmentReorderResult` and
  `PackagedSubtitleSegmentReorderPolicy`: frame-native, silence-inclusive
  trim/split/merge ranges, insertion, whole-row repacking and return-to-source
  publication decisions.
  Real subtitle and silence rows retain their caller-owned identity and
  exact duration, including zero-frame silence; unrepresentable frame
  arithmetic fails closed without partial ranges. The package never
  materializes app document values unless the caller explicitly requests the
  reordered row array.
- `PackagedSubtitleSegmentOperation`,
  `PackagedSubtitleSegmentOperationContract` and
  `PackagedSubtitleSegmentOperationPolicy`: the complete select, trim,
  reorder, split, merge, overwrite, delete, silence-add and cancel inventory,
  including visible-update, release-commit, confirmation and silence-support
  obligations. App adapters execute document, Undo and save effects.
- `PackagedSubtitleSegmentUXSession`,
  `PackagedSubtitleSegmentUXPresentationDelta`,
  `PackagedSubtitleSegmentUXCommitPlan` and
  `PackagedSubtitleSegmentUXController`: frame-native interaction phase,
  transient presentation and release-commit decisions. Native coordinates,
  haptics, popup mounting and app mutation remain in app adapters.
- `PackagedSubtitleEditModeInput`, `PackagedSubtitleEditModeSegment`,
  `PackagedSubtitleEditModePlan`, `PackagedSubtitleEditModeDecisionPolicy` and
  related trigger, scene, surface, action and commit values: pencil/F2 entry,
  target and terminal-exit decisions with pause, zoom, recenter and commit
  intent. Keyboard/responder and actual mutations remain in the app.
- `PackagedSubtitleOutsideDismissTouchState` and
  `PackagedSubtitleSegmentVisualPolicy`: duplicate-safe first-contact outside
  cancellation and palette-free real/silence highlight-role resolution.
- `PackagedSubtitleOverwriteSweepRow`, index, state, proposal, resolution,
  direction, `PackagedSubtitleOverwriteSweepPolicy` and
  `PackagedSubtitleSegmentSourceRevision`: the sorted-once overwrite lifecycle,
  incremental crossed-row and seam deltas, end-only proposal and deterministic
  real-subtitle source revision. Silence rows never become overwrite targets.
- `PackagedSubtitleBoundaryHandleKey` and
  `PackagedSubtitleSharedSeamOwnershipPolicy`: one deterministic interactive
  owner for each attached seam, with selected-segment precedence.
- `WaveformRetainedPageSettleHoldRule`: retained-page settle-hold arming rule
  and release decision. The per-stream store, the clock and the physical
  interaction gate remain in the app.
- `WaveformRasterPixelWindow`, `WaveformRasterSafeWindowPolicy`: raster ceiling,
  whole-viewport safe width, the rasterizable sub-window of a resident page and
  complete contiguous raster-safe tiling of a retained page. Lane-specific
  window types and the renderers remain in the app.
- `WaveformRetainedPageWindow`, `WaveformRetainedPageGeometry`,
  `WaveformRetainedPageContentTransform`,
  `WaveformRetainedPagePresentation`, `WaveformRetainedPagePlan`: the
  retained timeline page decision layer — capacity band and clamp, symmetric
  trailing pad, the single resident-page placement shared by the waveform pixel
  window and the retained content layer, the page reuse gate, the
  uncovered-viewport ratio, the present-until-replaced rule and the
  canonical-mapping transform that anchors a page presented under a newer
  geometry, plus the exact page-local/host placement whose presentation
  correction is always `0pt`. Capacity grants, refill direction, the settle
  hold, the raster ceiling, scale clamping, the layer anchor correction and
  every renderer remain with their existing owners; this policy consumes their
  results.
- `TrackpadFrameDetentMetrics`: fixed points-per-frame interval, detent count,
  haptic tick count and the discrete step/clamp mapping. The runtime A/B flag,
  the haptic engine and the zoom-dependent fallback remain in the app.
- `TouchWidgetTrackpadGesturePolicy`,
  `TouchWidgetTrackpadSingleFingerGestureDecision`,
  `TouchWidgetTrackpadTwoFingerGestureDecision`,
  `TouchWidgetTrackpadTwoFingerDecisionTrace`,
  `TouchWidgetPlayheadHandleDragIntent`,
  `TouchWidgetTrackpadPresentationTapDecision` and
  `TouchWidgetTrackpadTapTiming`: single- and two-finger intent arbitration,
  presentation tap windows, viewport publication gates and handle-axis
  classification.
- `TouchWidgetTrackpadMeasuredTouchSample`,
  `TouchWidgetTrackpadMeasuredTouchPolicy`,
  `TouchWidgetTrackpadPredictedTouchPolicy`: measured-sample ordering,
  and presentation-only predicted-point selection. Predicted UIKit points can
  never change the committed input position.
- `TouchWidgetTrackpadHistoryAction`,
  `TouchWidgetTrackpadMultiFingerTapResolution`,
  `TouchWidgetTrackpadTapPolicy`,
  `TouchWidgetSegmentBoundaryCrossing`, `TouchWidgetSegmentBoundaryIndex`,
  `TouchWidgetTrackpadInputKind`, `TouchWidgetTrackpadPresentation`,
  `TouchWidgetTrackpadPresentationPolicy`,
  `TouchWidgetTrackpadCompletedDoubleTapRoute`,
  `TouchWidgetTrackpadCompletedDoubleTapRouting`,
  `SubtitleSplitTrackpadRoute`,
  `SubtitleSplitTrackpadHandleRouting`, `VideoFrameJumpTrackpadRoute`,
  `VideoFrameJumpTrackpadRouting`, `TouchWidgetTrackpadLongPressPolicy`,
  `TouchWidgetTrackpadPanPolicy`, `TouchWidgetTrackpadShuttlePolicy`,
  `TouchWidgetTrackpadPreciseScrubPolicy`,
  `TouchWidgetTrackpadShuttleAudioRatePolicy`,
  `TouchWidgetDraftDismissTarget`, `TouchWidgetDraftDismissPolicy`,
  `TouchWidgetTrackpadSpecialMode`,
  `TouchWidgetTrackpadControlColumnPolicy`,
  `TouchWidgetTrackpadVoiceSurfacePolicy`,
  `HomeRecentProjectTrackpadRouting` and its route/state values,
  `PackagedTouchWidgetPopupInteractionState`,
  `PackagedTouchWidgetTrackpadFrameDestination` and
  `PackagedTouchWidgetTrackpadGestureRoute`:
  presentation-scoped trackpad routing gates, drag mappings, the stationary
  hold threshold that starts frame-exact slow search, draft-dismiss priority,
  control-column sizing/placement, special-mode selection and Voice-surface
  visibility/enablement/recording fallback. A released one-finger double tap
  runs the same alignment mutation as the transport `I` control. The active
  subtitle-split dialog instead confirms its draft, and the active Home recent
  list instead opens its highlighted project; these presentation routes replace
  the ordinary transport route. The frame-jump popup deliberately does not
  claim double tap, so it also resolves to transport alignment. A held double
  tap that crosses the shuttle dead zone starts fast search and owns no terminal
  `I`, split-confirm or Home-open action. The popup's drag and single tap remain
  popup-owned. The
  deprecated `TouchWidgetTrackpadLongPressPolicy.shouldBeginShuttle` spelling
  remains a source-compatible alias for the renamed slow-search threshold; it
  does not restore the old long-press shuttle meaning.
- `TouchWidgetTrackpadSuppressedSequence`,
  `TouchWidgetTrackpadInteractionMode`, `TouchWidgetTrackpadTerminalPhase`,
  `TouchWidgetTrackpadCancelledTapCandidateContext`,
  `TouchWidgetTrackpadCancelledTapCandidatePolicy`,
  `TouchWidgetTrackpadSystemDoubleTapContext`,
  `TouchWidgetTrackpadSystemDoubleTapPolicy`,
  `TouchWidgetTrackpadTapCandidateToken`,
  `TouchWidgetTrackpadSingleTapCandidate`,
  `TouchWidgetTrackpadDoubleTapCompletionKind`,
  `TouchWidgetTrackpadDoubleTapCompletion`,
  `TouchWidgetTrackpadCompletedDoubleTapDedupePolicy`,
  `TouchWidgetTrackpadTapSequenceState`,
  `TouchWidgetTrackpadFastSearchTailState`,
  `TouchWidgetTrackpadFastSearchTailCompletion`,
  `TouchWidgetTrackpadShuttleBeginResult`,
  `TouchWidgetTrackpadShuttleStepResult`,
  `TouchWidgetTrackpadShuttleEndResult`,
  `TouchWidgetTrackpadShuttleSession`,
  `TouchWidgetTrackpadFrameDetentDecision`,
  `TouchWidgetTrackpadPlayheadJitterSession`,
  `TouchWidgetTrackpadFrameDetentSession`,
  `TouchWidgetTrackpadBoundarySession`,
  `TouchWidgetTrackpadTwoFingerGeometry`,
  `TouchWidgetTrackpadTouchGeometry`,
  `TouchWidgetTrackpadNavigationPolicy` and
  `TouchWidgetTrackpadHistorySuppressionState`: timer-free, UI-free runtime
  state and transitions. A cancelled first contact is retained only while the
  app is active and its non-cancelling double-tap recognizer is still awaiting
  continuation. Fast-search tail completion is a consuming transition, so a
  released-pair action and the corresponding search-end effect are each
  emitted at most once even when multiple UIKit teardown paths converge.
  These values own candidate eligibility, exact tap-token consumption, duplicate
  completion suppression, fast-search lifecycle, frame integration, detent and
  boundary bookkeeping, playhead jitter filtering, touch geometry, navigation
  transforms and history-suppression expiry arithmetic. The suppression enum
  distinguishes a playback-search-mode toggle from double-tap, edit-dismiss,
  and palm suppression so one held contact cannot also emit its release action.
  UIKit touch collection and recognizers, `DispatchWorkItem` or timer scheduling,
  display-link clocks,
  AVPlayer/audio control, haptic emission, SwiftUI publication, diagnostics,
  persistence and every document/app mutation remain in app adapters.
- `VideoSurfaceDragOwnershipGeometry`: video-stage claim geometry, multi-stage
  claim/refusal resolution, claim-point source, begin/end pairing and
  enablement cause. UIKit recognizer questions — touch type, scroll-view
  failure requirement, owned scroll types and event admission — remain in the
  app.
- `PackagedTimelineTrackpadSurfaceLayout`,
  `PackagedLandscapeEditingZoomWidgetMetrics`,
  `PackagedTouchWidgetPopupPlacementPolicy`,
  `TouchWidgetTrackpadDotPatternGeometry`,
  `TouchWidgetTrackpadControlAction` and
  `TouchWidgetTrackpadVoiceSurfaceState`: the shared touch-widget/control-rail,
  dot-center, control enablement, Voice presentation-state and keyboard-safe
  popup geometry/decisions. CGPath construction, drawing caches, localized
  labels and command side effects remain in the app.
- `PackagedVideoCanvasAdjustmentDragAxis`,
  `PackagedVideoCanvasCenterSnapPolicy`: free two-axis
  video-canvas movement with centre/grid snap and stable haptic targets.
- `GlobalCanvasPreviewFramePolicy`, `GlobalCanvasPresentationGeometry`,
  `GlobalCanvasMarkerHitPolicy`, `GlobalCanvasFrameSyncDiagnosticPolicy`:
  frame-exact global overview preview selection, box, playhead, marker hit and
  diagnostic-sampling decisions. Marker identity, drawing and logging remain
  in the app.
- `BottomMenuStatusLineLayout`, `BottomMenuStatusStripPlacementPolicy`: status
  log row metrics and footer-band placement. Copy, severity, coalescing and
  rendering remain in the app.
- `PencilInkColorMath`: quantized sRGB arithmetic — chroma, HSV hue/saturation
  and its inverse, alpha compositing, WCAG 2.1 relative luminance and contrast.
  Palette roles, color-type resolution and ink selection remain in the app.
- `UISurfaceVisibilityCheckRule`: surface-visibility rule, event name and
  per-session record cap. The writer, the per-epoch dedupe store and the log
  field encoding remain in the app.
- `SpeakerDiarizationSeparationConfidence`,
  `SpeakerDiarizationSeparationPolicy`: silhouette gate, provisional floor and
  minority-window degeneracy rule. Audio extraction, clustering and every
  commit decision remain in the app.

Callers should use these types directly and keep media extraction, cache
storage, live resource reads, logging, display rendering, AVPlayer, CoreMedia,
UIKit recognizers and touch objects, timers and display links, haptic emission,
SwiftUI state and document mutations, palette/color-type resolution,
subtitle/VAD/project candidate generation and feature-store ownership in the
app adapters. The app adapters are source-compatible migration seams, not
additional library API declarations.

## Compatibility rules

The package test target includes client-facing tests that import the module
without `@testable`. A public API change is incomplete until those tests and
the package's own focused test suite pass. `WaveformPeakResult` is `@frozen` so
its stored-value layout is stable for clients; adding stored properties requires
a contract review and version bump.

## Sealed waveform runtime

`WaveformRasterSafeWindowPolicy` and `WaveformRetainedPagePlan`, including their
public value types, ship from the library-evolution-enabled
`TaptionWaveformRuntime.xcframework`. Their reviewable Swift files remain beside
the other engine sources, but `Package.swift` excludes those two files from the
source target. `TaptionCoreEngine` exposes source-compatible public type aliases;
it does not compile a second implementation.

This is an intentional stronger boundary than source packaging:

- editing either review source cannot change the app binary;
- the builder refuses uncommitted policy source and refuses to overwrite an
  existing runtime;
- source and every XCFramework file have SHA-256 locks;
- the artifact embeds the exact policy-source revision and waveform-runtime
  contract version;
- direct clients are typechecked against iOS device, iOS simulator and macOS
  binary slices;
- package and architecture tests prove the public symbols resolve to the
  `TaptionWaveformRuntime` module and that the source implementations stay
  excluded.

`Scripts/build_taption_waveform_runtime_xcframework.sh --verify-existing` is the
mechanical integrity gate. Regeneration requires an explicit contract change:
review the source and public API, update the appropriate contract version when
required, deliberately replace the exact artifact and locks, and run the full
waveform validation surface. Normal app builds never regenerate it.

The sealed runtime has its own `TaptionWaveformRuntimeVersion` source. This
keeps an unchanged waveform XCFramework on its verified contract while the
larger Core Engine library can advance for unrelated public APIs.

## Full-engine XCFramework distribution

The local Swift package product remains Taption's canonical app integration;
that product now includes the sealed waveform runtime described above.
`ios/Scripts/build_taption_core_engine_xcframework.sh` provides an explicit
distribution artifact for a consumer that needs the frozen public contract; it
does not alter `taption.xcodeproj` or silently replace the app's source-package
dependency.

Run the script with `--verify` to emit arm64 iOS device and simulator slices,
library-evolution module interfaces, and a typecheck of
`TaptionCoreEngineBinaryConsumer.swift` against each generated binary slice.
The artifact records its contract version, `engine-v<version>` tag, and source
revision in each framework's metadata. The contract tag must exist, and the
engine source plus this API contract must match that tag before a binary is
emitted; untracked engine source also fails closed. The embedded source revision
is the verified contract-tag commit rather than an unrelated app `HEAD`.

Only the public surfaces listed above may be consumed from the binary. A new
or incompatible public API requires a contract review, version/tag update, and
a newly generated artifact. The binary contract version remains independent
from the installable app version and build number.
