# ACTION_ITEMS.md

## Operating Rules

- This file is the single source of truth for every remaining Taption action
  item. Do not keep a separate live NLE queue, Whisper queue, roadmap queue, or
  handoff-only queue outside this file.
- Completed work and proof summaries move to
  `docs/planning_queue/complete_action_item.md`.
- Rejected experiments and false proof methods move to
  `docs/planning_queue/waste_action_item.md`.
- `docs/nle_engine/*`, `docs/speech_stt/*`, release notes, validation evidence,
  and Jammini handoffs are reference/proof ledgers only. If a future task still
  needs action, copy the action here and keep the other document non-live.
- UI / UX changes are allowed only when the owner explicitly requested them.
- UI / UX baselines may change when the owner explicitly requests a new
  direction; preserve unrelated behavior outside that requested scope.
- Broad simulator/full regression runs are owner-requested only. Default
  validation is focused test/build/log proof for the touched owner path.
- Connected iPad proof is preferred when the owner reports an iPad-only runtime,
  touch, playback, or STT symptom.

## Current Context

- canonical branch: `main`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- latest local/device behavior checkpoint: `01.00.46 (102)`
- latest TestFlight result: build `75`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `7919fed2-fa94-433b-8ee8-44d4b6384376`
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## Live Action Item Order

- remaining live action item count: `22`
- current active order: `3 / 22`
- current active item: `subtitle-boundary-playback-hitch`
- latest completed NLE slice: `C130 boundary-stress gate hardening` completed in
  `01.00.46 (102)`. Connected-iPad changed-feature proof passed
  `basic_features` and dense snap-on `nle_playback` at
  `ios/Reports/BetaDeviceTest/c130-boundary-stress-gate-changed-feature-20260629T1246Z/`.
  NLE-only snap-on/off proof passed at
  `ios/Reports/NLEValidationMatrix/c130-boundary-stress-gate-nle-only-20260629T1248Z/`.
  Changed snap-on recorded failures `[]`, display/source/observer `120/30/30`,
  frame drops `0`, playback cache rebuilds `0`, render packet samples `17`,
  boundary crossings `70`, dense active-syncs per boundary `1.0`,
  active-subtitle projection reuse `302`, C127 total/full/compact payloads
  `71/25/46`, C128 hit/miss/hit-ratio `24/0/1.0`, C128 steady reuse `266`,
  C128 fast-path ratio `0.917`, C128 boundary count `95`, C128 lookup max about
  `0.0108ms`, C129 active records `10/10`, C129 deferred snap/cache/boundary
  counts `0/0/0`, SwiftUI publish events `0`, boundary-stress tick/publish/CPU
  `60/18/55.7`, playhead handle/grip desync `0.0/0.0`, time widget
  applied/measured `108.0/100.5`, preview widget applied/measured
  `240.0/227.5`, widget width violations `0/0`, and visual snapshots captured.
  Matrix snap-on/off recorded failures `[]/[]`, render packet samples `16/17`,
  dense active-syncs per boundary `1.0/1.0`, projection reuse `302/300`, C128
  hit/miss/hit-ratio `24/0/1.0` / `25/0/1.0`, C128 steady reuse `266/264`,
  C128 fast-path ratio `0.917/0.913`, C128 boundary count `95/95`, C128 lookup
  max about `0.0124ms/0.0113ms`, C129 active records `10/10` / `10/10`, C129
  deferred snap/cache/boundary counts `0/0/0` / `0/0/0`, CPU p95 `56.0/56.2`,
  boundary-stress tick/publish/CPU `60/18/56.0` / `60/18/56.2`, and widget
  width violations `0/0`.
- order:
  1. `paid-upfront no-ads public product`
  2. `complete-nle-100-percent-playback-optimization`
  3. `subtitle-boundary-playback-hitch`
  4. `touch-latency-procreate-class-input-pipeline`
  5. `cut-boundary-candidates`
  6. `recognition-quality-release-gate`
  7. `vad-on-and-fixed-stt2-candidate`
  8. `recognition-model-lifecycle-hardening`
  9. `recognition-backend-alternatives-benchmark`
  10. `video-player-l-handle-topmost-touch-target`
  11. `subtitle-video-close-x-red-dim-affordance`
  12. `edit-mode-stabilization-watchlist`
  13. `changed-feature-auto-validation`
  14. `app-store-closeout`
  15. `subtitle-video-export-includes-source-audio`
  16. `beta-basic-features-cut-boundary-sampling-truth`
  17. `first-release-feature-gating`
  18. `ipad-portrait-refinement-and-iphone-support`
  19. `high-tier-stt1-stt2-vad-ensemble`
  20. `external-ai-subtitle-review`
  21. `desktop-to-mobile-recognition-profile-bridge`
  22. `rnnoise-audio-noise-reduction`

## P0. Paid-First Release Direction

### `paid-upfront no-ads public product`

- Decision: Taption's first public App Store release is a paid upfront app.
- Public release direction:
  - no banner/interstitial/rewarded ads in the paid public product.
  - no public `Remove Ads` upsell as the core monetization feature.
  - on-device Auto Caption / Recognition is part of the paid value, not a vague
    future extra.
  - Help, screenshots, App Store copy, privacy copy, and review notes describe
    Taption as a paid subtitle editor with local/on-device Recognition.
- Remaining actions:
  1. Audit release target for live AdMob plist keys, SKAdNetwork metadata, linked
     ad SDKs, public Remove Ads strings, stale roadmap copy, and privacy-copy
     conflicts.
  2. Remove the public editor/home top banner reserved area now that the product
     direction is confirmed as paid upfront:
     - no empty top ad spacer, placeholder, or banner accessibility surface in the
       paid public UI.
     - remove or hard-disable `HomeBannerAdSurfaceView` /
       `HomeBannerAdPlaceholderView` from public editor layout while keeping any
       Debug/Beta ad harness explicitly non-public.
     - verify iPad landscape and portrait editor layout after removal so the
       canvas, toolbar, timeline, and safe-area offsets do not inherit a stale
       banner height.
  3. Keep Debug/Beta ad and StoreKit test harnesses documented as non-public if
     they stay in the target for regression proof.
  4. Check App Store Connect pricing/proceeds table before release and record the
     chosen paid app tier from the actual account UI before treating price as
     final.
  5. Re-run public/beta/debug surface proof before App Store closeout.
- Batch validation trigger: paid-first code/copy audits do not automatically
  trigger STT or full regression. Run STT-focused/full coverage only when
  speech owner files changed or an explicit release-closeout proof gate needs
  that coverage; otherwise keep validation focused on monetization/help policy.
- Owner files/docs:
  - `docs/product_behavior/MONETIZATION_AND_HELP_POLICY.md`
  - `docs/planning_queue/MOBILE_RELEASE_ROADMAP.md`
  - `ios/Taption/Core/Monetization/*`
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Taption/UI/Release/AdMobHomeBannerView.swift`
  - `ios/Taption/UI/Common/SharedEditorHomeViews.swift`
  - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`
  - `ios/Taption/Core/Common/Utilities/AppUIStrings.swift`

## P0. Complete NLE / Playback Speed

### `complete-nle-100-percent-playback-optimization`

- Owner symptom: playback is still too slow. Treat this as the top NLE hot-path
  priority, not as a cosmetic animation problem.
- Goal: complete the NLE owner split so playback, playhead, frame/time widgets,
  active subtitle lookup, timeline rendering, touch preview, document commits,
  STT progress, export, and diagnostics do not fight on the same hot path.
- Non-negotiables:
  - preserve `display_fps=120` visual cadence on supported iPads.
  - AVPlayer observer/source cadence stays around source FPS; do not solve this
    by lowering display smoothness.
  - frame/time widgets, active subtitle highlight, rendered subtitle, waveform,
    and playhead must remain visually in sync during playback and scrubbing.
  - playback proof must separate AV/baseline, active subtitle sync, timeline
    render fan-out, SwiftUI publish pressure, cache rebuilds, and diagnostics I/O.
- Current proof baseline:
  - C101 AV-only probe proves AV/baseline playback is not the CPU root owner:
    snap-on CPU p95 `5.3`, snap-off CPU p95 `5.9`, display `120.0`, observer
    `30.0`, frame drops `0`.
  - C102 source-sync coalescing keeps snap-off under the previous CPU target
    (`94.0`) but snap-on remains high (`96.6`), so the next owner is
    visible-range/render-node fan-out, not AV playback.
  - C103 visible-range render-node filtering and compact analyzer gates landed
    in commit `5333020c`. Connected-iPad snap on/off proof passed with display
    `120.0`, observer/source `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `17`, and C103 fields present. CPU p95 stayed
    around `97.0`, and `subtitle_render_node_skipped_count=0` in the 48-subtitle
    dense proof, so C103 did not identify render-node count as the current CPU
    reducer.
  - C104 retained render packet diagnostics landed after C103. Connected-iPad
    changed-feature proof `c104-changed-feature-20260628T2303Z` passed
    `basic_features` and `nle_playback`; C104 fields were present in all render
    packet samples, retained render window was `hit` for 15 playback samples,
    `miss` for 0 playback samples, playback stability key changes were `0`, and
    playback cache rebuilds stayed `0`. CPU p95 remained high at `95.6`, so the
    next owner is not retained render-window churn.
  - C105 static text reuse diagnostics landed after C104. Connected-iPad
    changed-feature proof `c105-changed-feature-20260628T2326Z` passed
    `basic_features` and `nle_playback`; dense snap-on proof
    `c105-dense-snap-on-20260628T2328Z` and snap-off proof
    `c105-dense-snap-off-20260628T2330Z` both passed with display `120.0`,
    observer/source `30.0`, frame drops `0`, playback cache rebuilds `0`,
    render packet samples `17`, and C103/C104/C105 fields present. C105 text
    measurement counts were `0` in the dense viewport because timeline text was
    collapsed, while CPU p95 stayed high (`96.3` snap-on, `94.9` snap-off). The
    current CPU owner is therefore still outside visible text measurement.
  - C106 overlay layer ownership diagnostics landed after C105. Connected-iPad
    changed-feature proof `c106-changed-feature-fix-20260628T1449Z` passed
    `basic_features` and dense snap-on `nle_playback`; strict snap-on reanalysis
    and dense snap-off proof `c106-dense-snap-off-20260628T1450Z` both passed
    with display `120.0`, observer/source `30.0`, frame drops `0`, playback cache
    rebuilds `0`, render packet samples `17`, C103/C104/C105/C106 fields present,
    and C106 playback overlay packet stability key changes `0`. CPU p95 stayed
    high (`97.2` snap-on, `100.1` snap-off), so overlay owner topology is now
    proven but not the current CPU reducer.
  - C107 diagnostics I/O budget analyzer gate landed as a measurement-only
    checkpoint. Reanalysis files:
    `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-c107.txt`
    and
    `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis-c107.txt`.
    Both passed with failures `[]`, display `120.0`, observer/source `30.0`,
    frame drops `0`, playback cache rebuilds `0`, render packet samples `17`,
    C103/C104/C105/C106/C107 gates present, and strict C107 session scoping
    (`c107_unscoped_record_count=0`, `c107_session_mismatch_record_count=0`).
  - C107 measured current-session automation rate at `13.810/sec` snap-on and
    `13.508/sec` snap-off. `timeline_render_packet_sample` was only about
    `0.75/sec`, while `playhead_time_widget_placement_sample` was about
    `6.44/sec` snap-on / `6.18/sec` snap-off and
    `playback_active_subtitle_synced` was about `3.13/sec` / `3.11/sec`.
    Do not throttle away render packet proof first; the next CPU owner is
    high-frequency playhead widget placement and active-subtitle sync publish
    coalescing.
  - C107b publish coalescing landed in `01.00.20 (76)`. Connected-iPad
    changed-feature proof
    `ios/Reports/BetaDeviceTest/c107b-changed-feature-final-20260628T155647Z/`
    passed `basic_features` and dense snap-on `nle_playback`; dense snap-off
    proof `ios/Reports/BetaDeviceTest/c107b-dense-snap-off-final-20260628T160034Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `17`, SwiftUI publish events `0`, C103/C104/C105/
    C106/C107/C107b fields present, and visual snapshots captured. C107b reduced
    playhead widget placement diagnostics to about `0.44-0.49/sec`; CPU p95
    improved to `91.3` snap-on and `90.3` snap-off but is still high enough that
    the next NLE owner remains open.
  - C108 boundary transaction proof landed in `01.00.21 (77)`. Connected-iPad
    changed-feature proof
    `ios/Reports/BetaDeviceTest/c108-boundary-transaction-pass-20260629T0136Z/`
    passed `basic_features` and dense snap-on `nle_playback`; dense snap-off
    proof
    `ios/Reports/BetaDeviceTest/c108-boundary-transaction-snap-off-20260629T0139Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `17`, SwiftUI publish events `0`, C108 boundary
    transaction identities `70/70`, and visual snapshots captured. Boundary
    evidence showed active sync, render packet, tick budget, publish budget, and
    frame-drop counter coverage at `1.0`; playhead widget coverage was about
    `0.63` because C107b keeps that stream intentionally low-rate. CPU p95
    remained high (`94.7` snap-on, `94.5` snap-off), so the next reducer is
    boundary-near playback position publish/tick-skip burst reduction.
  - C109 boundary reducer landed in `01.00.22 (78)`. Connected-iPad
    changed-feature proof
    `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-20260629T0210Z/`
    passed `basic_features` and dense snap-on `nle_playback`; dense snap-off
    proof
    `ios/Reports/BetaDeviceTest/c109-boundary-reducer-final-snap-off-20260629T0212Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `16`, SwiftUI publish events `0`, C108 boundary
    transaction identities `70/70`, C109 boundary position coalescing `70/70`,
    and visual snapshots captured. Boundary-near playback position publish max
    dropped from C108 `49` to `20` on both snap modes; boundary-near tick-skip
    max dropped from `38/41` to `33/32`; CPU p95 improved to `89.0` snap-on and
    `92.3` snap-off.
  - C110 localized boundary visual transaction landed in `01.00.23 (79)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-20260628T173734Z/`
    passed `basic_features`, `editor_workflow`, and dense snap-on
    `nle_playback`; dense snap-off proof
    `ios/Reports/BetaDeviceTest/c110-localized-visual-transaction-snap-off-20260628T174322Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `16`, SwiftUI publish events `0`, C108 boundary
    transaction identities `70/70`, C109 boundary position coalescing `70/70`,
    C110 localized boundary ratio `1.0`, affected cell max `2`, whole-surface
    videoState invalidation max `0`, and visual snapshots captured. Boundary
    playback position publish max stayed bounded at `19` on both snap modes;
    tick-skip max was `30` snap-on / `27` snap-off; CPU p95 was `91.0` snap-on
    and `85.7` snap-off.
  - C111 playback overlay publish reducer landed in `01.00.24 (80)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-pass-20260628T181547Z/`
    passed `basic_features`, `editor_workflow`, and dense snap-on
    `nle_playback`; dense snap-off proof
    `ios/Reports/BetaDeviceTest/c111-root-publish-overlay-snap-off-20260628T181710Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `16/17`, SwiftUI publish events `0`, C108
    boundary transaction identities `70`, C110 localized boundary ratio `1.0`,
    whole-surface videoState invalidation max `0`, C111 root active-subtitle
    publish max `0`, suppressed root publish max `1`, localized playback bus max
    `1`, and snap tick budget max below `0.007ms`. CPU p95 improved to `81.8`
    snap-on and `79.1` snap-off.
  - C112 boundary tick-skip owner selection landed in `01.00.25 (81)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`
    passed `basic_features`, `editor_workflow`, and dense snap-on
    `nle_playback`; dense snap-off proof
    `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `17/16`, SwiftUI publish events `0`, C112 owner
    selection ratio `1.0`, unexpected display tick-skip count `0`, overlay fanout
    max `1`, visible density max `96`, and visual snapshots captured. CPU p95 is
    `80.6` snap-on / `78.5` snap-off, so boundary tick scheduling and overlay
    fanout are no longer the next CPU owner.
  - C113 visible-density primitive-pressure owner selection landed in
    `01.00.26 (82)`. Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c113-primitive-pressure-pass-20260628T230416Z/`
    passed `basic_features` and dense snap-on `nle_playback`; dense snap-off
    proof
    `ios/Reports/BetaDeviceTest/c113-primitive-pressure-snap-off-20260628T230716Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `17/16`, SwiftUI publish events `0`, C113
    boundary primitive-pressure ratio `1.0`, visible density max `96`, static
    primitive max `288`, dynamic primitive max `5`, pressure score max `3.05`,
    violation sum `0`, and visual snapshots captured. CPU p95 is `77.3`
    snap-on / `80.5` snap-off, so the next reducer owner is dense subtitle track
    primitives rather than retained geometry or dynamic overlay fanout.
  - C114 dense subtitle track primitive reducer landed in `01.00.27 (83)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c114-dense-primitive-pass-20260629T0010Z/`
    passed `basic_features` and dense snap-on `nle_playback`; dense snap-off
    proof
    `ios/Reports/BetaDeviceTest/c114-dense-primitive-snap-off-20260629T0015Z/`
    also passed. Both NLE analyzer runs recorded failures `[]`, display
    `120.0`, source/observer `30.0`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `16/16`, SwiftUI publish events `0`, C114
    boundary primitive-reducer ratio `1.0`, interactive/chrome reduction max
    `95/95`, reduced static primitive max `98`, pressure reduction max `190`,
    reduced static pressure score max `1.02`, violation sum `0`, and visual
    snapshots captured. CPU p95 is `48.5` snap-on / `48.5` snap-off. C112
    tick-skip burst max `90/91` is expected 120Hz-to-source-FPS coalescing:
    expected-skip flag `true`, unexpected count `0`.
  - C105b text-visible playback probe and C114 input-hit-test preservation
    landed in `01.00.28 (84)`. Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c105b-hit-test-pass-20260629T0938Z/` passed
    `basic_features` and dense snap-on `nle_playback`; the NLE analyzer recorded
    failures `[]`, display/source/observer `120/30/30`, frame drops `0`,
    playback cache rebuilds `0`, render packet samples `16`, CPU p95 `55.2`,
    C114 hit-test-only primitive max `95`, input hit-test primitive max `96`,
    and input-hit-test preservation violation sum `0`. The dedicated text-visible
    probe `ios/Reports/BetaDeviceTest/c105b-text-visible-snap-on-pass-20260629T0945Z/`
    also passed with failures `[]`, display/source/observer `120/30/30`, frame
    drops `0`, render packet samples `17`, C105 static text block max `48`,
    line max `48`, character max `1911`, CPU p95 `99.2`, playback cache rebuild
    events `2`, and cache rebuild events `8`. This reopens C105b visible text
    measurement/cache behavior as the next evidence-backed owner.
  - C116 retained static subtitle text raster layer and subtitle preview `240pt`
    guard landed in `01.00.31 (87)`. Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c116-retained-static-text-layer-preview240-changed-feature-final-20260629T023011Z/`
    passed `basic_features` and dense snap-on `nle_playback`.
  - Dedicated C116 text-visible proof
    `ios/Reports/BetaDeviceTest/c116-retained-static-text-raster-preview240-snap-on-20260629T022459Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `16`, C116 playback
    raster cache hit max `48`, miss/rebuild/fallback max `0`, stability-key
    changes `0`, retained static text primitive max `48`, SwiftUI static text
    body max `0`, subtitle preview applied min `240.0`, measured max `227.5`,
    applied-below-measured count `0`, time widget applied-below-measured count
    `0`, CPU p95 `93.5`, and visual snapshots captured.
  - C117 boundary position publish reducer and attribution landed in
    `01.00.32 (88)`. Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c117-boundary-publish-attribution-pass-20260629T1236Z/`
    passed `basic_features` and dense snap-on `nle_playback`.
  - Dedicated C117 text-visible proof
    `ios/Reports/BetaDeviceTest/c117-text-visible-detachment-clean-pass-20260629T1239Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `16`, boundary
    publish suppressed max `33`, sent max `0`, render-clock records `32`,
    compositor records `16`, unknown owner candidates `{}`, playhead handle/grip
    desync max `0`, widget applied-below-measured counts `0`, current-session
    `playhead_overlay_detachment_detected` count `0`, CPU p95 `92.6`, and
    visual snapshots captured.
  - C118 high-zoom render-clock budget landed in `01.00.33 (89)`. Connected-iPad
    changed-feature proof
    `ios/Reports/BetaDeviceTest/c118-render-clock-budget-changed-feature-20260629T1301Z/`
    passed `basic_features`, `editor_workflow`, and dense snap-on
    `nle_playback`.
  - Dedicated C118 text-visible proof
    `ios/Reports/BetaDeviceTest/c118-high-zoom-render-clock-text-visible-20260629T1304Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `17`, C118 high-zoom
    budget active records `32`, target publish rate max `30.0Hz`, observed
    publish rate max `28.978Hz`, unknown owner candidates `{}`, playhead handle/
    grip desync max `0`, widget applied-below-measured counts `0`, current-
    session `playhead_overlay_detachment_detected` count `0`, CPU p95 `70.3`,
    and visual snapshots captured.
  - C119 static text composited-surface cache landed in `01.00.34 (90)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c119-static-text-surface-cache-guard-changed-feature-20260629T1344Z/`
    passed `basic_features` and dense snap-on `nle_playback`.
  - Dedicated C119 text-visible proof
    `ios/Reports/BetaDeviceTest/c119-static-text-surface-cache-guard-text-visible-20260629T1345Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `16`, C119 source
    tiles max `48`, composited draw max `3`, tile draw reduction max `45`,
    reduction ratio max `0.94`, playback surface cache miss/rebuild/fallback
    max `0`, surface stability changes `0`, playhead handle/grip desync max
    `0`, widget applied-below-measured counts `0`, current-session
    `playhead_overlay_detachment_detected` count `0`, CPU p95 `71.1`, and
    visual snapshots captured.
  - C120 viewport-overdraw attribution landed in `01.00.35 (91)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c120-viewport-overdraw-changed-feature-pass-20260629T1421Z/`
    passed `basic_features` and dense snap-on `nle_playback`. Standard dense
    playback had C120 fields in all `16` render packet samples, ratio max `1.0`,
    owner candidate `none`, frame drops `0`, playback cache rebuilds `0`, and
    CPU p95 `61.2`.
  - Dedicated C120 text-visible proof
    `ios/Reports/BetaDeviceTest/c120-viewport-overdraw-text-visible-20260629T1423Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `16`, C120
    content/viewport ratio max `100.0`, content width max `136600.0`, viewport
    width max `1366.0`, full-width timeline layer count max `4`, full-width
    layer draw-area ratio max `400.0`, owner candidates
    `full_width_timeline_layers:15, none:1`, playhead handle/grip desync max
    `0`, widget applied-below-measured counts `0`, CPU p95 `73.7`, and visual
    snapshots captured. C120 selects full-width timeline layer clipping/reduction
    as the next NLE implementation owner.
  - C121 viewport layer clipping/reduction landed in `01.00.36 (92)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c121-viewport-layer-clipping-final-20260629T1502Z/`
    passed `basic_features` and dense snap-on `nle_playback`. Standard dense
    playback recorded failures `[]`, display/source/observer `120/30/30`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C121
    after full-width layer count max `0`, viewport layer draw-area ratio max
    `4.0`, hit-test overlay not-preserved count `0`, owner candidate `none`,
    and CPU p95 `54.3`.
  - Dedicated C121 text-visible proof
    `ios/Reports/BetaDeviceTest/c121-viewport-layer-clipping-final-text-visible-20260629T1504Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `16`, C120
    content/viewport ratio max `100.0`, C120 full-width layer draw-area ratio max
    `400.0`, C121 active records `15`, clipped layer count max `4`, after
    full-width layer count max `0`, layer width reduction ratio max `0.99`,
    viewport layer draw-area ratio max `4.0`, full-width draw-area reduction
    ratio max `0.99`, visible content coverage min `1.0`, hit-test overlay
    not-preserved count `0`, C114 input-hit-test violation sum `0`, playhead
    handle/grip desync max `0`, widget applied-below-measured counts `0`, CPU
    p95 `72.0`, and visual snapshots captured.
  - C122 viewport-page static canvas fill cache landed in `01.00.37 (93)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c122-static-canvas-surface-cache-final-20260629T1600Z/`
    passed `basic_features` and dense snap-on `nle_playback`. Standard dense
    playback recorded failures `[]`, display/source/observer `120/30/30`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `17`, C122
    source fill primitive max `96`, painted fill primitive max `1`, reduction
    ratio max `0.99`, cache miss/rebuild/fallback max `0/0/0`, owner candidates
    `viewport_page_static_canvas_cache:16, none:1`, playhead/widget violations
    `0`, CPU p95 `56.7`, and visual snapshots captured.
  - Dedicated C122 high-zoom text-visible proof
    `ios/Reports/BetaDeviceTest/c122-static-canvas-surface-cache-text-visible-20260629T1558Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `17`, C121
    active-record ratio `0.94`, C122 active-record ratio `0.94`, source fill
    primitive max `96`, painted fill primitive max `23`, reduction count max
    `73`, reduction ratio max `0.76`, cache hit max `23`, cache
    miss/rebuild/fallback max `0/0/0`, cache stability key changes `0`,
    playhead/widget violations `0`, CPU p95 `76.4`, and visual snapshots
    captured. STT/full validation was not run because this slice touched NLE
    render/validation paths only.
  - C123 viewport static canvas surface pruning landed in `01.00.38 (94)`.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c123-static-canvas-surface-pruning-final-20260629T1632Z/`
    passed `basic_features` and dense snap-on `nle_playback`. Standard dense
    playback recorded failures `[]`, display/source/observer `120/30/30`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C122
    source/painted fill max `96/1`, C123 resolved/drawn surface max `1/1`,
    playhead/widget violations `0`, CPU p95 `56.4`, and visual snapshots
    captured.
  - Dedicated C123 high-zoom text-visible proof
    `ios/Reports/BetaDeviceTest/c123-static-canvas-surface-pruning-text-visible-20260629T1636Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `16`, C121/C122
    active ratios `0.94/0.94`, C122 source/painted fill max `96/2`, C123
    active ratio `0.94`, resolved/drawn/pruned surface max `23/2/22`, pruned
    ratio max `0.96`, cache miss/rebuild/fallback max `0/0/0`,
    playhead/widget violations `0`, CPU p95 `71.3`, and visual snapshots
    captured. STT/full validation was not run because this slice touched NLE
    render/validation paths only.
  - C124 viewport static text surface pruning landed in `01.00.39 (95)`.
    The slice also prevents a zero-surface C124 viewport from falling back to a
    full static-text tile draw.
    Connected-iPad changed-feature proof
    `ios/Reports/BetaDeviceTest/c124-static-text-surface-pruning-final-r2-20260629T080959Z/`
    passed `basic_features` and dense snap-on `nle_playback`. Standard dense
    playback recorded failures `[]`, display/source/observer `120/30/30`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `16`, C124
    fields present, playhead/widget violations `0`, CPU p95 `56.9`, and visual
    snapshots captured.
  - Dedicated C124 high-zoom text-visible proof
    `ios/Reports/BetaDeviceTest/c124-static-text-surface-pruning-text-visible-r2-20260629T081118Z/`
    passed with failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `17`, C119
    source/composited/drawn static text surface max `48/3/2`, C124 active ratio
    `0.94`, resolved/drawn/pruned surface max `3/2/2`, pruned ratio max `0.67`,
    cache miss/rebuild/fallback max `0/0/0`, playhead/widget violations `0`,
    CPU p95 `73.4`, and visual snapshots captured. STT/full validation was not
    run because this slice touched NLE render/validation paths only.
- Next implementation slices:
  1. Select the next NLE owner from fresh post-C126 proof. Do not guess the next
     reducer; compare retained packets, off-main text measurement, overlay layer
     ownership, diagnostics I/O, and any newly measured C124-adjacent text owner.
  2. Keep C114 body tap preservation, C116 raster-cache gates, C117 boundary-
     publish/compositor gates, C118 high-zoom render-clock gates, C119 static
     text surface gates, C120 viewport-overdraw gates, and C121 viewport layer
     clipping gates enabled while reducing the next measured owner.
- Owner files:
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`

### `subtitle-boundary-playback-hitch`

- Symptom: playback briefly hesitates at subtitle boundaries even with magnetic
  snap on or off.
- Latest real-device log read:
  - User-visible recording:
    `/Users/u_mo_c/Downloads/ScreenRecording_06-28-2026 23-48-13_1.MP4`.
  - No fresh iCloud `TaptionLogs` file was found under
    `$HOME/Library/Mobile Documents`; use the app-container logs collected
    immediately after the recording:
    `ios/Reports/BetaDeviceTest/c106-changed-feature-fix-20260628T1449Z-nle_playback/nle-device-timeline-analysis-strict.txt`
    and
    `ios/Reports/BetaDeviceTest/c106-dense-snap-off-20260628T1450Z/nle-device-timeline-analysis.txt`.
  - Latest C112 current-code proof:
    `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-pass-20260628T215848Z/`
    and
    `ios/Reports/BetaDeviceTest/c112-boundary-owner-selection-snap-off-20260628T220842Z/`.
  - Snap-on and snap-off both crossed `70` subtitle boundaries with C108
    transaction identity records `70/70`, `frame_drop_count=0`,
    `display_fps_max=120.0`, `source_fps_max=30.0`, and
    `observer_fps_max=30.0`, so the current hitch is not proven as an
    AVPlayer/video-frame drop or magnetic snap-only failure.
  - Boundary-adjacent evidence coverage is now gated: active sync, render packet,
    tick budget, publish budget, and frame-drop counter coverage were `1.0`;
    playhead widget coverage was about `0.63` because C107b keeps that stream
    intentionally low-rate.
  - C112 proves the remaining boundary tick-skip bursts are expected
    pixel-threshold coalescing, not unexpected scheduler pressure: unexpected
    tick-skip count `0` / `0`, owner selection ratio `1.0` / `1.0`, overlay
    fanout max `1` / `1`, visible density max `96` / `96`, C111 root
    active-subtitle publish max `0` / `0`, playback cache rebuilds `0` / `0`,
    and CPU p95 `80.6` snap-on / `78.5` snap-off.
  - `01.00.41 (97)` boundary-stress slice passed connected-iPad changed-feature
    proof at
    `ios/Reports/BetaDeviceTest/boundary-stress-changed-feature-20260629T0944Z/`
    and NLE-only snap-on/off matrix proof at
    `ios/Reports/NLEValidationMatrix/boundary-stress-nle-only-20260629T0946Z/`.
    Snap-on/off recorded failures `[]`, display/source/observer `120/30/30`,
    frame drops `0/0`, playback cache rebuilds `0/0`, render packet samples
    `17/16`, boundary crossings `70/70`, boundary-stress tick max `62/62`,
    boundary-stress publish max `18/18`, boundary-stress CPU p95 `56.6/55.8`,
    SwiftUI publish events `0/0`, playhead handle/grip desync `0.0/0.0`, and
    widget width violations `0/0`.
  - `01.00.42 (98)` projection-reuse gate slice passed connected-iPad
    changed-feature proof at
    `ios/Reports/BetaDeviceTest/projection-reuse-gate-changed-feature-20260629T1910Z/`
    and NLE-only snap-on/off matrix proof at
    `ios/Reports/NLEValidationMatrix/projection-reuse-gate-nle-only-20260629T1912Z/`.
    The analyzer now fails dense NLE playback if
    `active_subtitle_projection_reuse_count` is below `100`. Changed snap-on
    recorded failures `[]`, display/source/observer `120/30/30`, frame drops
    `0`, playback cache rebuilds `0`, render packet samples `17`, boundary
    crossings `70`, projection reuse `301`, boundary-stress tick/publish/CPU
    `60/17/56.5`, SwiftUI publish events `0`, playhead handle/grip desync
    `0.0/0.0`, time widget applied/measured `108.0/100.5`, preview widget
    applied/measured `240.0/227.5`, and widget width violations `0/0`.
    Matrix snap-on/off recorded projection reuse `300/301`, tick max `61/61`,
    publish max `18/17`, CPU p95 `56.5/55.8`, frame drops `0/0`, playback cache
    rebuilds `0/0`, and widget width violations `0/0`.
  - `01.00.43 (99)` active-subtitle sync diagnostic coalescing slice passed
    connected-iPad changed-feature proof at
    `ios/Reports/BetaDeviceTest/c127-active-sync-changed-feature-20260629T1049Z/`
    and NLE-only snap-on/off matrix proof at
    `ios/Reports/NLEValidationMatrix/c127-active-sync-nle-only-20260629T1050Z/`.
    The analyzer now fails dense NLE playback if boundary records are missing,
    compact C127 payload evidence is absent, or dense active-subtitle sync
    emissions exceed `2.0` per subtitle boundary. Changed snap-on recorded
    failures `[]`, display/source/observer `120/30/30`, frame drops `0`,
    playback cache rebuilds `0`, render packet samples `16`, boundary crossings
    `70`, dense active-syncs per boundary `1.0`, active-subtitle projection reuse
    `302`, C127 total/full/compact payloads `71/25/46`, C127 boundary count
    `70`, SwiftUI publish events `0`, boundary-stress tick/publish/CPU
    `62/17/55.1`, playhead handle/grip desync `0.0/0.0`, time widget
    applied/measured `108.0/100.5`, preview widget applied/measured
    `240.0/227.5`, and widget width violations `0/0`. Matrix snap-on/off
    recorded compact C127 payloads `46/46`, dense active-syncs per boundary
    `1.0/1.0`, render packet samples `16/17`, CPU p95 `56.6/56.7`, frame drops
    `0/0`, playback cache rebuilds `0/0`, and widget width violations `0/0`.
  - `01.00.44 (100)` C128 playback boundary snapshot slice passed connected-iPad
    changed-feature proof at
    `ios/Reports/BetaDeviceTest/c128-boundary-snapshot-fastpath-changed-feature-20260629T1138Z/`
    and NLE-only snap-on/off matrix proof at
    `ios/Reports/NLEValidationMatrix/c128-boundary-snapshot-fastpath-nle-only-20260629T1140Z/`.
    Playback active-subtitle sync now reuses a playback-session timeline snapshot
    and a precomputed boundary snapshot while active playback is not dragging or
    applying a pending selection override. The analyzer now fails dense NLE
    playback if C128 snapshot evidence is missing, hit count is absent, steady
    reuse is too low, fast-path ratio drops below `0.90`, miss count exceeds
    `5`, boundary count is too low, lookup max exceeds budget, or hit ratio
    drops below `0.95`. Changed snap-on recorded failures `[]`,
    display/source/observer `120/30/30`, frame drops `0`, playback cache rebuilds
    `0`, render packet samples `16`, boundary crossings `70`, dense active-syncs
    per boundary `1.0`, projection reuse `300`, C127 total/full/compact payloads
    `71/25/46`, C128 hit/miss/hit-ratio `25/0/1.0`, C128 steady reuse `265`,
    C128 fast-path ratio `0.914`, C128 boundary count `95`, C128 lookup max
    about `0.0163ms`, SwiftUI publish events `0`, boundary-stress tick/publish
    `61/18`, playhead handle/grip desync `0.0/0.0`, time widget
    applied/measured `108.0/100.5`, preview widget applied/measured
    `240.0/227.5`, and widget width violations `0/0`. Matrix snap-on/off
    recorded failures `[]/[]`, projection reuse `302/302`, C128
    hit/miss/hit-ratio `25/0/1.0` / `25/0/1.0`, C128 steady reuse `267/268`,
    C128 fast-path ratio `0.914/0.915`, C128 boundary count `95/95`, C128 lookup
    max about `0.0110ms/0.0128ms`, frame drops `0/0`, playback cache rebuilds
    `0/0`, and widget width violations `0/0`.
  - `01.00.45 (101)` C129 playback deferral slice passed connected-iPad
    changed-feature proof at
    `ios/Reports/BetaDeviceTest/c129-playback-deferral-changed-feature-20260629T1219Z/`
    and NLE-only snap-on/off matrix proof at
    `ios/Reports/NLEValidationMatrix/c129-playback-deferral-nle-only-20260629T1221Z/`.
    Playback now defers playback-session timeline cache invalidation and
    playhead snap-candidate refresh while active playback is not scrubbing,
    dragging, looping, or applying a pending selection override, then flushes
    deferred work on scrub, timeline interaction, boundary drag, segment move,
    or playback stop. The analyzer now requires C129 policy fields in dense NLE
    proof without forcing artificial nonzero counts during ordinary playback.
    Changed snap-on recorded failures `[]`, display/source/observer
    `120/30/30`, frame drops `0`, playback cache rebuilds `0`, render packet
    samples `16`, boundary crossings `70`, projection reuse `302`, C129 active
    records `10/10`, C129 deferred snap/cache/boundary counts `0/0/0`, CPU p95
    `55.9`, playhead handle/grip desync `0.0/0.0`, time widget applied/measured
    `108.0/100.5`, preview widget applied/measured `240.0/227.5`, and widget
    width violations `0/0`. Matrix snap-on/off recorded C129 active records
    `10/10` / `10/10`, deferred snap/cache/boundary counts `0/0/0` / `0/0/0`,
    frame drops `0/0`, playback cache rebuilds `0/0`, CPU p95 `57.3/56.5`, and
    widget width violations `0/0`.
  - `01.00.46 (102)` C130 boundary-stress gate hardening slice passed
    connected-iPad changed-feature proof at
    `ios/Reports/BetaDeviceTest/c130-boundary-stress-gate-changed-feature-20260629T1246Z/`
    and NLE-only snap-on/off matrix proof at
    `ios/Reports/NLEValidationMatrix/c130-boundary-stress-gate-nle-only-20260629T1248Z/`.
    Changed-feature passed `basic_features` plus dense snap-on `nle_playback`;
    matrix passed snap-on and snap-off with the tightened boundary-stress
    thresholds `70/24/65`. Changed snap-on recorded failures `[]`, app
    version/build `01.00.46/102`, display/source/observer `120/30/30`, frame
    drops `0`, playback cache rebuilds `0`, render packet samples `17`,
    boundary crossings `70`, projection reuse `302`, C128 hit/miss/hit-ratio
    `24/0/1.0`, C128 steady reuse `266`, C128 fast-path ratio `0.917`, C128
    lookup max about `0.0108ms`, C129 active records `10/10`, C129 deferred
    snap/cache/boundary counts `0/0/0`, boundary-stress tick/publish/CPU
    `60/18/55.7`, SwiftUI publish events `0`, playhead handle/grip desync
    `0.0/0.0`, time widget applied/measured `108.0/100.5`, preview widget
    applied/measured `240.0/227.5`, widget width violations `0/0`, and visual
    snapshots captured. Matrix snap-on/off recorded failures `[]/[]`, render
    packet samples `16/17`, projection reuse `302/300`, C128 hit/miss/hit-ratio
    `24/0/1.0` / `25/0/1.0`, C128 steady reuse `266/264`, C128 fast-path ratio
    `0.917/0.913`, C128 lookup max about `0.0124ms/0.0113ms`, C129 active
    records `10/10` / `10/10`, deferred snap/cache/boundary counts `0/0/0` /
    `0/0/0`, boundary-stress tick/publish/CPU `60/18/56.0` / `60/18/56.2`,
    frame drops `0/0`, playback cache rebuilds `0/0`, and widget width
    violations `0/0`.
  - Current cause hypothesis: dense boundary crossings no longer point to AV
    frame drops, render cache rebuilds, or selected-subtitle SwiftUI publishes.
    C109 proves that batching playback-position anchors helps, C110 proves
    whole-surface boundary videoState invalidation is no longer the owner, C111
    proves active-subtitle root publish is no longer the owner, C112 proves
    boundary tick scheduling / overlay fanout are not the next owner, and
    `01.00.42` proves projection reuse is present and now gated. `01.00.43`
    proves nonessential active-subtitle diagnostic payload detail can be compacted
    while preserving boundary correlation, playhead/widget placement, and dense
    C108/C110/C111 proof. `01.00.44` proves playback-session timeline and
    boundary snapshots remove repeat active-subtitle boundary lookup work from
    the steady playback hot path without regressing playhead/widget placement.
    `01.00.45` proves the playback deferral policy fields and flush paths are
    in place while preserving C128, C108/C110/C111, and playhead/widget guards.
    `01.00.46` proves the boundary-stress gate itself is
    now tight enough to fail regressions above tick/publish/CPU `70/24/65` while
    still passing current connected-iPad snap-on/off dense playback.
    The next reducer should be selected from fresh proof rather than changing
    visible playback behavior.
- Remaining actions:
  1. Keep proving snap on/off separately with dense subtitles before blaming snap.
  2. Keep logs for boundary crossing timestamps, frame/time widget updates,
     dropped-frame/stall samples, cache rebuild count, render packet samples, and
     active-subtitle index changes.
  3. Keep the C108 analyzer gate that correlates each boundary crossing with
     nearby `playback_active_subtitle_synced`, `timeline_render_packet_sample`,
     `playhead_time_widget_placement_sample`, CPU, tick-skip, publish budget,
     and frame-drop samples so a "no dropped frames" run can still fail on
     boundary UI hitch.
  4. Move boundary-time tail/widget placement and diagnostics emission onto
     precomputed/coalesced snapshots so boundary crossing commits one visual
     transaction instead of several hot-path updates.
  5. During playback, update the active subtitle ID needed for visible playback
     highlight but defer heavyweight `selectedSubtitleID` / `editingSubtitleID`
     focus rebuilds until pause, scrub, or explicit edit intent.
  6. Localize boundary invalidation to the previous and next active subtitle
     cells instead of invalidating the whole visible subtitle track.
- Owner files:
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/FrameClockSync.swift`
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadView.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`

### `touch-latency-procreate-class-input-pipeline`

- Symptom: touch response feels slow during editing.
- Remaining actions:
  1. Continue compact per-drag summaries, not per-move log spam.
  2. Add/maintain fields for `touch_down_to_first_preview_ms`,
     `touch_move_to_visual_ms`, `touch_sample_rate_hz`,
     `coalesced_touch_count`, `predicted_touch_count`,
     `gesture_intent_lock_ms`, `model_commit_count_per_drag`,
     `snap_candidate_lookup_ms`, and `render_packet_rebuild_count`.
  3. Apply NLE split: raw input preview owner, command commit owner, snap
     snapshot owner, retained render owner.
  4. Connected iPad proof must cover touch widget, playhead, subtitle boundary
     handles, red slice handle, and global canvas movement with playback running
     and stopped.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

### `cut-boundary-candidates`

- Goal: subtitle boundary resize snaps accurately to stitched-video cut
  boundaries without doing heavy scan work during drag/playback.
- Remaining actions:
  1. If snap jump appears in visual/performance proof, lock drag-session cut
     candidate snapshots.
  2. If playback CPU/GPU contention appears, defer cut scanning under a
     playback-aware scheduler.
- Owner files:
  - `ios/Taption/Core/Release/Media/VideoCutBoundaryBackgroundDetector.swift`
  - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
  - `ios/Taption/Core/Files/*`

## P0. Recognition / Whisper / STT

### `recognition-quality-release-gate`

- Release requirement: on-device Auto Caption / Recognition must be good enough
  to justify a paid upfront app.
- Already proved:
  - Korean warm-start progressive rows appear in about `0.350s` after prepare and
    remain one-line.
  - Start progress is visible immediately; latest connected-iPad menu proof
    `20260628T1142Z-stt-medium-force-delete-progress-scriptfix` reports
    `progress_fraction=0.12`, `progress_visible=true`,
    `progress_surface=bottom_menu`, `progress_accessibility_id=progress.stt_recognition`,
    `tap_to_progress_elapsed_sec=0.0280945`, and
    `whisper_parallel_worker_count=4`.
  - Medium remains runtime-download unavailable, but force-delete clears medium
    aliases with `extra_remaining_file_count=0`.
  - STT generated rows are protected from overwrite when the user edits during
    progressive recognition; raw edited text is not logged, only hashes.
- Remaining actions:
  1. Add accepted Taption-owned English connected-iPad fixture proof.
  2. Prove Korean, English, noisy/low-volume, mixed silence/dialogue, medium, and
     long clips with subtitle count, duration distribution, first visible draft
     latency, total elapsed time, memory, battery, thermal, cancellation latency,
     playback/scrub/edit responsiveness, and one-line rows.
  3. Improve cold-start/prewarm lifecycle wording and keep cold model-prepare
     latency visible instead of hiding it behind warm metrics.
  4. Keep video+subtitle-pair STT tests starting from subtitle editor `[x]` blank
     state while preserving the loaded video.
- Mechanical release gate:
  - `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json` is the fixture matrix for
    Korean/English, noisy/low-volume, mixed silence/dialogue, medium/long clip,
    filter-off quality delta, STT2/VAD, model lifecycle, and release wording
    proof.
  - Run
    `python3 ios/Scripts/analyze_stt_release_quality_matrix.py --matrix docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json --summary ios/Reports/WhisperProgressiveProof/release-quality-matrix-summary.json`.
  - This gate is expected to fail until Taption-owned English proof,
    duration-distribution fields, memory/battery/thermal/cancellation and
    playback/scrub/edit responsiveness fields, STT2 on/off proof, lifecycle
    manifest/checksum/storage proof, and Help/App Review/privacy wording proof
    are attached.
  - New proof logs must include duration distribution
    (`subtitle_duration_*`), start/end resource sampling
    (`peak_memory_mb`, `memory_peak_sample_source`, battery and thermal fields),
    and simulated edit responsiveness (`edit_responsiveness_*`). Current legacy
    proof logs do not contain these fields, so the release matrix should keep
    failing until fresh connected-iPad proof is captured.
  - Do not satisfy cancellation/playback/scrub stutter by writing default zeroes.
    They require real cancellation and playback/scrub stress evidence; until
    then the proof log may only report `not_run` / `not_measured` status fields.
- Owner files:
  - `ios/Taption/Core/Release/Speech/*`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift`
  - `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift`
  - `ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift`
  - `ios/Scripts/analyze_whisper_progressive_proof.py`
  - `ios/Scripts/analyze_stt_release_quality_matrix.py`
  - `ios/Scripts/analyze_beta_device_test.py`
  - `docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json`

### `vad-on-and-fixed-stt2-candidate`

- Release UI contract:
  - VAD appears active/on during automatic Recognition because speech-region
    analysis is automatic in this path.
  - STT2 is one fixed secondary Whisper candidate with `Use STT2` on/off, not a
    public model picker.
- Current runtime truth:
  - current shipped runtime is still `single_whisperkit_progressive`.
  - STT2/VAD runtime fields must log `not_run` until a real second runtime path
    is benchmarked and enabled.
  - fixed STT2 candidate metadata is
    `openai/whisper-large-v3-turbo` source family with current CoreML variant
    `openai_whisper-large-v3-v20240930_626MB`; license metadata is MIT-checked
    but final release still needs privacy/App Review/legal copy review.
- Remaining actions:
  1. Benchmark fixed STT2 candidate on connected iPad for quality, memory,
     thermal, battery, latency, cancellation, and user-edit protection.
  2. Prove STT2 off path is identical to single-model Recognition.
  3. If playback/editing stutters, STT2 must pause/skip/fail soft before STT1 or
     editor UI degrades.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep `stt2_off_matches_single_progressive`
    and `stt2_on_resource_and_soft_fail` failing until real connected-iPad
    evidence paths are attached.

### `recognition-model-lifecycle-hardening`

- Remaining actions:
  1. Add checksum and manifest proof before enabling Medium or Large public
     runtime download.
  2. Add rollback, partial-download repair, disk cleanup, and storage-pressure
     behavior before public release.
  3. Help/App Review notes must state downloaded models are local ML resources,
     not executable code.
- Medium unavailable improvement plan:
  1. Keep Medium unavailable until a Taption-controlled manifest entry,
     directory checksum, expected byte count, and accepted download proof are
     present for `medium_multilingual`.
  2. Do not enable Medium by only flipping `isRuntimeDownloadSupported`; the
     runtime gate must require manifest/checksum/download proof and reject
     stale or partial local cache folders.
  3. Improve the menu rejection copy/log fields so owner diagnostics can
     distinguish `runtime_download_supported=false` from
     `medium_manifest_missing`, `medium_manifest_entry_invalid`, and
     `medium_download_proof_missing`.
  4. Add focused tests and connected-iPad proof for Medium download rejection,
     manifest-accepted enablement, partial-download cleanup, storage-pressure
     rollback, and post-delete `extra_remaining_file_count=0`.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep
    `model_lifecycle_manifest_checksum_storage` and
    `release_wording_local_ml_resource` failing until manifest/checksum/storage
    proof and Help/App Review/privacy wording proof are attached.

### `recognition-backend-alternatives-benchmark`

- WhisperKit remains the primary path.
- Candidate backends can become release candidates only if they match or beat
  WhisperKit on Korean/English quality, speed, memory, battery, storage, privacy,
  App Review risk, timestamp support, and Taption subtitle packaging.
- Candidate families:
  - Apple SpeechAnalyzer / SpeechTranscriber
  - Apple SFSpeechRecognizer on-device
  - whisper.cpp
  - sherpa-onnx / sherpa-ncnn
  - Vosk
  - Speech Swift / Soniqo
  - Picovoice Leopard/Cheetah

## P0. UI / Editor Interaction

### `video-player-l-handle-topmost-touch-target`

- Requirement: the video player's `ㄴ` handle must have a frontmost touch area
  covering the full `ㄴ` shape in normal and edit mode.
- Current status:
  - model-level connected-iPad proof covers normal/edit hit target, 96x96 edit
    target, topmost z-index, and no-steal checks.
  - normal-mode actual XCUI coordinate drag/no-steal proof passes.
  - simulator edit-mode actual coordinate proof passes.
- Remaining action:
  - connected-iPad edit-mode literal coordinate proof for
    `handle.video.bottom_left_resize`; current iPad attempts still fail before
    test body with automation-mode timeout.
- Owner files:
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UX/Common/EditorWidgetLayout.swift`

### `subtitle-video-close-x-red-dim-affordance`

- Requirement: for the subtitle and video `X` close indicators, draw a red
  50% dimmed fill behind the `X` marker so the close/destructive affordance is
  visible without changing the close behavior.
- Visual contract:
  - apply the red dim only behind the `X` indicator, not across the full video or
    subtitle surface.
  - keep the existing hit target, z-order, focus behavior, and close action.
  - preserve unrelated editor behavior outside this owner-requested visual
    treatment.
- Remaining actions:
  1. Identify the shared subtitle/video close indicator owner and apply a single
     consistent red 50% dim background style where possible.
  2. Verify loaded-video and loaded-subtitle states in iPad landscape and portrait
     so the red dim does not cover readable subtitle text, video content, or
     nearby handles.
  3. Add focused UI/snapshot proof for both indicators before closing the item.
- Owner files:
  - `ios/Taption/UI/Release/EditorCanvasView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UI/Common/SharedEditorHomeViews.swift`
  - `ios/Taption/test/BetaDeviceTestRunner.swift`

### `edit-mode-stabilization-watchlist`

- Remaining actions:
  1. When owner reports keyboard/popup/playback/focus regression, inspect newest
     iPad automation/input/iCloud logs first.
  2. Preserve subtitle-editor edit focus contract unless owner changes it.
  3. Keep overwrite/merge/delete popup commit path from dropping edit focus.
  4. Verify the video information popup close path does not steal or drop
     subtitle-editor edit focus.

## P0. Real-Device Automatic Validation

### `changed-feature-auto-validation`

- Requirement: when a feature is modified or added, connected iPad proof should
  automatically select and run the relevant validation plan when a device is
  connected.
- Current status:
  - changed-feature runner exists and can select `basic_features`,
    `editor_workflow`, `speech_recognition`, `stt_menu_actions`, `nle_playback`,
    and `device_regression`.
  - silence-segment basic/full proof has passed on connected iPad.
- Remaining actions:
  1. Keep mapping every new owner file to one or more validation plans.
  2. For UI placement/visual bugs, add model assertion plus screenshot/visual
     snapshot proof; do not accept state-only success.
  3. Run `basic` before `full` unless owner explicitly requests a different gate.
- Command pattern:
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh basic`
  - `cd ios && DEVICE_ID=<iPad-id> Scripts/run_real_device_validation.sh full`

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Next release requires `cd ios && Scripts/validate_version.sh`.

### `subtitle-video-export-includes-source-audio`

- Include original video audio when exporting subtitle video.
- Prove audio-track preservation, no-audio fallback, sync drift, file size, codec
  logs, and export path behavior.

### `beta-basic-features-cut-boundary-sampling-truth`

- Separate simulator `background_cut_detection` sample-count failures from app
  logic failures.
- Keep final status from hiding failed assertions.

### `first-release-feature-gating`

- Hidden/disabled/upsell surface proof.
- Help/App Store/popup wording conflict check.
- Debug/Beta-only automation, diagnostics, model management, and test harness
  entries stay out of App Store release behavior.
- Modernize TestFlight/internal-channel detection away from deprecated
  `Bundle.main.appStoreReceiptURL`.

## P2. Post-Release Roadmap

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof

### `high-tier-stt1-stt2-vad-ensemble`

- Keep single-model Recognition as default.
- Optional high-tier ensemble is hidden/internal until connected-device
  memory/thermal/performance proof passes.

### `external-ai-subtitle-review`

- First path: beta-only manual SRT AI review round trip.
- Future path: structured OpenAI/Gemini/Claude provider mode only after privacy,
  cost, provider-key, rollback, and UI review.
- Never send source media by default; subtitle text leaves device only after
  explicit user action and disclosure.

### `desktop-to-mobile-recognition-profile-bridge`

- Import only schema-valid, checksum-valid, source-versioned Taption recognition
  profile packs.
- Use static policies, not desktop LLM/LoRA runtime.

### `rnnoise-audio-noise-reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
