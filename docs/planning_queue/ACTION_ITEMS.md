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
- latest local checkpoint: `01.00.51 (108)`
- latest TestFlight result: build `108`, `VALID` / `INTERNAL_ONLY`, delivery UUID
  `ff2ad44f-c769-4ad9-b472-92711c844b2d`
- latest connected-iPad NLE playback proof is
  `ios/Reports/NLEValidationMatrix/current-head-final-nle-playback-proof-20260702T124801Z/`
  plus strict real-device proof gate
  `current-head-final-nle-real-device-proof-20260702T124801Z-cpu66`.
  Latest connected-iPad visual proof is
  `ios/Reports/BetaDeviceTest/current-head-av1-audit-visual-proof-20260702T131309Z/`;
  it predates the `01.00.51 (108)` version bump, so release upload proof remains
  delivery proof and not current-head manual visual proof.
- latest release tag: `v01.00.19`
- current product direction: paid-upfront first public release, no ads in the
  public paid product, on-device Recognition included as a paid value pillar.
- current implementation priority: playback/NLE speed, visible UI breakage
  guards, Recognition quality/lifecycle proof, paid-release cleanup.
- 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1
  detection -> HEVC compatibility transcode -> native AVPlayer editing이다.

## Live Action Item Order

- remaining live action item count: `8`
- current active order: `2 / 8`
- current active item: `touch-latency-procreate-class-input-pipeline`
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
- latest active-item proof: `C131 selected-subtitle publish deferral and widget
  stale-width proof guard` passed connected-iPad NLE-only snap-on/off matrix at
  `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`.
  Required failures were `0`, snap-on/off recorded failures `[]/[]`,
  display/source/observer `120/30/30`, frame drops `0/0`, playback cache
  rebuilds `0/0`, render packet samples `16/16`, boundary crossings `70/70`,
  active-subtitle projection reuse `302/301`, dense active-syncs per boundary
  `1.0/1.0`, deferred selected-subtitle changes `69/69`, selected-subtitle
  publishes `1/1`, C128 hit ratio `1.0/1.0`, C128 fast-path ratio
  `0.915/0.914`, boundary-stress tick/publish/CPU `62/18/58.3` /
  `59/18/56.5`, SwiftUI publish events `0/0`, playhead/widget desync `0.0/0.0`,
  and stale measured-width analyzer failures `0/0`.
- order:
  1. `complete-nle-100-percent-playback-optimization`
  2. `touch-latency-procreate-class-input-pipeline`
  3. `recognition-model-lifecycle-hardening`
  4. `video-player-l-handle-topmost-touch-target`
  5. `app-store-closeout`
  6. `ipad-portrait-refinement-and-iphone-support`
  7. `high-tier-stt1-stt2-vad-ensemble`
  8. `rnnoise-audio-noise-reduction`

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
- Current completion-audit status:
  - `2026-07-02`: latest C131 snap-on/off NLE playback proof at
    `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`
    passed required matrix commands. Snap-on/off summaries show
    display/source/observer `120/30/30`, frame drops `0/0`,
    boundary crossings `70/70`, CPU p95 `58.3/56.5`, and codec route records
    present.
  - `2026-07-02`: `audit_nle_goal_completion.py` was updated to recognize the
    current C128/C131 playback hot path, where
    `syncPlaybackActiveSubtitleIfNeeded` resolves active subtitles through
    `playbackActiveSubtitleProjection(... fallbackIndex: selectionIndex)` and
    `PlaybackSubtitleSync.activeSubtitleProjection(in: fallbackIndex, ...)`
    instead of the older direct `activeSubtitleID` call. Focused auditor tests
    pass, and `active_subtitle_lookup.status` is now `proved`.
  - Overall NLE completion audit remains `partial`, not complete. Remaining
    proof blockers include stale/full non-device manifest scope, visual proof
    refs whose screenshots no longer exist, current dirty proof-relevant files,
    and current connected-device proof requirements that must stay separate from
    touch/L-handle Automation Mode blockers.
  - `2026-07-02`: `audit_nle_goal_completion.py --summary-only` now prints a
    compact completion status with counts, active-subtitle lookup status,
    visual/device proof status, open criterion IDs, first blocker, and blocker
    counts. This keeps the full JSON audit available while making the remaining
    NLE blockers reviewable without flooding logs. Current summary remains
    `partial` with counts `proved=4`, `partial=8`, `unproved=3`, and
    `active_subtitle_lookup=proved`.
  - `2026-07-02`: the same summary now scopes current dirty proof-relevant work
    by owner lane instead of emitting only a flat stale-proof blocker. Current
    local summary reports `dirty_relevant_changes` with `60` dirty
    proof-relevant files bucketed as NLE playback/touch/editor `22`,
    validation infra `13`, release/App Store/help/monetization `9`, media/
    waveform/export `6`, Recognition/STT `5`, project config `2`, and other
    proof-relevant `3`. This is not completion proof; it makes the next NLE proof
    refresh/commit split explicit before recapturing connected-device visual
    evidence.
  - `2026-07-02`: after the `01.00.47 (103)` release commits, connected-iPad
    install/launch precondition was refreshed on device
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`. `install_connected_device.sh`
    rebuilt the current HEAD, installed, and launched `com.taption.app`. The
    generated `ios/Reports/Logs/device-build.log.json` is the authoritative
    SHA-match proof for the latest run. `audit_nle_device_launch_precondition.py
    --require-launched` now reports `status=proved`,
    `build_git_sha_matches_head=true`, `install_succeeded=true`, and
    `launch_status=launched`. NLE completion audit still remains `partial`
    because fresh playback/visual proof and stale non-device manifest scope are
    separate gates.
  - `2026-07-02`: post-release NLE proof runners no longer pin stale
    `01.00.46 (102)` analyzer expectations. `run_changed_feature_device_validation.py`,
    `run_nle_text_visible_playback_probe.sh`, and
    `run_nle_validation_matrix.sh` now derive expected version/build from
    `ios/taption.xcodeproj/project.pbxproj`, while keeping env overrides for
    targeted reproductions. Focused tests cover changed-feature dry-run,
    text-visible dry-run, and matrix skipped/active command manifests.
  - `2026-07-02`: current-head NLE snap-on/off real-device playback proof can
    now be promoted into the goal-completion audit correctly. The audit no
    longer treats `Real-device proof gate status=proved` as a missing blocker,
    and it marks the real-device runtime metric criteria proved only when the
    selected manifest is `status=proved`, `is_real_device_proof=true`,
    `final_gate=true`, SHA-matched, version/build-pinned, and the connected
    device install/launch precondition is proved. This keeps runtime metric
    proof separate from still-open visual proof and stale full non-device
    manifest scope.
  - `2026-07-02`: connected-iPad `device_regression` visual proof was refreshed
    at current HEAD in
    `ios/Reports/BetaDeviceTest/current-head-av1-audit-visual-proof-20260702T131309Z/`.
    The run completed with failures `[]`, assertion failures `0`, workflow
    failures `0`, visual snapshot failures `0`, and visual snapshot count `10`.
    `build_nle_real_device_visual_evidence.py` rebound the screenshot/analysis
    manifest to `docs/validation_evidence/nle_real_device_visual_proof.json`.
    `audit_nle_real_device_visual_proof.py --require-pass` now reports
    `status=proved` for `segment_fill_border`, `playhead_tail`,
    `resize_dashed_preview`, `move_guide`, `arrow_diamond_handles`, and
    `keyboard_focus_edit_mode`. The NLE completion summary improved to
    `proved=12`, `partial=3`, `unproved=0`.
  - `2026-07-02`: the AV1 wording-current-path audit quirk is closed. The NLE
    completion audit now calls `audit_av1_current_path.py` directly instead of
    looking for an obsolete `compatibility output` phrase, so
    `av1-wording-current-path` is proved only when the current AV1 path audit
    passes. Focused tests cover the criterion and the AV1 current-path audit.
    Remaining NLE completion partial criteria are connected-iPad keyboard/focus
    proof and representative AV1 route thermal/performance/cancel/retry proof.
  - Validation passed:
    `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py ios/Scripts/test_run_nle_text_visible_playback_probe.py ios/Scripts/test_run_nle_validation_matrix.py`,
    `python3 -m unittest ios/Scripts/test_audit_av1_current_path.py ios/Scripts/test_audit_nle_goal_completion.py`,
    `python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --summary-only`,
    `python3 ios/Scripts/audit_nle_real_device_visual_proof.py --repo-root . --require-pass`,
    and `git diff --check`.
- Next implementation slices:
  1. Do not reopen active-subtitle index lookup as a reducer unless
     `active_subtitle_lookup.status` regresses. The current audit proves that
     hot path.
  2. Keep the refreshed current-HEAD visual proof separate from touch/L-handle
     physical XCUITest proof. The current visual gate is closed, but keyboard
     flow proof still needs a connected-iPad focus-specific run.
  3. Keep C114 body tap preservation, C116 raster-cache gates, C117 boundary-
     publish/compositor gates, C118 high-zoom render-clock gates, C119 static
     text surface gates, C120 viewport-overdraw gates, C121 viewport layer
     clipping gates, and C131 selected-subtitle publish deferral gates enabled
     while reducing the next measured owner.
- Owner files:
  - `ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
  - `ios/Taption/UI/Release/TimelinePlayheadOverlayComponents.swift`
  - `ios/Taption/UI/Release/VideoPlayerPanelView.swift`
  - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
  - `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
  - `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
  - `ios/Scripts/analyze_device_timeline_log.py`

#### Boundary playback hitch closeout evidence

- Status: closed as a standalone live item on `2026-07-02` and moved to
  `docs/planning_queue/complete_action_item.md`. Keep the C108-C131 proof notes
  below only as regression context for
  `complete-nle-100-percent-playback-optimization`.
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
  - `2026-07-02` C131 selected-subtitle publish deferral and widget stale-width
    proof guard passed connected-iPad NLE-only snap-on/off matrix at
    `ios/Reports/NLEValidationMatrix/c131-selected-publish-deferral-nle-20260702T002703Z/`.
    Playback now keeps active-subtitle visual highlight immediate while deferring
    heavyweight `selectedSubtitleID` publish during active playback until stop,
    scrub, or explicit edit intent. The playhead/subtitle preview widget
    placement proof now ignores one-frame stale placement samples while SwiftUI
    is still expanding to the newly measured intrinsic width, instead of logging
    false applied-below-measured failures. Matrix snap-on/off recorded required
    failures `0`, failures `[]/[]`, display/source/observer `120/30/30`, frame
    drops `0/0`, playback cache rebuilds `0/0`, render packet samples `16/16`,
    boundary crossings `70/70`, active-subtitle projection reuse `302/301`,
    deferred selected-subtitle changes `69/69`, selected-subtitle publishes
    `1/1`, boundary-stress tick/publish/CPU `62/18/58.3` / `59/18/56.5`,
    stale measured-width analyzer failures `0/0`, and playhead handle/grip
    desync `0.0/0.0`.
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
    still passing current connected-iPad snap-on/off dense playback. C131 proves
    selected-subtitle focus publish is no longer on every active playback
    boundary while active highlight remains immediate.
    The next reducer should be selected from fresh proof rather than changing
    visible playback behavior.
- Open guard actions:
  1. Keep proving snap on/off separately with dense subtitles before blaming snap.
  2. Keep logs for boundary crossing timestamps, frame/time widget updates,
     dropped-frame/stall samples, cache rebuild count, render packet samples, and
     active-subtitle index changes.
  3. Keep the C108 analyzer gate that correlates each boundary crossing with
     nearby `playback_active_subtitle_synced`, `timeline_render_packet_sample`,
     `playhead_time_widget_placement_sample`, CPU, tick-skip, publish budget,
     and frame-drop samples so a "no dropped frames" run can still fail on
     boundary UI hitch.
- Closed implementation sub-actions:
  - C128/C131 moved boundary-time tail/widget placement diagnostics onto
    coalesced/snapshot-safe proof paths and removed stale measured-width proof
    false positives.
  - C131 defers heavyweight `selectedSubtitleID` focus publish during active
    playback while preserving immediate active-subtitle highlight.
  - C110/C114 keep boundary visual invalidation localized to the previous/next
    active cells and the reduced dense subtitle primitives instead of full track
    invalidation.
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
- Current status:
  - Compact touch latency and drag summary fields already exist in the touch
    surface/analyzer path: `touch_down_to_first_preview_ms`,
    `touch_move_to_visual_ms`, `touch_sample_rate_hz`,
    `coalesced_touch_count`, `predicted_touch_count`,
    `gesture_intent_lock_ms`, `model_commit_count_per_drag`,
    `snap_candidate_lookup_ms`, and `render_packet_rebuild_count`.
  - `2026-07-02` connected-iPad touch proof attempt
    `ios/Reports/BetaDeviceTest/c132-touch-latency-xcui-20260702T003118Z/`
    built and installed, but XCUITest failed before the test body with
    `Timed out while enabling automation mode`. The copied app-container logs
    were not valid touch proof: analyzer failures included missing touch latency,
    drag summary, timeline visible follow, XCUITest text edit/change, edit
    L-handle, and keyboard-preserving drag evidence; touch drag summary count was
    `0`.
  - `/usr/bin/automationmodetool status` reported `Automation Mode is disabled`
    while the iPad was paired, available, and unlocked. Do not count this attempt
    as behavior proof until Automation Mode is actually enabled and the XCUITest
    body runs.
  - `2026-07-02` local C132 touch hot-path implementation landed:
    single-finger gesture arbitration and double-tap/tap-candidate checks now use
    squared-distance comparisons instead of repeated `hypot`/sqrt calls;
    single-touch point publishing bypasses map/sort; and the default 8-step
    focus-settle animation uses a precomputed eased-progress table instead of
    per-step `pow`.
  - `InteractionDiagnosticsLogger` now moves threshold/`flush: true` JSON/file
    writes onto a serial background writer while explicit `flush()` drains the
    queue for diagnostics packaging and backgrounding. This preserves call-time
    sequence/timestamp ordering without doing touch/editor file I/O on the caller
    hot path.
  - Trackpad global-canvas pan now separates raw viewport preview from command
    notification: `viewportState.centerOnFrame` still updates immediately for
    each accepted target frame, while selection/seek command callbacks skip
    duplicate and one-frame unfinished jitter and always fire on finish. This is
    the first narrow NLE split step for raw input preview owner vs command commit
    owner.
  - Local proof for the C132 local slices passed `git diff --check`, generic iOS
    build, focused `TimelineTrackpadGesturePolicyTests` /
    `TimelineTrackpadCompletionPolicyTests`, and focused
    `AutomationLoggerTests`.
  - A later focused `TimelineTrackpadGesturePolicyTests` rerun for the command
    notification policy was blocked before test body by simulator
    `RequestDenied/Busy`; generic iOS build still passed after the patch.
  - `2026-07-02`: compact touch drag summary analyzer gates were re-run with
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag_summary`.
    They passed and still reject missing/stale/session-mismatched summaries while
    requiring the detailed latency/sample/coalesced/predicted/commit/snap/render
    fields.
  - `2026-07-02`: focused Swift policy rerun for
    `TimelineTrackpadGesturePolicyTests` and `TimelineTrackpadCompletionPolicyTests`
    was attempted again after the simulator recovered for AppStore copy tests,
    but failed before the test body with simulator `RequestDenied/Busy`
    preflight. Do not count that as behavior proof.
  - `2026-07-02`: boundary-drag snap candidate lookup now has a session owner.
    The first boundary drag update builds a `SubtitleBoundarySnapCandidateCache`
    snapshot; subsequent preview updates and release reuse that snapshot instead
    of rebuilding candidates from current cut/speech/playhead inputs. Boundary
    adjustment summaries now report `snap_candidate_cache_build_count`,
    `snap_candidate_cache_reuse_count`, candidate counts, and
    `snap_candidate_cache_owner=boundary_drag_session`.
  - Local proof for the snap snapshot owner slice passed focused
    `SubtitleFrameTrackGestureManagerTests/boundaryDragReusesSessionSnapCandidateCacheAcrossPreviewAndRelease`,
    focused analyzer `boundary_recomputation_summary` tests,
    `git diff --check`, and generic iOS build.
  - `2026-07-02`: retained render proof plumbing now intersects current-session
    `timeline_render_packet_sample` records with compact touch-drag summary
    windows. The analyzer reports touch-drag-window render packet sample count,
    retained render state counts, cache hit/miss counts, and stability-key unique
    count; `--require-touch-drag-retained-render-packet-evidence` fails unless
    a touch drag window overlaps retained render packet cache-hit evidence.
  - Local proof for the retained-render proof plumbing passed
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag`.
  - `2026-07-02` retry
    `ios/Reports/BetaDeviceTest/c132-touch-latency-retained-render-20260702T015247Z/`
    built for testing and installed on the connected iPad, but the XCUITest
    runner again failed before the test body with `Timed out while enabling
    automation mode`. `/usr/bin/automationmodetool status` still reports
    `Automation Mode is disabled` even though the host does not require user
    authentication, and `/usr/bin/automationmodetool enable-automationmode`
    returned status `0` without changing that state. Copied automation logs were
    stale from `2026-07-02 09:28:11`, and strict analysis with
    `--require-touch-drag-retained-render-packet-evidence` failed with missing
    touch latency, drag summary, retained render packet, timeline visible follow,
    XCUITest text edit/change, keyboard-preserving drag, and L-handle evidence.
    Do not count this retry as behavior proof.
  - `2026-07-02`: current host recheck still reports
    `Automation Mode is disabled` and `This device DOES NOT REQUIRE user
    authentication to enable Automation Mode`; `/usr/bin/automationmodetool
    enable-automationmode` returned `rc=0` but immediately reported the same
    disabled state. The connected-iPad XCUITest touch proof remains blocked
    before the test body.
  - `2026-07-02`: touch-drag retained-render analyzer proof infrastructure no
    longer depends on a fixed wall-clock timestamp in its unit fixture. The
    focused test now uses a fresh UTC start time, so `--require-fresh` keeps
    rejecting stale real logs without making the unit proof expire during the
    same workday. Validation passed:
    `python3 -m unittest ios/Scripts/test_analyze_device_timeline_log.py -k touch_drag`,
    `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`,
    and `git diff --check`.
  - `2026-07-02`: physical-device touch XCUITest wrappers now fail fast before
    build/test work when host Automation Mode is disabled, and write
    `host-automation-mode.log`, `host-automation-mode-preflight.json`, and
    `host-automation-mode-preflight-analysis.json` so this state is classified
    as a test-body preflight blocker rather than failed touch behavior. The
    touch-keyboard and multitouch wrapper scripts now preserve this exit status
    instead of continuing into missing automation-log analysis. Current host
    audit still reports `automation_mode_disabled=true`,
    `authentication_bypass_enabled=true`, and failure
    `host_automation_mode_disabled`. Validation passed:
    `python3 -m unittest ios/Scripts/test_audit_xcui_automation_mode_preflight.py`,
    focused changed-feature routing tests for touch XCUITest wrapper mapping,
    `bash -n ios/Scripts/run_stt_prewarm_touch_overlap_xcui_device_test.sh ios/Scripts/run_touch_keyboard_xcui_device_test.sh ios/Scripts/run_multitouch_xcui_device_test.sh`,
    changed-feature dry-run with `unmapped_files=[]` and `selected_plans=[]`,
    a guarded runtime preflight smoke returning `rc=4` before build/test while
    writing `host-automation-mode-preflight-analysis.json`,
    and current-status audit intentionally exited `1` with
    `host_automation_mode_disabled`.
  - `2026-07-02`: current host recheck after `01.00.51 (107)` still cannot run
    the physical touch proof. `/usr/bin/automationmodetool enable-automationmode`
    returned `enable_rc=0`, but the immediate status remained
    `Automation Mode is disabled` with `This device DOES NOT REQUIRE user
    authentication to enable Automation Mode`. The connected iPad and iPhone are
    paired/available, so this remains an XCUITest Automation Mode preflight
    blocker rather than touch behavior failure.
- Remaining actions:
  1. Run connected-iPad proof with
     `--require-touch-drag-retained-render-packet-evidence` once Automation Mode
     reports enabled and allows the XCUITest body to execute; local analyzer and
     preflight plumbing are ready, but actual device behavior proof is still open.
  2. Connected iPad proof must cover touch widget, playhead, subtitle boundary
     handles, red slice handle, and global canvas movement with playback running
     and stopped.
- Owner files:
  - `ios/Taption/UI/Release/TimelineTrackpadView.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadGesturePolicy.swift`
  - `ios/Taption/UX/Release/TimelineTrackpadCompletionPolicy.swift`
  - `ios/Taption/UX/Release/TimelineViewportState.swift`

## P0. Recognition / Whisper / STT

### `recognition-model-lifecycle-hardening`

- Current implementation status:
  - Model install hydrate now requires the full expected WhisperKit/CoreML
    artifact set instead of accepting a `MelSpectrogram.mlmodelc`-only partial
    folder.
  - Recognition start reuses complete local cache directories and rehydrates
    menu install state after both `recognition_existing_url` and
    `recognition_download_completed`, preventing a complete downloaded model from
    appearing as needing another download on next launch.
  - Mel-only partial folders are rejected in focused tests so Medium/Large cannot
    fall into a half-installed state solely because a partial directory exists.
  - `2026-07-02`: hydrate now verifies the saved install-info checksum against
    the current model artifact checksum while excluding Taption's own
    `taption-model-install.json` metadata file from the digest. A complete model
    with mismatched saved checksum is restored by rewriting install-info to the
    current artifact digest, and logs `checksum_mismatch_model_count` /
    `checksum_mismatch_repaired_model_count` for owner diagnosis.
  - Local proof passed focused
    `ContentViewModelTests/whisperMenuHydrateRejectsInstallInfoChecksumMismatch`,
    `git diff --check`, and generic iOS build.
  - `2026-07-02`: Medium runtime download is now disabled again until manifest
    proof is accepted. Download attempts are rejected before starting a network
    task, with `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`, and
    `runtime_download_supported=false`, while already-installed complete Medium
    artifacts remain usable and deletable.
    Medium remains runtime-download unavailable until manifest/checksum/byte-count
    proof is accepted.
  - Focused Medium gate tests were attempted, but the simulator runner failed
    before test bodies with `RequestDenied/Busy`. `git diff --check` and generic
    iOS build passed after the Medium gate patch.
  - `2026-07-02`: Help Privacy Policy and App Review notes now state that
    downloaded Auto Caption model resources are local ML resource files stored in
    the app container, are not executable code, and can be removed from the Auto
    Caption menu.
  - Focused Help/App Store copy tests were attempted, but the simulator runner
    failed before test bodies with `RequestDenied/Busy`. `git diff --check` and
    generic iOS build passed after the copy patch.
  - `2026-07-02`: STT release-quality matrix now attaches Help/App Review
    wording evidence to `release_wording_local_ml_resource`, so that gate passes
    instead of failing with missing evidence. The analyzer unit tests cover
    required evidence gates with expected text tokens.
  - `2026-07-02`: `model_lifecycle_manifest_checksum_storage` now points at
    structured partial evidence
    `docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json`.
    The analyzer validates JSON fields, so the gate fails only on the exact
    remaining false proof fields instead of broad narrative text.
  - `2026-07-02`: Taption-controlled Medium manifest acceptance now has a focused
    code proof. `WhisperRecognitionModelChecksum.byteCount(...)` computes local
    artifact byte count beside the directory checksum, and
    `WhisperRecognitionSkeletonTests/modelExpansionGateAcceptsTaptionManifestOnlyWhenChecksumAndByteCountMatch`
    verifies that Medium manifest/download proof is accepted only when Taption
    issuer, checksum, byte count, non-executable download metadata, and resolved
    local path match. A byte-count mismatch remains blocked as
    `medium_download_proof_missing`.
  - `2026-07-02`: incomplete expected model directories are repaired during
    hydrate by removing the partial folder instead of leaving the model in a
    half-installed state. Focused partial/mel-only hydrate tests passed on an
    iOS 26.4 iPad simulator target and require directory removal plus
    `partial_repaired_model_count` diagnostics.
  - `2026-07-02`: checksum-mismatch complete directories are no longer left in a
    half-installed cache state or deleted as if they were partial artifacts.
    Hydrate rewrites install-info to the current artifact digest, keeps the
    complete model installed, and logs `checksum_mismatch_repaired_model_count`
    / IDs; download/prepare/recognition completion now refresh install-info
    checksum using the same directory digest that hydrate verifies. Connected
    iPad proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-repairmismatch-small-20260702T075500Z/`
    restored Small after app relaunch with `status=ok`,
    `installed_after_hydrate=true`, `post_relaunch_download_started_count=0`,
    and `checksum_mismatch_repaired_model_ids=small_multilingual`.
    The same full lifecycle run still fails overall because Medium and Large are
    not installed in that device state.
  - `2026-07-02`: model artifact checksum refresh no longer hashes the full model
    directory on the MainActor during download/prepare/recognition completion.
    Connected-iPad Small prewarm proof improved from heartbeat p95/max
    `130.8/269.6ms` in
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-repairmismatch-20260702T074500Z/`
    to `21.1/25.9ms` with failures `[]` in
    `ios/Reports/BetaDeviceTest/stt-installed-small-prewarm-bgchecksum-20260702T081500Z/`.
    A follow-up relaunch proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bgchecksum-small-20260702T082500Z/`
    kept Small in `stt_model_lifecycle_post_relaunch_ok_model_ids` with
    `post_relaunch_download_started_count=0`; Medium/Large remain open because
    they were not installed.
  - `2026-07-02`: the Download button's local-cache skip path now writes
    `taption-model-install.json` with the actual artifact digest instead of an
    empty/stale checksum, so a complete local model folder is not turned into a
    future relaunch mismatch just because the user pressed Download again.
  - `2026-07-02`: model download failure now performs rollback cleanup before
    logging failure. Partial model cleanup carries a `reason` field, and focused
    tests cover `storage_pressure`, `download_failed`, and `cancelled` cleanup
    reasons so failed/cancelled downloads do not leave half-installed model
    folders for the next launch.
  - `2026-07-02`: model hydrate/download canonicalization now treats complete
    HuggingFace cache downloads under
    `Documents/WhisperModels/Menu/models/<repo>/.cache/huggingface/download/<variant>`
    as restore candidates and migrates them into the user-visible canonical
    `Documents/WhisperModels/Menu/models/<repo>/<variant>` folder before writing
    `taption-model-install.json`. This addresses the likely relaunch-redownload
    cause where the active session remembered `record.localURL` from the runtime
    cache path, but the next launch only scanned canonical/legacy locations.
    Focused test
    `ContentViewModelTests/whisperMenuHydratesHuggingFaceDownloadCacheIntoUserVisibleDocumentsFolder`
    passed on `CodexIPad` iOS `26.5` together with focused Medium lifecycle
    tests for manifest-blocked download, already-installed Medium usability,
    and Medium delete cleanup.
  - `2026-07-02`: connected-iPad relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-relaunch-missing-models-20260702T034338Z/`
    now exists and intentionally fails with missing Small/Medium/Large after
    hydrate and `post_relaunch_download_started_count=0`; therefore the release
    matrix device field remains false until clean installs are present and the
    same plan passes.
  - `2026-07-02`: fresh connected-iPad relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-relaunch-current-20260702T065925Z/`
    ran against the currently opened iPad video and downloaded nothing during the
    plan. Small restored after hydrate with `installed_after_hydrate=true`,
    `model_directory_complete=true`, `install_info_checksum_present=true`,
    version info `openai_whisper-small`, and `post_relaunch_download_started_count=0`.
    The overall lifecycle gate still correctly fails because Medium is blocked
    by `medium_manifest_missing` and Large is missing with
    `large_requires_small_pipeline_proof`, so only `small_multilingual` appears
    in `stt_model_lifecycle_post_relaunch_ok_model_ids`.
  - `2026-07-02`: `run_stt_model_lifecycle_relaunch_beta_plan.sh` now defaults
    to `USE_CURRENT_IPAD_VIDEO=1`, so this no-download relaunch proof no longer
    fails before app launch when the old `/tmp/taption-heydealer-first180s.mp4`
    fixture is absent.
  - `2026-07-02`: Large was installed and then verified on the connected iPad by
    `ios/Reports/BetaDeviceTest/stt-large-current-ipad-video-bg-lane-20260702T070800Z/`.
    A follow-up relaunch-only proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-bg-lane-large-20260702T071001Z/`
    restored both `small_multilingual` and `large_multilingual` after hydrate
    with `post_relaunch_download_started_count=0`,
    `install_info_checksum_present=true`, complete model directories, and
    version info for both models. The full lifecycle gate remains intentionally
    red only because `medium_multilingual` is still unavailable with
    `medium_manifest_missing`.
  - `2026-07-02`: Medium manifest-gate rejection now has a dedicated analyzer
    gate and connected-iPad proof that does not delete or overwrite installed
    Small/Large models. `run_stt_medium_manifest_gate_beta_plan.sh` runs the
    current iPad video with `WHISPER_MODEL_ID=medium_multilingual` and requires
    `--require-medium-manifest-download-rejection`. Final proof
    `ios/Reports/BetaDeviceTest/stt-medium-manifest-gate-final-20260702T071907Z/`
    passed the analyzer with `medium_manifest_download_rejection_record_count=1`,
    `runtime_download_supported=false`, `model_gate_reason=medium_manifest_missing`,
    `manifest_gate_reason=medium_manifest_missing`, `phase=failed`, and
    `download_task_present=false`. Follow-up relaunch proof
    `ios/Reports/BetaDeviceTest/stt-model-lifecycle-after-medium-gate-20260702T071930Z/`
    confirmed Small and Large still hydrate after this proof and no model
    download event occurred.
  - Local proof passed
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    and focused `ContentViewModelTests` for HuggingFace cache canonicalization,
    Medium manifest-blocked download, installed Medium usability logging, and
    Medium delete cleanup.
    The full release matrix still exits nonzero as expected, but
    `medium_model_unavailable_until_manifest` and
    `release_wording_local_ml_resource` pass and lifecycle failures are now
    field-specific.
  - `2026-07-02`: latest STT release matrix rerun still has 7/7 proof cases
    passing and 5/6 evidence gates passing. The only failing gate is
    `model_lifecycle_manifest_checksum_storage` with
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    Structured evidence already records Small and Large connected-iPad
    no-redownload proof as true; Medium remains the intentionally missing model
    because `medium_manifest_missing` must stay fail-closed until a
    manifest-accepted install exists.
  - `2026-07-02`: Medium evidence wording was tightened so local Taption manifest
    acceptance code proof is not confused with real connected-iPad
    manifest-accepted download proof. The release matrix now expects
    `manifest.local_manifest_acceptance_code_proof_present=true` and separately
    requires
    `manifest.connected_ipad_manifest_accepted_download_proof_present=true`.
    Current analysis keeps the same 7/7 proof cases and 5/6 evidence gates, but
    the failing lifecycle gate is now narrowed to
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false` and
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    Validation passed
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`,
    `python3 ios/Scripts/analyze_stt_release_quality_matrix.py --matrix docs/speech_stt/STT_RELEASE_QUALITY_MATRIX.json --repo-root .`
    intentionally exited `5` with only those two lifecycle failures, and
    `git diff --check`.
  - `2026-07-02`: Medium runtime enablement now has an explicit fail-closed
    audit. `audit_medium_model_enablement_gate.py --require-blocked` verifies
    that `medium_multilingual` remains `isRuntimeDownloadSupported=false` while
    connected-iPad manifest-accepted download proof and post-relaunch
    Small/Medium/Large proof are false. Fixture tests reject a plain flag flip
    and also reject a manifest-download-only state without post-relaunch proof;
    only the all-proof fixture can pass `--require-accepted`.
    Validation passed
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py`,
    `python3 ios/Scripts/audit_medium_model_enablement_gate.py --repo-root . --require-blocked`,
    and `git diff --check`.
  - `2026-07-02`: fail-closed rerun still confirms Medium must stay blocked.
    `python3 -m unittest ios/Scripts/test_audit_medium_model_enablement_gate.py`
    passed, `audit_medium_model_enablement_gate.py --require-blocked` reported
    `status=blocked`, `safely_blocked=true`,
    `medium_runtime_download_supported=false`,
    `connected_ipad_manifest_accepted_download_proof_present=false`, and
    `post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    `python3 -m unittest ios/Scripts/test_analyze_stt_release_quality_matrix.py`
    passed; the full STT release matrix intentionally exits `5` with 7/7 proof
    cases passing and only the Medium manifest-accepted download proof plus
    post-relaunch Small/Medium/Large proof gates still false.
  - `2026-07-02`: post-`01.00.51` local lifecycle refresh passed the Medium
    fail-closed audit and the model version/update state focused tests.
    `audit_medium_model_enablement_gate.py --require-blocked` still reports
    `status=blocked`, `safely_blocked=true`, no findings, and
    `medium_runtime_download_supported=false`. The STT release matrix still
    exits `5` only on
    `manifest.connected_ipad_manifest_accepted_download_proof_present=false`
    and
    `device.post_relaunch_small_medium_large_connected_ipad_proof_present=false`.
    Focused Swift tests on `CodexIPad` passed for installed model cache/version
    info hydrate, HuggingFace cache canonicalization, Medium manifest-blocked
    download, installed Medium usability logging, and Medium alias cache delete.
- Remaining actions:
  1. Run connected-iPad post-relaunch persistence proof for Medium after a clean,
     manifest-accepted install. Small and Large now have connected-iPad
     no-redownload proof, but the full Small/Medium/Large gate remains open until
     Medium is present. The current Medium no-manifest rejection path is proven
     and must stay blocked until that manifest proof exists.
  2. Add accepted remote-download behavior before public release. Local partial-folder,
     checksum-mismatch repair, storage-pressure cleanup, and download-failure
     rollback are in place, but connected-iPad post-relaunch proof for
     Medium after a clean manifest-accepted download remains open.
- Medium unavailable improvement plan:
  1. Keep Medium unavailable until a Taption-controlled manifest entry is paired
     with actual connected-iPad post-relaunch no-redownload proof for
     `medium_multilingual`.
  2. Do not enable Medium by only flipping `isRuntimeDownloadSupported`; the
     runtime gate must require manifest/checksum/download proof and reject
     stale or partial local cache folders.
  3. Keep the implemented menu rejection copy/log field split covered:
     diagnostics now distinguish `runtime_download_supported=false`,
     `model_gate_reason`, `manifest_gate_reason`,
     `manifest_gate_original_reason`, `medium_manifest_missing`,
     `medium_manifest_entry_invalid`, and `medium_download_proof_missing`.
  4. Add focused tests and connected-iPad proof for Medium download rejection,
     manifest-accepted enablement, partial-download cleanup, storage-pressure
     rollback, and post-delete `extra_remaining_file_count=0`.
- Mechanical release gate:
  - `STT_RELEASE_QUALITY_MATRIX.json` must keep
    `model_lifecycle_manifest_checksum_storage` failing until
    connected-iPad post-relaunch Small/Medium/Large persistence proof is
    attached.
  - `release_wording_local_ml_resource` now has Help/App Review wording evidence
    attached and should remain passing unless that copy regresses.
  - `audit_medium_model_enablement_gate.py --require-blocked` must pass until
    Medium has both connected-iPad manifest-accepted download proof and
    post-relaunch Small/Medium/Large no-redownload proof. After those proofs are
    attached, the same audit should be moved to `--require-accepted` before
    public release.

## P0. UI / Editor Interaction

### `video-player-l-handle-topmost-touch-target`

- Requirement: the video player's `ㄴ` handle must have a frontmost touch area
  covering the full `ㄴ` shape in normal and edit mode.
- Current status:
  - model-level connected-iPad proof covers normal/edit hit target, 96x96 edit
    target, topmost z-index, and no-steal checks.
  - normal-mode actual XCUI coordinate drag/no-steal proof passes.
  - simulator edit-mode actual coordinate proof passes.
  - `2026-07-02`: touch XCUITest runner preflight now separates host Automation
    Mode disabled from actual L-handle behavior. Current host audit reports
    `host_automation_mode_disabled`, so the edit-mode physical coordinate proof
    must not be counted until the XCUITest body starts and emits
    `editor_layout_l_handle_hit_surface_ready` plus
    `editor_layout_l_handle_drag` for `handle.video.bottom_left_resize`.
- Remaining action:
  - connected-iPad edit-mode literal coordinate proof for
    `handle.video.bottom_left_resize`; current iPad attempts still fail before
    test body with Automation Mode disabled/timeout.
- Owner files:
  - `ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift`
  - `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift`
  - `ios/Taption/UX/Common/EditorWidgetLayout.swift`

## P0. Real-Device Automatic Validation

## P1. Release-Adjacent Backlog

### `app-store-closeout`

- Final pass for App Store metadata, screenshots, privacy, support URL, review
  notes, open-source notices, and build-number bump.
- Any future build-number bump requires `cd ios && Scripts/validate_version.sh`.
  - Current local source status:
  - `2026-07-02`: `Scripts/validate_version.sh` passed for version `01.00.47`.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.47 (103)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `42f7c7d4-e3e6-4e33-9198-ae84c01c25b0`. This closes the build-number bump
    and internal TestFlight upload portion, but not account-side App Store
    metadata, pricing, screenshots, privacy-answer, or public support URL proof.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.48 (104)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `c70412ef-6a79-44bd-b17d-048f099537b1`. This refreshes the internal
    TestFlight delivery after the NLE proof-routing fixes; account-side App Store
    metadata, pricing, screenshots, privacy-answer, and public support URL proof
    remain open.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.49 (105)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `d072d870-81c5-484b-b7f2-325646c84103`. This refreshes the internal
    TestFlight delivery after the AV1 current-path audit closeout. Current-head
    connected-iPad NLE behavior proof was not rerun after the version bump and
    remains separate from delivery proof; account-side App Store metadata,
    pricing, screenshots, privacy-answer, and public support URL proof remain
    open.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.50 (106)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `e9e6acb8-db53-4a41-80cf-35f1ebcda8c4`. This refreshes the internal
    TestFlight delivery after the iPad portrait keyboard/touch proof closeout.
    Release validation passed with `Version OK: 01.00.50`, and binary-size
    observation was refreshed for
    `ios/Reports/Archives/Taption-01.00.50-106.xcarchive` /
    `ios/Reports/TestFlightExport/01.00.50-106/Taption.ipa`. Account-side App
    Store metadata, pricing, screenshots, privacy-answer, and public support URL
    proof remain open.
  - `2026-07-02`: paid public source-surface audit passed with no ad plist keys,
    no ad SDK target links, no stale ad package pins, no public `Remove Ads`
    copy, paid-upfront/on-device Recognition policy locked, and Help
    open-source notices present for `libfvad`, `BSD 3-Clause`, `SwiftVLC`, and
    `libVLC`.
  - `2026-07-02`: the same local audit now also verifies App Store metadata
    source fields for HTTPS marketing/support/privacy URLs, paid upfront,
    `Data Not Collected`, iPad-only release scope, on-device Auto Caption, and
    no user-media upload wording.
  - `2026-07-02`: current marketing/support/privacy URLs returned `HTTP/2 200`
    with `text/html` via `curl -L --head`. However the rendered Notion page body
    did not expose Taption/privacy text through plain `curl` (`<title>Notion</title>`),
    so this is only URL reachability proof, not content/readability proof.
  - `2026-07-02`: in-app browser rendered proof is now captured at
    `docs/validation_evidence/app_store_url_render_proof_20260702.json` and can
    be included with
    `python3 ios/Scripts/audit_paid_public_release_surface.py --url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`.
    The proof passes `privacyPolicyURL`, but fails `marketingURL` and
    `supportURL`: both render as a Notion not-found/permission page despite
    HTTP 200, with missing `Taption`, `Help`, and `Auto Caption` visible tokens.
  - `2026-07-02`: strict local paid audit rerun with that URL render proof still
    fails only `app_store_url_render_proof_passed`. The source-surface paid/no-ad
    audit without URL render proof passes; account-side rendered support content
    remains the blocker.
  - `2026-07-02`: local Help/Support page candidate is ready at
    `docs/validation_evidence/taption_help_support_page_candidate_20260702.html`.
    `audit_app_store_support_page_artifact.py --require-pass` verifies visible
    Taption Help/Support, Auto Caption, Privacy, Data Not Collected, paid-upfront,
    iPad/SRT/on-device/no-upload wording, and open-source notice tokens. This
    prepares publishable content but does not replace the failing public Notion
    URL proof.
  - `2026-07-02`: the local Help/Support page artifact audit now also verifies
    publish-readiness for a self-contained static page: `lang="en"`, mobile
    viewport metadata, no `script`/`iframe`, no remote `src`/`href`/`action`
    dependencies, no forbidden ad/permission copy, and a stable source digest.
    Current candidate passes with byte count `2176` and SHA-256
    `e7374d5409a8cc8ef6db9e8265ec2927015c35ca38d3a8f0ff58e10e7600d770`.
    This still does not satisfy public rendered URL proof until the page is
    hosted and recaptured through the browser render audit.
  - `2026-07-02`: local closeout rerun confirmed the split proof status.
    `audit_app_store_support_page_artifact.py --page
    docs/validation_evidence/taption_help_support_page_candidate_20260702.html
    --require-pass` passed, and `audit_paid_public_release_surface.py` without
    URL render proof passed. The strict audit with
    `--url-render-proof docs/validation_evidence/app_store_url_render_proof_20260702.json`
    still fails only `app_store_url_render_proof_passed` because the current
    marketing/support Notion URLs render not-found/permission content and miss
    visible `Taption`, `Help`, and `Auto Caption` tokens.
  - `2026-07-02`: first-public-release and external-AI source-surface reruns
    passed. `audit_first_release_feature_gating.py --require-pass` confirmed beta,
    debug, premium override, and internal settings surfaces are gated away from
    the public release surface. `audit_external_ai_subtitle_review_policy.py
    --require-pass` confirmed there is no external AI provider SDK/package or
    runtime API surface, while local Whisper model IDs remain allowed.
  - `2026-07-02`: post-`01.00.50` local closeout rerun preserved the split proof
    state. `audit_app_store_support_page_artifact.py --page
    docs/validation_evidence/taption_help_support_page_candidate_20260702.html
    --require-pass`, `audit_paid_public_release_surface.py --repo-root .
    --require-pass`, and `audit_first_release_feature_gating.py --repo-root .
    --require-pass` passed. The strict rendered URL audit still fails only
    `app_store_url_render_proof_passed` because the current marketing/support
    Notion URLs render a not-found/permission page and miss visible `Taption`,
    `Help`, and `Auto Caption` tokens.
  - `2026-07-02`: TestFlight archive/export/upload passed for
    `01.00.51 (108)`. App Store Connect processing returned `VALID` /
    `INTERNAL_ONLY`, delivery UUID
    `ff2ad44f-c769-4ad9-b472-92711c844b2d`. This refreshes the internal
    TestFlight delivery after the high-tier STT2 public-exposure fail-closed
    gate and RNNoise review-wording release-surface guard. Release validation
    passed with `Version OK: 01.00.51`, focused version test, generic iOS build,
    and binary-size observation was refreshed for
    `ios/Reports/Archives/Taption-01.00.51-108.xcarchive` /
    `ios/Reports/TestFlightExport/01.00.51-108/Taption.ipa`. Account-side App
    Store metadata, pricing, screenshots, privacy-answer, and public support URL
    proof remain open.
- Remaining actions:
  1. Verify App Store Connect metadata, privacy answers, screenshots, review
     notes, and paid pricing tier from the actual account UI before release.
     Local source copy is audited, but account-side fields are still not proven.
  2. Fix/publish the Help/Support Notion page or replace
     `marketingURL`/`supportURL` with a public rendered support page, then
     recapture browser proof and rerun the audit with `--url-render-proof`.
     The local HTML candidate can be used as the replacement content, but HTTP
     reachability alone is not accepted as release proof.
  3. Re-run version validation after any future build-number bump.

## P2. Post-Release Roadmap

### `ipad-portrait-refinement-and-iphone-support`

- shared frame assembly
- bottom safe-area / keyboard flow proof
- iPhone portrait reuse
- compact-width layout overflow audit
- low-memory iPhone Recognition/AVPlayer peak guard
- touch-target and 2D gesture arbitration proof
- Current status:
  - `2026-07-02`: first-public-release source-surface gate now keeps iPhone as
    deferred roadmap, not an accidentally marketed/shipped device family.
    `ios/Scripts/audit_device_surface_release_scope.py` verifies that the
    Release app target is iPad-only, iPad supports landscape plus portrait
    integrated orientation, `COMPATIBLE_DEVICES.md` defers iPhone, and App Store
    copy does not market iPhone support.
  - This gate is not iPhone UI readiness proof. It only preserves the current
    iPad landscape + iPad portrait integrated release scope while future compact
    layout and low-memory iPhone work remain open.
  - `2026-07-02`: `docs/validation_evidence/future_device_readiness_20260702.json`
    records the future-device state as `blocked`, and
    `ios/Scripts/audit_future_device_readiness.py --require-blocked` now keeps
    `public_iphone_target_change_allowed=false` until the missing real-device
    gates are proven. The audit verifies the current iPad-only
    release scope, the deferred iPhone copy, the phone portrait layout fixture,
    compact overflow fixture, low-memory Recognition/AVPlayer peak guard
    fixture, and low-tier phone resource-policy fixture while requiring real
    iPad portrait keyboard/waveform/touch proof and low-end phone performance
    proof before an accepted future-device state can be claimed.
  - `2026-07-02`: compact-width layout overflow audit is now covered by
    `EditorWidgetLayoutTests/phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures`
    across 320x568, 360x780, 393x852, and 430x932 phone portrait fixtures. The
    future-device evidence marks only
    `compact_width_layout_overflow_audit_present=true`; the overall state stays
    `blocked` because real iPad portrait keyboard/waveform/touch proof and
    low-end phone connected-device performance proof are still missing.
  - `2026-07-02`: low-memory iPhone Recognition/AVPlayer peak guard is now
    covered by
    `DeviceResourceManagerTests/lowMemoryPhoneRecognitionAVPlayerPeakGuardCapsPlaybackAndSTTWork`.
    The fixture proves that a low-memory/low-power/serious-thermal phone profile
    stays on the low tier, caps AVPlayer display preview to 960x540, defers
    metadata/waveform work, and keeps Whisper first-proof recognition at one
    worker with a slower publish cadence while preserving an independent
    playback lane. The future-device evidence now marks
    `low_memory_iphone_recognition_avplayer_peak_guard_present=true`; this is
    local policy proof, not low-end phone connected-device performance proof.
  - Validation for the compact-width slice passed focused
    `xcodebuild ... -only-testing:TaptionTests/EditorWidgetLayoutTests/phoneCompactWidthLayoutAvoidsOverflowAcrossFutureFixtures`,
    `python3 -m unittest ios/Scripts/test_audit_future_device_readiness.py`,
    and `python3 ios/Scripts/audit_future_device_readiness.py --require-blocked`.
    Changed-feature dry-run had `unmapped_files=[]`; because the changed Swift
    file is a layout test file, the runner conservatively selected
    `basic_features` and `editor_workflow` plans but did not execute them in the
    dry run.
  - Validation: `python3 -m unittest
    ios/Scripts/test_audit_future_device_readiness.py`,
    `python3 ios/Scripts/audit_future_device_readiness.py --require-blocked`,
    changed-feature dry-run for the future-device audit/evidence files
    (`unmapped_files=[]`), `python3 ios/Scripts/audit_device_surface_release_scope.py
    --require-pass`, and `python3 -m unittest
    ios/Scripts/test_audit_device_surface_release_scope.py` pass.
  - `2026-07-02`: connected-iPad portrait waveform/VAD auto-start proof passed
    at
    `ios/Reports/BetaDeviceTest/portrait-waveform-vad-gate-20260702T095917Z/`
    using the currently opened iPad video
    `디자인, 주행 성능, 안정성까지! 새로워진 소형 SUV '신형 코나' 살펴보기`.
    The run used `TEST_PLAN=basic_features`, `USE_CURRENT_IPAD_VIDEO=1`, and
    `REQUIRED_INTERFACE_ORIENTATION=portrait`; analysis reported failures `[]`,
    `portrait_loaded_video_snapshot_count=1`,
    `media_open_waveform_vad_auto_start_assertion_passed=true`, and
    `portrait_media_open_waveform_vad_auto_start_passed=true`. The future-device
    evidence now marks only
    `ipad_portrait_waveform_timeline_fit_connected_device_proof_present=true`;
    keyboard flow, touch-target overlap, and low-end phone connected-device
    performance proof remain open.
  - `2026-07-02`: the currently connected phone was checked as
    `C44AF739-127D-572D-AD83-417C7E879045` / iPhone 14 Pro, available and
    unlocked. Debug build settings can target device family `1,2`, but this
    phone must not be used to close the `low-end phone connected-device
    performance proof` gate because it is not a low-end device. Keep that gate
    false until a representative low-end phone proof records memory/thermal/
    battery/performance evidence.
  - `2026-07-02`: future-device audit rerun still reports `status=blocked` and
    `safely_blocked=true`, with only low-end phone connected-device performance
    proof remaining false. This is expected while the public release scope
    remains iPad-only.
  - `2026-07-02`: connected-iPad portrait keyboard flow and touch-target overlap
    proof passed at
    `ios/Reports/BetaDeviceTest/portrait-keyboard-touch-basic-current-20260702T133923Z/`
    using `TEST_PLAN=real_device_basic_validation`,
    `REQUIRED_INTERFACE_ORIENTATION=portrait`, `USE_CURRENT_IPAD_VIDEO=1`, and a
    staged paired subtitle. The analyzer reported failures `[]`,
    `portrait_real_device_keyboard_flow_passed=true`, focus/highlight/hide counts
    `1/1/1`, `portrait_touch_target_overlap_passed=true`, visual/assertion
    counts `1/1`, normal L-handle touch target `44x44`, and edit L-handle touch
    target `96x96`. The runner now uses focused portrait keyboard/touch analyzer
    gates for this plan instead of incorrectly requiring waveform/VAD evidence.
  - `2026-07-02`: device-surface release-scope rerun passed. The Release app target
    remains iPad-only (`UIDeviceFamily=2`), iPad supports landscape plus portrait
    integrated orientation, compatible-device docs defer iPhone, and App Store copy
    still does not market iPhone support. This is release-scope proof only, not
    compact-width/phone behavior proof.
- Remaining actions:
  1. Capture low-end phone connected-device performance proof before changing
     the Release target device family.

### `high-tier-stt1-stt2-vad-ensemble`

- Keep single-model Recognition as default.
- Optional high-tier ensemble is hidden/internal until connected-device
  memory/thermal/performance proof passes.
- Current status:
  - `2026-07-02`: high-tier ensemble planner now separates generic benchmark
    proof from connected-device resource proof. Non-fast ensemble modes remain
    blocked with `connected_device_resource_proof_gate` unless explicit
    connected-device memory/thermal/performance proof is available, even if
    internal beta and generic benchmark gates pass.
  - Validation passed: focused
    `WhisperRecognitionSkeletonTests/ensemblePlannerBlocksUnsafeModesAndAllowsHighTierSmallPairWithProof`,
    focused `ensembleArtifactWriterCreatesRecognitionFilesAndManifest`,
    `git diff --check`, and generic iOS build.
  - `2026-07-02`: focused ensemble policy tests were rerun on `CodexIPad`
    iOS `26.5` and passed. The gate still blocks non-fast/high-tier paths with
    `connected_device_resource_proof_gate` unless explicit connected-device
    memory/thermal/performance proof is attached, and artifact writing remains
    internal proof only.
  - `2026-07-02`: Recognition backend alternatives matrix now has an exact
    release-candidate proof-key gate. `analyze_recognition_backend_alternatives.py`
    fails if the required proof schema omits or duplicates any of Korean/English
    quality, speed/latency, memory, battery, thermal, storage, privacy/App
    Review, timestamp alignment, cancellation, playback/edit responsiveness,
    Taption subtitle packaging, connected-iPad proof, or simulator-noise
    separation. Current matrix passes with `release_candidate_count=0`, so
    WhisperKit remains the only active primary path and alternatives cannot be
    promoted by a weakened proof checklist.
  - `2026-07-02`: connected-iPad high-tier STT1+STT2 resource proof passed for
    the 664 MB user-local Mac Downloads fixture
    `/Users/u_mo_c/Downloads/내 프로젝트 (5).MP4`.
    Run:
    `ios/Reports/WhisperProgressiveProof/high-tier-stt2-vad-resource-proof-20260702T110540Z/`.
    The run used the connected iPad
    `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`, copied the 5-minute window into the
    app container, ran STT1 `small_multilingual`, executed the STT2
    `large_multilingual` candidate benchmark, and passed the analyzer with
    failures `[]` under `--require-stt2-candidate-executed`,
    `--require-connected-device-resource-proof`, playback/edit measurement,
    resource-governor throttle, and subtitle patch publish gates. Key fields:
    first visible STT1 draft `2.653s`, STT1 recognized rows `73`, STT1
    real-time factor `0.041`, STT2 latency `95.870s`, STT2 prepare
    `67.931s`, STT2 recognized rows `75`, STT2 peak memory `476577792` bytes,
    process RSS peak `286523392` bytes, available memory `2559778816 ->
    1739579392`, thermal start/end/max `nominal/nominal/nominal`, battery
    status `sampled`, edit p95 `0.831ms`, playback/scrub status
    `measured_ok`, and resource governor worker count during recognition `1`.
    This closes the dual-model connected-device resource/peak-memory proof, but
    it does not close the VAD runtime lane: the proof log had
    `runtime_vad_elapsed_sec=0` and no `vad_status=complete` field. Keep the
    full STT1+STT2+VAD ensemble hidden/internal until a same-session VAD runtime
    evidence gate exists and passes.
  - `2026-07-02`: the progressive proof analyzer and runner now include a
    fail-closed VAD runtime gate
    (`--require-vad-runtime-evidence` / `REQUIRE_VAD_RUNTIME_EVIDENCE=1`).
    Reanalysis of
    `high-tier-stt2-vad-resource-proof-20260702T110540Z` with that gate fails
    as expected with `vad_status_missing`, `runtime_vad_elapsed_sec_0.0`, and
    `vad_segment_count_None`; this prevents the dual-model resource proof from
    being mislabeled as complete STT1+STT2+VAD proof.
  - `2026-07-02`: connected-iPad full STT1+STT2+VAD proof passed on the same
    664 MB fixture at
    `ios/Reports/WhisperProgressiveProof/high-tier-stt2-vad-full-proof-20260702T112600Z/`.
    Analyzer requirements included STT2 candidate execution, connected-device
    memory/battery/thermal fields, VAD runtime evidence, playback/edit
    measurement, resource-governor throttle, subtitle patch publish, progressive
    visible rows, and edit-protection gates. The analyzer reported failures
    `[]`, STT1 rows `75`, first visible draft `5.181s`, STT1 real-time factor
    `0.058`, STT2 latency `96.522s`, STT2 rows `69`, STT2 peak memory
    `374718464` bytes, VAD `complete`, VAD elapsed `1.225s`, VAD segment count
    `134`, process RSS peak `309231616` bytes, available memory
    `2866659328 -> 1677942784`, thermal max `nominal`, battery status
    `sampled`, edit p95 `1.050ms`, playback/scrub `measured_ok`, and resource
    governor worker count during recognition `1`. This closes the runtime proof
    blocker for the hidden/internal high-tier STT1+STT2+VAD path.
  - `2026-07-02`: final assembly/selection quality gate is now fail-closed in
    the progressive proof analyzer and runner
    (`--require-high-tier-final-assembly-selection-proof` /
    `REQUIRE_HIGH_TIER_FINAL_ASSEMBLY_SELECTION_PROOF=1`). Reanalysis of the
    full connected-iPad proof above with this gate intentionally exits `5` at
    `ios/Reports/WhisperProgressiveProof/high-tier-stt2-vad-full-proof-20260702T112600Z/whisper-progressive-proof-analysis-final-assembly-gate.json`.
    Failures are `stt2_release_gate_proof_only_benchmark`,
    `final_assembly_status_missing`, `final_assembly_output_policy_missing`,
    `selected_source_behavior_status_missing`,
    `selected_source_decision_count_None`, `stt2_selected_source_ratio_0.0`,
    `stt2_vad_alignment_status_missing`, and
    `stt2_vad_alignment_max_error_sec_None`. This keeps runtime/resource proof
    separate from final subtitle selection policy proof.
  - `2026-07-02`: runtime final assembly policy is implemented as
    `stt1_protected_stt2_vad_aligned_patch`. It keeps user-edited STT1 rows
    protected, accepts STT2 rows only when STT1/STT2 overlap is sufficient, and
    requires STT2 rows to align with VAD inside the `0.12s` max error bound.
    Focused tests passed on `CodexIPad`:
    `ensembleAssemblyPolicyUsesAlignedSTT2InsideVADOnly` and
    `ensembleAssemblyPolicyProtectsUserEditsAndRejectsMisalignedSTT2`.
  - `2026-07-02`: first connected-iPad final assembly proof attempt
    `high-tier-final-assembly-proof-20260702T195100Z` was intentionally kept as
    partial evidence only. It reached final STT1/VAD snapshot with
    `runtime_vad_elapsed_sec=2.202s`, but emitted no STT2 completion/failure or
    final assembly event before manual stop, so it must not be counted as a
    pass.
  - `2026-07-02`: connected-iPad final assembly stage proof passed on the same
    664 MB fixture at
    `ios/Reports/WhisperProgressiveProof/high-tier-final-assembly-stage-proof-20260702T200300Z/`.
    Analyzer failures were `[]` under STT2 execution, connected-device
    resource, VAD runtime, playback/edit measurement, resource-governor,
    subtitle patch publish, and high-tier final assembly gates. Final fields:
    STT2 Large `prepare_elapsed_sec=68.372`, STT2 status `complete`, STT2 rows
    `71`, final assembly status `complete`, output policy
    `stt1_protected_stt2_vad_aligned_patch`, selected-source behavior `ok`,
    selected-source decision count `75`, STT2 selected-source ratio `0.84`,
    STT2/VAD alignment status `ok`, max alignment error `0.0s`, final assembled
    rows `75`, STT2-selected rows `63`, edit p95 `0.842ms`,
    playback/scrub `measured_ok`, thermal max `nominal`, and memory pressure
    end `warning`. The remaining product blocker is not correctness proof but
    user-visible enablement and cold Large prepare latency.
  - `2026-07-02`: public/default STT2 exposure is now fail-closed while the
    high-tier ensemble remains blocked. The bottom auto-caption menu, popup,
    timeline fallback menu, and accessibility value hide `Use STT2` and compact
    STT2 status unless an internal build gate is present. The ViewModel rejects
    non-internal STT2 candidate toggles with `internal_only`, and
    `audit_high_tier_ensemble_exposure_gate.py --require-blocked` now verifies
    the current state as safely blocked until owner enablement plus cold Large
    prepare mitigation exist.
- Remaining actions:
  1. Keep default Recognition on the single-model path until an explicit owner
     enablement decision says to expose the high-tier ensemble.
  2. Before any user-visible/default high-tier ensemble enablement, reduce or
     hide the cold Large prepare cost. The current connected-iPad proof passed
     final assembly, but STT2 Large still spent `68.372s` in prepare before
     transcription, so public/default exposure needs model prewarm, persistent
     prepared-cache reuse, or a UI copy/queue design that makes the delay
     explicit.

### `rnnoise-audio-noise-reduction`

- license check
- bridge/wrapper design
- AVAssetReader/Writer proof
- release/premium surface decision
- Current status:
  - `2026-07-02`: source/license review is documented in
    `docs/product_behavior/RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`. Browsed
    upstream/convenience sources identify RNNoise as BSD-3-Clause and clarify
    that source code and model artifacts must be reviewed separately.
  - Current Taption decision: RNNoise is compatible enough for a future local
    wrapper spike, but it is not release-ready and must stay hidden/internal.
    It must not run on the playback/editor hot path and must not fetch model
    files at app runtime.
  - `2026-07-02`: RNNoise release-surface guard added at
    `ios/Scripts/audit_rnnoise_release_surface.py`. The audit currently passes
    and proves there are no RNNoise package/project links, no RNNoise runtime
    symbols or runtime model-fetch URLs in the app target, no public App Store
    or Help copy advertising RNNoise/noise reduction, and the hidden/internal
    policy remains documented. This does not implement RNNoise; it prevents an
    accidental public release leak before the wrapper spike is approved.
  - `2026-07-02`: first offline wrapper spike is now test-target only, outside
    the app target. `OfflineNoiseReductionPrototypeBridge` processes generated
    48 kHz mono `Int16` PCM through a C wrapper, preserves sample count/duration,
    reports 480-sample frame and tail counts, rejects undersized output buffers,
    and keeps the app/public release surface closed to RNNoise.
  - `2026-07-02`: the same focused proof now writes a generated 48 kHz mono WAV
    fixture, extracts PCM with `AVAssetReader`, feeds it into the test-target C
    wrapper, writes a temporary processed PCM cache file, and verifies cleanup.
    This proves the offline extraction/wrapper/cache-cleanup contract without
    linking RNNoise into the app target.
  - `2026-07-02`: the proof now also writes and reloads a sidecar manifest for
    the processed PCM cache with schema, processor label, sample rate, channel
    count, `pcm_s16le` encoding, input/output sample counts, duration, frame/tail
    counts, and byte count. This pins the shared clip-audio cache handoff
    contract while keeping RNNoise out of the app target.
  - `2026-07-02`: source/model acceptance now has an explicit fail-closed gate.
    `rnnoise_source_model_acceptance_20260702.json` records the current
    `blocked` status, and `audit_rnnoise_source_model_acceptance.py` requires
    source commit/checksum/license notice, model checksum/byte count/version/
    license, disabled runtime model download, lifecycle proof, App Review/privacy
    wording, and connected/low-end device performance proof before future
    `accepted` integration.
  - `2026-07-02`: RNNoise model lifecycle update policy is now documented in
    `RNNOISE_AUDIO_NOISE_REDUCTION_REVIEW.md`. The future Update button must stay
    hidden until a Taption-accepted replacement model artifact has pinned
    version, checksum, byte count, license, and App Review/privacy wording; the
    action must not fetch arbitrary RNNoise model files at app runtime.
    `audit_rnnoise_source_model_acceptance.py` now checks the policy document
    before allowing `update_button_policy_documented=true`.
  - `2026-07-02`: RNNoise source commit/checksum/notice proof is now captured
    without enabling app-target integration. The review records official Xiph
    GitLab as upstream, the GitHub convenience copy as the browsable review
    source, reviewed commit `70f1d256acd4b34a572f999a05c87bf00b67730d`, archive
    SHA-256 `f61ee0b3f4c4cd337303e003d333357c5eaf25ef5d75a742109ee59e9a0a3932`,
    archive byte count `93359`, BSD-3-Clause license, and captured copyright /
    non-endorsement notice text. `audit_rnnoise_source_model_acceptance.py` now
    checks the notice document before allowing `source_notice_captured=true`.
  - `2026-07-02`: official Xiph model artifact metadata is now pinned without
    enabling app-target integration. The reviewed source `model_version` /
    `download_model.sh` contract points at
    `rnnoise_data-0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37.tar.gz`;
    downloaded checksum matched
    `0a8755f8e2d834eff6a54714ecc7d75f9932e845df35f8b59bc52a7cfe6e8b37`, byte
    count was `58603099`, and contents were pinned for `src/rnnoise_data.c`,
    `src/rnnoise_data_little.c`, `models/rnnoise10Ga_12.pth`, and
    `models/rnnoise10Gb_15.pth`. The audit now reports
    `model_artifact_named=true`, `model_version_named=true`,
    `model_checksum_pinned=true`, and `model_byte_count_pinned=true`.
    It remains `blocked` because the model tarball has no separate accepted
    model license file, and App Review/privacy wording plus connected/low-end
    device performance proof are still missing.
  - `2026-07-02`: hidden/internal RNNoise model lifecycle proof now exists in
    the test target without app-target integration or public UI. Focused XCTest
    `TaptionTests/OfflineNoiseReductionPrototypeBridgeTests` passed on
    `CodexIPad` simulator and proves the pinned model manifest can produce a
    version/checksum/byte-count display string, runtime model download remains
    disabled, license remains unaccepted, and delete removes only the RNNoise
    model/cache directory while leaving Whisper model folders and the shared
    clip-audio cache untouched. The acceptance audit now reports
    `version_display_proof_present=true` and `delete_behavior_proof_present=true`.
    It still remains `blocked` because model license acceptance, App Review /
    privacy wording, and connected/low-end device playback/edit performance
    proof are missing.
  - `2026-07-02`: App Review/privacy wording is now documented without changing
    the public release surface. The review doc states RNNoise remains
    hidden/internal, local/on-device only, no user media upload, local ML resource
    files rather than executable code, no arbitrary runtime model fetch, and
    RNNoise-owned delete scope. The acceptance audit now reports
    `app_review_wording_documented=true` and `privacy_wording_documented=true`
    while still keeping `app_review_wording_approved=false` and
    `privacy_wording_approved=false`.
  - Validation passed:
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_release_surface.py`,
    the recent 84-test action-item script bundle, release-surface audits for
    paid public / first-release gating / external-AI / device surface,
    `python3 ios/Scripts/audit_rnnoise_release_surface.py --require-pass`,
    `python3 ios/Scripts/audit_rnnoise_source_model_acceptance.py --require-blocked`,
    `python3 -m unittest ios/Scripts/test_audit_rnnoise_source_model_acceptance.py`,
    focused `OfflineNoiseReductionPrototypeBridgeTests`,
    `python3 -m unittest ios/Scripts/test_run_changed_feature_device_validation.py`,
    changed-feature dry-run for the prototype files with `unmapped_files=[]`,
    changed-feature dry-run for the acceptance audit/evidence files with
    `unmapped_files=[]`,
    and `git diff --check`.
  - `2026-07-02`: RNNoise audit rerun preserved the intended release state.
    `audit_rnnoise_release_surface.py --require-pass` passed with no app-target
    runtime/package/public-copy surface. `audit_rnnoise_source_model_acceptance.py
    --require-blocked` reported `status=blocked`, `safely_blocked=true`,
    version/delete lifecycle proof present, App Review/privacy wording
    documented, and remaining blockers for model license acceptance, App
    Review/privacy approval, and connected/low-end
    playback/edit performance proof.
- Remaining actions:
  1. Replace the test-target prototype with a reviewed hidden/internal
     source/model wrapper only after the source/model acceptance audit reports
     `accepted`.
  2. Replace the prototype processor with reviewed RNNoise source/model
     processing and prove it preserves the existing shared-cache manifest
     contract with duration/sample drift bounds.
  3. Add low-end iPad/iPhone CPU, memory, thermal, battery, Recognition latency,
     and playback/edit responsiveness proof before any user-visible UI.
  4. Add accepted model license proof before shipping. Model name/version/
     checksum/byte count, hidden/internal version-display/delete lifecycle proof,
     and App Review/privacy wording draft are pinned, but license acceptance and
     final App Review/privacy approval remain open.
