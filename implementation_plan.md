# Taption NLE-Style Timeline Architecture Plan

이 문서는 `optimize.md`와 함께 현재 active 구현 기준을 고정한다. 목표는
`v01.00.15` SwiftUI timeline 동작 계약을 source of truth로 보존하면서,
앱 전체 내부 구조를 전문 영상 편집기(NLE) 방식으로 전환해 성능과 즉각성을
올리는 것이다.

완전한 NLE 전환을 목표로 설정하고 병렬 에이전트 검증을 운영하는 절차는
`docs/NLE_GOAL_PROTOCOL.md`를 source of truth로 둔다. 이 문서와
`optimize.md`는 구현 세부 계획이고, goal activation, phase gates, Jammini/
Codex subagent 병렬 작업 규칙, evidence ledger, false-done 방지는
`docs/NLE_GOAL_PROTOCOL.md`를 우선한다.

장시간 실행, sleep 방지, clean worktree checkpoint, simulation gate,
TaptionEncoder AV1 -> H.265 codec lane 포팅 절차는
`docs/NLE_EXECUTION_PROTOCOL.md`를 따른다.
한 번에 끝내는 active run은 `docs/NLE_GOAL_PROTOCOL.md`의 `NLE_TARGET_RUN`
packet으로 시작하고, C0에서 필수 explorer agent set을 만든 뒤 broad code
migration으로 넘어간다.

## Goal

- 기준 commit: `v01.00.15` (`ce0c2c5`, app `01.00.15 (50)`).
- visible UX baseline: `v01.00.15` subtitle timeline semantics.
- default timeline surface: 01.00.15-compatible SwiftUI/2D path until a
  replacement surface proves identical behavior on real iPad.
- architecture target: app-wide NLE-style owner separation.
- reference class: Final Cut Pro, LumaFusion, CapCut, and VLLO-style video
  editor internals. These are architecture references, not UI/UX templates.
- goal protocol: `docs/NLE_GOAL_PROTOCOL.md`.
- execution protocol: `docs/NLE_EXECUTION_PROTOCOL.md`.
- target run packet: `NLE_TARGET_RUN`.
- UI/UX freeze: the 01.00.15 user scenario, gesture semantics, visual chrome,
  keyboard behavior, and editing flow must not be changed by the migration.
- Metal UI, UIKit input overlay, Metal boundary chrome, render-only drag
  preview, async Canvas, and `drawingGroup` subtitle chrome offload are not
  part of the release path.
- iPad Pro visual cadence must preserve the device maximum refresh rate
  contract. Do not hide CPU pressure by lowering visible playback cadence.

## Architecture Direction

Taption should behave like a lightweight professional subtitle/video editor,
not like a single SwiftUI screen whose whole tree changes whenever playback
time changes. The active direction is a full NLE-style internal architecture:
media playback, timeline rendering, interaction preview, document mutation,
undo/autosave, export/render parity, diagnostics, and text focus each get
explicit owners.

This is an internal architecture migration only. Do not redesign the app to
look like Final Cut Pro, LumaFusion, CapCut, or VLLO. The visible 01.00.15
workflow remains the product contract while the engine underneath becomes
NLE-like.

- `PlaybackClockOwner`
  - owns 120Hz-capable visual time.
  - drives playhead and viewport visual position without publishing the whole
    `videoState` on every tick.
  - keeps AVPlayer/decoder/periodic observer work at source-video frame
    cadence. A 30fps video should not make AVPlayer-side callbacks run at
    120Hz; the 120Hz responsibility belongs to the visual timeline layer.
- `TimelineRenderSurfaceOwner`
  - owns hard 2D subtitle chrome: segment fill, borders, playhead body tail,
    red dashed resize preview, and red move/insertion guides.
  - draws pixel-aligned filled rect primitives; it does not depend on view
    remounts for high-frequency motion.
- `TimelineInteractionOwner`
  - owns drag preview transactions for boundary resize, overwrite, diamond
    drag, and whole-segment move.
  - commits to the document only at accepted commit points, not on every
    pointer tick.
- `TimelineDocumentOwner`
  - owns subtitle data, frame ranges, indexes, undo history, and autosave.
  - receives semantic edits only after interaction preview is accepted.
- `MediaSessionOwner`
  - owns media identity, AVPlayer item lifecycle, source FPS, duration,
    decode/readiness state, and playback source selection.
  - does not publish layout or editor state just because the player advanced.
- `MediaCodecRouteOwner`
  - owns source codec inspection, HW/SW decode route selection, H.265/HEVC
    encode route selection, output container policy, and codec diagnostics.
  - imports TaptionEncoder's route-based codec architecture one codec at a
    time. The first lane is AV1 input to H.265 / HEVC output.
  - keeps future codec support extensible through route rows and HW/SW
    implementations rather than one-off branches.
- `EditorCommandOwner`
  - owns semantic edit commands such as trim, overwrite, split, merge, move,
    text edit, undo, redo, autosave, and save.
  - separates preview-time interaction from commit-time document mutation.
- `ExportRenderOwner`
  - owns final render/export geometry and keeps it contractually aligned with
    preview, without letting export-only decisions mutate the live editor UI.
- `DiagnosticsOwner`
  - owns sampled performance and interaction traces.
  - diagnostics must prove owner separation without adding hot-path CPU work.
- `TextFocusOwner`
  - owns the live `UITextView`/keyboard editing session.
  - during playback, active visual subtitle may follow the playhead, but the
    actual text editing owner must not remount or reacquire focus on every
    subtitle boundary.

This direction is the answer to the repeated build 73 symptoms: playhead tail
jitter, segment top-border blur, boundary-crossing stutter, keyboard hide/show
churn, and subtitle segment movement drift all share the same structural cause:
high-frequency playback state was allowed to shake render, input, and focus
owners together.

## Accepted NLE Design Decisions

Jammini's NLE analysis is accepted as the active architecture direction. Apply
these decisions at 100% priority when planning the next implementation batch:

- Treat Final Cut Pro, LumaFusion, CapCut, and VLLO as the class of apps whose
  internal NLE shape Taption is moving toward.
  - They define the target style of architecture: retained render surfaces,
    static/dynamic layer split, indexed timelines, command transactions, and
    decoupled playback/render/edit owners.
  - They do not define Taption's visible UI. 01.00.15 remains the UI/UX source
    of truth.
- The subtitle data is already effectively memory-resident.
  - Subtitle start/end frames, timeline rows, and waveform geometry are small
    in-memory structures.
  - The bottleneck is not loading data from storage. The bottleneck is asking
    SwiftUI to repeatedly diff, measure, lay out, and redraw timeline views
    when playback time changes.
- Timeline rendering must be split into static and dynamic layers.
  - Static layer: subtitle boxes, labels where possible, waveform geometry, and
    background chrome are cached as bitmap/GPU texture/CALayer-backed content
    and remain still while playback advances.
  - Dynamic layer: playhead line, frame/time widgets, snap guides, and active
    lightweight indicators move independently above the static layer.
  - During normal playback, hundreds of subtitle blocks must not become
    hundreds of SwiftUI view invalidations.
- Timeline clip drawing should bypass the general SwiftUI view tree.
  - Subtitle rectangles are data-driven 2D primitives, not independent SwiftUI
    views in the hot path.
  - The preferred long-term render owner is a single retained 2D surface
    backed by CALayer/Metal-style direct drawing.
  - A direct draw path should turn frame ranges into rect/vertex data and issue
    render commands without triggering system view invalidation for each clip.
- Active subtitle lookup must be indexed.
  - Do not scan all subtitle rows every frame.
  - Keep subtitle ranges sorted by start frame and use binary search or an
    interval index for current-frame lookup.
  - Rebuild the index only when subtitle timing changes, not during playback.
- Adopt a precomputed frame-to-X cache.
  - On media load, zoom change, viewport size change, or timeline scale change,
    precompute frame-to-content-X or frame-to-screen-X lookup data.
  - During playback, use `currentFrame` as an O(1) lookup key instead of doing
    repeated multiply/divide/geometry derivation in the hot loop.
  - The playhead visual layer should receive the resolved X value directly via
    CALayer/transform-style update, bypassing SwiftUI state publication.
- AVPlayer should play video frames, not drive the UI frame rate.
  - AVPlayer, decoding, and periodic time observation should follow source
    video cadence: about 30Hz for 30fps media, 60Hz for 60fps media, and so on.
  - iPad Pro 120Hz smoothness must be achieved by the timeline render clock and
    dynamic overlay interpolation/transform, not by raising AVPlayer observer
    callbacks to 120Hz.
  - Playback state samples may map source frames onto a 120Hz visual surface,
    but source-frame changes remain the AVPlayer boundary.

## Active Implementation

- Preserve `v01.00.15` behavior so subtitle segment fill/border, red dashed
  resize preview, red move guide, arrows, diamonds, boundary resize,
  whole-segment move, edit-mode focus, and keyboard hide follow the known-good
  path.
- Reapply only confirmed CPU-side improvements:
  - remove repeated decoder registration from `LightweightVideoPlayerView`
    `updateUIView`;
  - keep `AVPlayerLayer` opaque, asynchronous, non-rasterized, and
    hardware-composited;
  - make playback performance interval sampling lazy so resource sampling is not
    executed on every hot-path tick;
  - during playback, skip SwiftUI-wide `videoState` publish when only
    `currentTime` changes inside the same frame. Frame changes, metadata
    changes, and active subtitle changes still publish.
- Begin the NLE split behind behavior-preserving seams:
  - route high-frequency visual time through a lightweight playback clock while
    keeping AVPlayer observation at source-video frame cadence;
  - keep hard subtitle chrome in one pixel-aligned 2D render owner;
  - keep drag movement as preview transaction until commit;
  - keep text focus stable during playback and restore or retarget it only at
    explicit stop/commit points;
  - introduce cached static timeline surfaces and independent dynamic overlays;
  - introduce active subtitle interval lookup and frame-to-X caches;
  - introduce app-wide owner seams for media session, editor commands,
    export/render parity, diagnostics, and lifecycle cleanup.
- Do not reapply Metal default, VAD movement snap changes, edit cursor remount
  changes, or subtitle chrome owner rewrites from build 73.

## Phased Execution

Follow the goal-level gates in `docs/NLE_GOAL_PROTOCOL.md` before executing the
implementation phases below. In particular, every batch must record an
`NLE_CHECKPOINT` with owner, changed files, support agents, tests, device logs,
proved/partial/unproved status, and the next gate.

1. **Freeze UX Contract**
   - Treat `v01.00.15` as the golden behavior for arrows, diamonds, resize,
     overwrite, move guide, dashed preview, keyboard, and edit focus.
   - Any optimization that changes these semantics is reverted or split.
2. **Owner Boundary Map**
   - Map the current code into NLE owners: media session, playback clock,
     timeline render surface, interaction transaction, document/command,
     text focus, export/render, and diagnostics.
   - Add seams behind existing APIs first; do not change visible controls or
     gestures while drawing the boundaries.
3. **Clock Split**
   - Make visual playback time observable by render-only consumers without
     invalidating the full SwiftUI editor tree.
   - `videoState` remains the business state, not the 120Hz visual bus.
   - AVPlayer periodic observation follows source video FPS. It is not the
     ProMotion display driver.
   - A separate visual timeline clock interpolates/transforms dynamic overlays
     up to the device maximum refresh rate.
4. **Index And Coordinate Cache Split**
   - Build sorted frame-range indexes for current subtitle lookup.
   - Build precomputed frame-to-X maps for the active zoom/viewport scale.
   - Recompute only on media load, zoom, viewport resize, or subtitle timing
     mutation.
5. **Static/Dynamic Render Surface Split**
   - Move hard timeline chrome onto one owner with pixel-aligned filled rects.
   - Avoid mixed ownership where segment border and playhead tail are drawn by
     different layers on different pixel grids.
   - Cache static subtitle/waveform chrome separately from dynamic playhead and
     guide overlays.
   - Move playhead and frame widgets through layer transforms or direct surface
     updates instead of SwiftUI-wide state.
   - C4d checkpoint: playback active/selected/editing subtitle state no longer
     participates in the static subtitle surface signature; selected/active fill
     is a dynamic overlay above the static canvas and below text/chrome.
   - C4e checkpoint: playback ticks no longer republish unchanged playhead snap
     state, and playback-follow viewport/playhead coordinates are aligned to the
     display pixel grid without lowering the 120Hz visual cadence.
   - C4f checkpoint: high-frequency `playTimePublisher` ticks no longer write
     the parent timeline viewport binding; playback-follow viewport state is
     persisted once when leaving playback-follow mode.
   - C4g checkpoint: subtitle-track playhead tail no longer uses asynchronous
     Canvas drawing; it renders existing pixel-aligned tail primitives as rect
     overlays.
   - C4h checkpoint: static subtitle segment fill no longer uses asynchronous
     Canvas drawing and now pixel-aligns fill rect edges at the display scale.
   - C4i checkpoint: dynamic selected/active/editing fill overlays now use the
     same display-scale pixel-aligned rect policy as static segment fill.
   - C4j checkpoint: loaded/fallback waveform and timeline ruler Canvas drawing
     now default to synchronous hard-2D surfaces, align primitives to the
     display pixel grid, and avoid unused per-column speech membership work.
   - C4k checkpoint: playback render clock keeps the device-max display-link
     cadence but coalesces interpolated-time publishes when the viewport cannot
     move by a physical-pixel threshold.
   - C4l checkpoint: waveform speech overlay snap/sort/merge is cached by
     speech-range/FPS signature and no longer runs inside every Canvas draw.
   - C4m checkpoint: timeline ruler tick/label render data is owned by an
     explicit render-signature cache instead of being recomputed inline in the
     SwiftUI body.
   - C4n checkpoint: waveform column derivation is owned by an explicit
     render-signature cache and Canvas receives already-resolved columns.
6. **Interaction Transaction Split**
   - Boundary resize, overwrite, diamond drag, and whole-segment move update a
     preview model during touch.
   - Document mutation, undo, autosave, and index rebuild happen on commit.
   - C5a checkpoint: selection move live drag now keeps preview in
     `SubtitleFrameTrackGestureManager` and calls the ViewModel commit callback
     only on release.
   - C5b checkpoint: the unused selection-move live update callback was removed
     from timeline UI routing so it cannot reconnect to document mutation.
   - C5c checkpoint: the legacy ViewModel selection-move update helper was
     removed; selection move document mutation now happens on finish only.
   - C5d checkpoint: the legacy ViewModel segment-move update helper was
     removed; segment move document mutation now happens on finish only.
   - C5e checkpoint: the legacy ViewModel boundary-resize update helper was
     removed; boundary preview remains gesture-manager state and document
     mutation happens on finish only.
7. **Text Focus Split**
   - Playback boundary crossing must not remount the live editor text view.
   - Visual active subtitle can follow playback; actual editing target moves
     only on explicit user intent or playback stop.
   - C6a checkpoint: playback selection changes now update visual selection
     without retargeting the live text input owner; the editing target is
     retargeted once after playback stops.
   - C6b checkpoint: simulator UI smoke now proves timeline inline editing
     keeps the same live text input and keyboard through playback boundary
     crossings, then allows one post-pause next-row retarget.
8. **Export And Diagnostics Split**
   - Keep preview geometry and export geometry contractually aligned through
     shared layout policies.
   - Keep diagnostics sampled/coalesced so proof does not become a playback
     performance cost.
9. **Media Codec Route Split**
   - Add a `MediaCodecRouteOwner` seam based on TaptionEncoder's codec route
     model.
   - Start with AV1 source media. If hardware AV1 decode is unavailable, route
     through software decode. If hardware HEVC encode is unavailable or
     unsuitable, route through software HEVC encode.
   - Output video codec remains H.265 / HEVC. Output containers remain MP4/MOV
     unless company policy changes.
   - Log source codec, decode backend, encode backend, output codec, and
     container for every codec route.
   - C7a checkpoint: route-owner scaffold is in place for AV1 -> HEVC with
     hardware, mixed, software, and unsupported selections plus diagnostic
     fields. This checkpoint intentionally does not wire a new executable codec
     backend or change AV1 import/export behavior.
   - C7b checkpoint: existing AV1 prompt/transcode/export automation logs now
     include prefixed `codec_route_*` fields. Existing log keys and AV1
     execution strategy order are unchanged.
   - C7c checkpoint: AV1 hardware decode support now comes from a
     `MediaCodecCapabilityProbe`, and route diagnostics include capability
     flags. HEVC hardware encode is still conservative until an explicit
     encoder-session or artifact proof gate lands.
   - C7d checkpoint: HEVC hardware encode support now uses a
     hardware-required `VTCompressionSession` probe.
   - C7e checkpoint: generated tiny AV1 simulator fixture now runs through
     `AV1HEVCTranscodingService` and produces an HEVC/hvc1 output artifact.
   - Next C7 gate: run the same proof on connected iPad with a representative
     AV1 source and route logs.
   - C9 audit checkpoint: the active AV1 editor path is compatibility transcode
     to HEVC followed by native AVPlayer editing. Do not report it as direct
     original-AV1 editor playback. Real-iPad and representative long-media proof
     remain open.
   - C7f checkpoint: TaptionEncoder's AV1 MP4 fixture now runs through Taption's
     `AV1HEVCTranscodingService` simulator artifact test and produces an
     HEVC/hvc1 output artifact. This is stronger cross-repo fixture proof, not a
     real-iPad or long-media completion gate.
   - C29 checkpoint: a generated 30-second AV1 source now runs through the same
     Taption AV1 -> HEVC simulator artifact path and produces a 30-second
     HEVC/hvc1 artifact. This closes only the non-device long-media rehearsal
     gap; real-device thermal/performance/cancellation/retry proof remains open.
   - C30 checkpoint: `ios/Scripts/run_av1_hevc_rehearsal.sh` now owns the
     repeatable non-device AV1 rehearsal command, including fresh simulator env
     setup, XCTest execution, and source/output ffprobe validation.
   - C31 checkpoint: AV1 rehearsal strict mode now fails if fixture/output env is
     missing, preventing local fixture fallback from masking stale simulator
     proof.
   - C32 checkpoint: `ios/Scripts/run_nle_timeline_playback_rehearsal.sh` now
     runs the timeline/playback owner-suite on both iPad simulator sizes, the
     device-log analyzer fixture tests, and generic iOS build as one repeatable
     non-device gate.
   - C33 checkpoint: `analyze_device_timeline_log.py` can now require render
     packet producer evidence with `--min-render-packet-samples`, preventing
     playback-only logs from passing timeline proof.
   - C34 checkpoint: AV1 -> HEVC artifact proof now validates
     `MediaCodecRouteOwner` software-route diagnostics in the same focused test.
   - C11 checkpoint: SwiftVLC/libVLC release readiness is now guarded by
     `ios/Scripts/audit_software_codec_release_gate.py`. The gate is
     intentionally open until app Help notice, archive-size approval, App Store
     review-risk approval, and connected-iPad AV1 proof exist.
   - C12 checkpoint: real-device timeline analysis now has an explicit
     display/observer decoupling gate. 120Hz visual cadence must be proven
     separately from AVPlayer observer cadence for lower-FPS media.
   - C13 checkpoint: active AV1 wording and owner-flow proof are guarded by
     `ios/Scripts/audit_av1_current_path.py`; current editor path stays
     compatibility-transcode, while direct original-AV1 playback is future-gated.
   - C14 checkpoint: real-device analyzer fixture tests now reject playback
     static-cache rebuild churn and SwiftUI publish churn through budget flags.
   - C15 checkpoint: `TimelineFrameXCoordinateCache` adds the explicit
     frame-to-X seam. It is tested against existing geometry but not wired into
     live playback yet.
   - C16 checkpoint: frame-to-X lookup now supports fractional render frames and
     keeps pixel alignment in screen space so 120Hz visual interpolation remains
     compatible with existing layout geometry.
   - C17 checkpoint: `TimelineFrameXCoordinateCacheStore` adds signature-based
     reuse/invalidation so future live hookup does not rebuild the map every
     display tick.
   - C18 checkpoint: `TimelineViewportLayout.make` accepts a matching frame-to-X
     cache and ignores mismatches, proving cache-fed layout geometry parity
     before live hookup.
   - C19 checkpoint: `TimelineViewportCanvas` now retains a non-publishing
     frame-X cache owner and feeds layout creation through the cache.
   - C20 checkpoint: frame-X cache rebuild diagnostics and analyzer budget gates
     now exist for connected-iPad proof.
   - C21 checkpoint: connected physical devices are currently unavailable and no
     latest iCloud Taption log was found, so final real-device proof is still
     open.
   - C22 checkpoint: after the C19/C20 live hookup, the focused owner suite
     passed on both 11-inch and 13-inch iPad simulator destinations plus a
     generic iOS build. This is simulator proof only; connected-iPad rebuild,
     CPU, 120Hz, and visual proof remain open.
   - C23 checkpoint: earlier Poincare/Pasteur/Nash agent artifacts and current
     Sentinel/Jammini direct-AV1 notes were classified by Dex. Fresh
     Hubble/Halley explorer outputs remain pending until completion.
   - C24 checkpoint: Hubble/Halley outputs were classified as `수정채택`; C25
     will run simulator UI/UX drift guards and C26 will run AV1/software-codec
     non-device preflight.
   - C25 checkpoint: simulator UI/UX drift guards passed on both 11-inch and
     13-inch iPad destinations after the diamond smoke received an attached
     subtitle-boundary fixture. No production UI/UX code changed.
   - C26 checkpoint: AV1 current-path, software-codec release-gate, simulator
     AV1 -> HEVC artifact, and TaptionEncoder route truth checks passed as
     non-device preflight. Release-ready and real-device AV1 proof remain open.
   - C27 checkpoint: device-log analyzer fixture rehearsal passed 10 tests, but
     physical iPad/iPhone and latest iCloud Taption log were still unavailable.
   - C28 checkpoint: Help Open Source Notices now include SwiftVLC/libVLC AV1
     compatibility conversion notice, closing `app_help_notice_present` while
     keeping release-ready approval and real-device gates open.
   - C29 checkpoint: focused AV1 artifact proof should use the XCTest wrapper
     and must verify the copied artifact path plus ffprobe facts, because stale
     simulator `launchctl setenv` values can redirect a test to an older fixture.
   - C30 checkpoint: future non-device AV1 rehearsal proof should use
     `ios/Scripts/run_av1_hevc_rehearsal.sh` instead of hand-written command
     chains.
   - C31 checkpoint: when the rehearsal runner is used, strict mode must remain
     enabled so the proof depends on explicit runner-provided fixture/output
     paths.
   - C32 checkpoint: timeline/playback non-device proof should use
     `ios/Scripts/run_nle_timeline_playback_rehearsal.sh`; hardware claims still
     require connected-iPad logs.
   - C33 checkpoint: future iPad log analysis should include
     `--min-render-packet-samples 1` when claiming timeline render surface
     health.
   - C34 checkpoint: codec artifact proof should verify route diagnostic fields
     with the output artifact, while real-device backend claims stay blocked
     until connected-iPad logs exist.
   - C35 checkpoint: before a broad NLE checkpoint starts, run
     `ios/Scripts/run_nle_goal_protocol_preflight.sh` to verify goal/execution
     doc markers, sleep guard, Jammini canonical route, proof-script health, and
     generic iOS build from one command.
   - C36 checkpoint: `RUN_UI_DRIFT=1` timeline/playback rehearsal and AV1 route
     rehearsal passed together after restoring the stale trackpad drag UI smoke
     to the current zoom-control identifier and forced playhead movement input
     seam.
   - C37 checkpoint: connected-device log analysis now requires expected app
     version/build when requested and expanded codec route execution/capability
     fields when `--require-codec-route` is used.
   - C38 checkpoint: AV1 rehearsal proof now writes a manifest tying source and
     output artifacts to git SHA, simulator target, strict env, SHA256, size,
     mtime, ffprobe logs, and xcode log.
   - C39 checkpoint: `run_xcodebuild_quiet` now emits `.log.json` sidecars with
     exit status, git SHA, destination, selector list, timestamps, and full
     command args so sparse Xcode logs stay auditable.
   - C40 checkpoint: timeline/playback rehearsal now emits a suite manifest
     declaring `focused_owner_suite`, `is_full_regression=false`, destinations,
     and exact owner/UI selector lists.
   - C41 checkpoint: `docs/test_result.md` Current Verification Snapshot is now
     guarded by `ios/Scripts/audit_nle_current_snapshot.py` so stale top-level
     proof state cannot hide newer checkpoint work.
   - C42 checkpoint: software-codec release readiness is now guarded by the
     structured `docs/evidence/software_codec_release_gate.json` schema instead
     of brittle approval strings in documentation prose.
   - C43 checkpoint: `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`
     is the one-shot non-device runner for preflight, timeline/playback
     rehearsal, AV1 rehearsal, and top-level manifest proof.
   - C44 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` classifies the
     full NLE target as `proved / partial / unproved`; current status is
     intentionally `partial`, and `--require-complete` fails until all gates are
     proved.
   - C45 checkpoint: `ios/Scripts/run_nle_real_device_proof_gate.py` is the
     single real-device proof entrypoint. Current output is `status=unavailable`
     because connected devices are unavailable and no iCloud Taption log exists.
   - C46 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now closes
     `active-subtitle-indexed-lookup` only when `FrameClockSegmentIndex`,
     `PlaybackSubtitleSync`, `ContentViewModel.TimelineCache`, the playback hot
     path, and focused tests are all present. The criterion is `proved`; the
     overall NLE goal remains `partial`.
   - C47 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now closes
     `agent-output-classification` only when
     `docs/evidence/nle_agent_output_classification.json` lists all known
     Jammini/Codex support outputs with Dex classifications and no open outputs.
     The criterion is `proved`; the overall NLE goal remains `partial`.
   - C48 checkpoint: current `HEAD` full non-device rehearsal was rerun and
     `ios/Scripts/audit_nle_goal_completion.py` now selects the newest full
     non-device manifest candidate. The old C43 stale-manifest warning is gone;
     the overall NLE goal remains `partial`.
   - C49 checkpoint: `ios/Scripts/audit_nle_goal_completion.py` now closes
     `owners-explicit-seams` only when
     `docs/evidence/nle_owner_seams.json` lists every GOAL_PACKET owner with
     existing module/test refs and no open owner gaps. The criterion is
     `proved`; the overall NLE goal remains `partial`.
   - C50 checkpoint: current `HEAD` real-device proof gate was rerun and
     `ios/Scripts/audit_nle_goal_completion.py` now selects the newest
     `*real-device-proof*manifest.json` candidate. The selected C50 manifest is
     current but `status=unavailable`; the overall NLE goal remains `partial`.
   - C51 checkpoint: current `HEAD` full non-device rehearsal was rerun and the
     selected manifest now has `git_sha_matches_head == true` with no missing
     proof files. `Anscombe` was classified as `수정채택`; the overall NLE
     goal remains `partial` because real-device gates are still open.
   - C52 checkpoint: AV1 -> HEVC artifact proof now rejects outputs that lose
     duration/frames. The service validates each strategy output and falls back
     when direct export violates the frame contract; the focused artifact test
     now asserts source/output frame count and duration.
   - C53 checkpoint: local SwiftVLC/libVLC release observations now live in
     `docs/evidence/software_codec_release_observations.json`. The release gate
     still requires explicit license, binary-size, App Store review-risk, and
     connected-device proof; observation evidence alone is not release approval.
   - C54 checkpoint: local IPA/archive/app/executable size observations now live
     in `docs/evidence/release_binary_size_observations.json`, and completion
     audit output includes the canonical software-codec release audit. The
     observed export is not current project version/build approval.
   - C55 checkpoint: final real-device proof gate manifests now record current
     project expected version/build and analyzer args. Stale device logs from a
     different app version/build cannot satisfy completion.
   - C56 checkpoint: current `HEAD` full non-device rehearsal was rerun and the
     selected manifest now has `git_sha_matches_head == true` with no missing
     proof files. `Jason` was classified as `수정채택`; the overall NLE goal
     remains `partial` because real-device and software-codec release gates are
     still open.
   - C57 checkpoint: current `HEAD` final real-device proof gate was rerun and
     the selected manifest now has `git_sha_matches_head == true`, `final_gate
     == true`, expected version/build `01.00.15 (50)`, and `status ==
     unavailable`. `Sartre` was classified as `수정채택`; the overall NLE goal
     remains `partial` because no current iPad/iCloud playback log exists.
   - C58 checkpoint: completion audit now distinguishes raw SHA freshness from
     non-device proof-scope freshness. Docs/checkpoint-only commits can remain
     `compatible_non_runtime_changes`, while runtime/test/project/proof-runner
     changes and dirty/untracked relevant files still mark the proof stale.
     `Peirce` was classified as `수정채택`.
   - C59 checkpoint: full non-device rehearsal manifests now record SHA-256 and
     size metadata for child proof files, and completion audit reports hash
     mismatches. This closes the child-proof tamper/immutability gap raised by
     Peirce. `Helmholtz` was classified as `수정채택`; missing hash metadata,
     hash mismatch, size mismatch, and recorded/top-level path disagreement now
     invalidate C59+ full non-device evidence.
   - C60 checkpoint: software-codec release approval prep now writes the
     ignored/generated `docs/evidence/software_codec_release_approval_packet.json`.
     The packet is generated review material only: `release_gate_status=open`,
     `release_ready=false`, `release_approval=not_granted`, and every
     decision-needed field is derived from canonical audit gate failure rather
     than raw status strings. `Beauvoir` was classified as `수정채택`; the
     software-codec release gate remains open until owner/legal, binary-size,
     App Store review-risk, and current real-device proof are explicitly
     closed.
   - C61 checkpoint: final real-device proof gates now require static/dynamic
     render separation evidence, at least 5 playback/render samples, CPU p95 <=
     65, frame-drop counter evidence with zero dropped frames, cache rebuild
     counter evidence, zero playback cache rebuilds, and SwiftUI publish counter
     evidence with zero high-frequency publish churn. The analyzer also counts
     `subtitle_static_render_surface_rebuilt` and AVPlayer `dropped_video_frames`
     as budget evidence. Noether was classified as `수정채택`; this is
     proof-gate hardening only, and the NLE goal remains partial until current
     connected-iPad logs exist.
   - C62 checkpoint: real-device visual proof is now a structured completion
     gate. `docs/evidence/nle_real_device_visual_proof.json` must be current
     `HEAD`, marked real-device, and contain screenshot + analysis + reviewer
     evidence for segment fill/border, playhead tail, resize dashed preview,
     move guide, arrow/diamond handles, and keyboard/focus edit mode. The
     gate rejects URL/simulator refs, requires local SHA-256 proof files, and
     fails if proof-relevant runtime/test/project/proof-runner files are dirty.
     The completion audit now discovers the newest
     `scope_kind=full_non_device_goal_rehearsal` manifest instead of hardcoding
     only the default C43/C48 names, so custom checkpoint run IDs can refresh
     current proof.
     Chandrasekhar was classified as `수정채택`; the completion audit now keeps
     `static-dynamic-layer-split`,
     `real-device-visual-proof`, and `v010015-ui-ux-unchanged` open until that
     manifest passes. This is proof-gate hardening only; it does not supply the
     missing connected-iPad screenshots or logs.
   - C63 checkpoint: connected iPad/iPhone are available and the current iPad
     Debug build/install path works, but launch is blocked because the iPad is
     locked. `audit_nle_device_launch_precondition.py` now records build/install
     success separately from launch/runtime proof, and completion audit reports
     `device_launch_precondition` as `partial` with `launch_status=locked`.
     Cicero's C63 review was `수정채택`: default log discovery now prefers the
     exact `device-launch.log` and excludes test/precondition transcripts, and
     launch precondition failure now gates real-device visual, static/dynamic,
     and v01.00.15 UI/UX proof criteria.
     This is a real-device precondition checkpoint only; playback, visual,
     keyboard/focus, 120Hz, CPU, AV1 route, and release gates remain open until
     the iPad is unlocked and current runtime logs/screenshots are collected.
   - C64 checkpoint: final real-device proof gate metadata was refreshed against
     current `HEAD` with run id `nle-c64-real-device-proof-refresh`.
     `real_device_manifest.git_sha_matches_head=true`, `final_gate=true`,
     `expected_version=01.00.15`, and `expected_build=50`; status remains
     `unavailable`. The connected iPad build/install/launch precondition now
     reports `status=proved`, `launch_status=launched`, but no current iCloud
     `TaptionLogs` file exists, so runtime playback, visual, 120Hz, CPU,
     keyboard/focus, AV1, and release gates remain open.
   - C65 checkpoint: real iPad app-container automation logs were collected
     directly via `collect_device_automation_log.sh`. Final analyzer status is
     `analysis_failed`, not unavailable: display cadence reached 120Hz and
     observer/source remained 30fps, but CPU p95 is 99.1, cache rebuild events
     are 493, render packet samples are 0, codec route evidence is missing,
     frame-drop counter evidence is missing, and the session anchor lacks
     `automation_session_id`. Completion audit now selects the C65
     `*real-device-log*manifest.json` so this negative real-device proof is not
     hidden behind older unavailable manifests.

## Build 73 Evidence Status

Build 73 real-iPad logs and screenshots remain useful only as regression
evidence explaining why renderer replacement alone is no longer the active
strategy:

- real-iPad playback CPU p95 was reported around `93-101%`;
- subtitle top border, segment fill, and playhead tail blur/jitter persisted;
- boundary/move guide behavior diverged from the 01.00.15 contract;
- keyboard/editor focus churn appeared around playback boundary crossing.

These are not active implementation requirements. They are rollback reasons and
no-regression checks.

## Verification Order

1. `git diff --check`
2. `cd ios && Scripts/validate_version.sh`
3. Focused tests:
   - `SubtitleFrameTrackGestureManagerTests`
   - `ContentViewModelTests`
   - `SubtitleTimelineRowsTests`
   - `KeyboardNavigationOverlayPolicyTests`
   - `PlaybackRefreshClockTests`
   - `PlaybackPerformanceMonitorTests`
   - `LightweightVideoPlayerViewTests`
4. `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet`
5. Connected iPad install/log proof when requested or available.

## Acceptance Criteria

- Default behavior matches `v01.00.15` SwiftUI timeline semantics.
- Taption's internal structure moves toward Final Cut Pro/LumaFusion/CapCut/
  VLLO-class NLE ownership while preserving the 01.00.15 visible product.
- Timeline internals follow NLE-style owner separation: clock, render surface,
  interaction preview, document commit, and text focus do not shake each other.
- AVPlayer/decoder/observer cadence matches source video FPS; 120Hz display
  smoothness is produced by the timeline visual layer, not by 120Hz AVPlayer
  callbacks.
- Static timeline content is cached; dynamic playhead/guide overlays move
  independently without rebuilding subtitle block views.
- Current subtitle lookup is indexed, not a full scan on every frame.
- Playback hot path can resolve playhead X from a precomputed frame-to-X cache
  and push it directly to a layer/surface transform.
- No Metal default path is required for normal release execution.
- 120Hz-capable devices continue to report full display cadence for visual
  playback paths.
- CPU work is reduced without changing subtitle editing behavior.
- Any visible UI/UX drift from 01.00.15 causes the performance patch to be
  reverted or split into a separate bug.
