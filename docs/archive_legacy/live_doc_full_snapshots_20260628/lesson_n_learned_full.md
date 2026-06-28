# lesson_n_learned.md

반복 실수를 줄이기 위한 짧은 메모만 유지한다.

## 핵심 규칙
- queue 정리 요청은 구현으로 확장하지 않는다
- connected iPad 설치 요청이 오면 `Scripts/install_connected_device.sh`를 우선 사용한다
- touch-widget / timeline 문제는 screenshot만으로 판단하지 않는다
- UI runner 실패와 앱 회귀를 같은 것으로 취급하지 않는다
- keyboard layout flag만 켠 스냅샷을 실제 키보드 증거로 보고하지 않는다
- 2026-06-28 이후 public v1 방향은 paid-upfront/no-ads다. 아래 광고/무료 모드
  교훈은 historical/internal regression context로만 본다.
- 앱 시작 시 admin mode는 항상 비활성화 상태로 시작해야 하며, 이 launch reset 계약을 바꾸지 않는다
- 비디오 플레이어의 볼륨 조절 위젯(VerticalVolumeSlider 및 VolumeSliderWindowOverlayManager)은 임의로 삭제하거나 비활성화하지 않는다 (SwiftUI 제스처 차단 회피를 위해 key window에 직접 주입하는 UI 구조를 보존해야 한다)

## Lessons

### 2026-06-25
- Complete NLE transition requires a goal protocol, not only a plan.
  - 이유: legacy `implementation_plan.md`, `docs/nle_engine/optimize.md`, Jammini handoff, walkthrough,
    build success, install success가 반복적으로 실제 behavior/performance proof와
    섞이면서 false-done이 생겼다.
  - 원칙: 완전한 NLE 전환은 `docs/nle_engine/NLE_GOAL_PROTOCOL.md`의 `GOAL_PACKET`,
    phase gates, 병렬 agent protocol, `NLE_CHECKPOINT`, proof guard
    preservation을 따른다. Dex가 Jammini/subagent 결과를 직접 검토해
    채택/수정채택/보류/폐기하기 전에는 증거로 취급하지 않는다.
- One-shot NLE migration still needs clean checkpoints and sleep protection.
  - 이유: 큰 구조 전환을 한 번에 밀어붙이면 중간 산출물, 시뮬레이션 증거,
    clean worktree 상태가 사라져서 실패 지점을 추적하기 어렵다. 장시간 작업은
    macOS sleep/display sleep으로 끊길 수도 있다.
  - 원칙: `docs/nle_engine/NLE_EXECUTION_PROTOCOL.md`에 따라 `caffeinate` guard를 켜고,
    owner lane별 clean checkpoint commit/push와 simulator/device gate를 남긴다.
    checkpoint 없는 대규모 변경은 완료가 아니라 위험 snapshot이다.
- Codec support belongs in a route owner, not scattered media-open branches.
  - 이유: AV1처럼 hardware codec이 없는 source가 들어오면 decode/encode fallback,
    output codec/container, App Store/license notice, device capability가 함께
    흔들린다. 이를 media-open path에 임시 분기로 넣으면 다음 codec을 추가할 때
    같은 혼란이 반복된다.
  - 원칙: TaptionEncoder의 route-based 구조를 참고해 Taption에는
    `MediaCodecRouteOwner`를 둔다. 첫 lane은 AV1 -> H.265 / HEVC이며, hardware
    AV1 decode가 없으면 software decode, hardware HEVC encode가 없거나 부적합하면
    software HEVC encode를 선택한다. 출력 비디오 코덱은 H.265 / HEVC로 고정한다.
- If playhead tail, subtitle segment surface, keyboard focus, and boundary
  stutter all regress together, treat it as an NLE owner-separation problem.
  - 이유: build 73에서 Metal/SwiftUI/pixel patch를 개별로 덧대도 꼬리 흔들림,
    자막 상단 blur, segment surface movement, keyboard hide/show churn이 같이
    남았다. 공통 원인은 고빈도 playback state가 render, input, document, text
    focus owner를 함께 흔든 구조였다.
  - 원칙: renderer 선택보다 먼저 playback clock, timeline render surface,
    interaction preview transaction, document commit, text focus owner를
    분리한다. `v01.00.15` UX는 golden contract로 두고 내부 owner만 전문
    영상 편집기(NLE) 방식으로 재배치한다.
- NLE-class reference apps define the internal architecture class, not Taption's
  visible UI.
  - 이유: Final Cut Pro, LumaFusion, CapCut, VLLO 같은 앱을 기준으로 삼아야
    하는 것은 retained render surface, owner separation, command transaction,
    indexed timeline 같은 내부 구조다. UI까지 따라가면 사용자가 이미 확인한
    01.00.15 자막 편집 시나리오를 다시 깨뜨릴 수 있다.
  - 원칙: Taption's internals migrate app-wide toward an NLE architecture, but
    the 01.00.15 UI/UX scenario is frozen. Architecture changes must be hidden
    behind compatibility seams and rejected if they alter visible behavior.
- The timeline is slow because SwiftUI is drawing too much, not because subtitle
  data is missing from memory.
  - 이유: subtitle start/end frames and waveform geometry are already tiny
    memory-resident structures. The expensive part is repeatedly asking SwiftUI
    to diff, measure, lay out, and redraw many timeline blocks when only
    playback time changed.
  - 원칙: keep data resident, but remove high-frequency playback from the
    SwiftUI view invalidation path. Static subtitle/waveform chrome is cached;
    only dynamic overlays such as playhead, frame/time widgets, and guides move.
- Precompute frame-to-X coordinates and use indexed subtitle lookup in the
  playback hot path.
  - 이유: recomputing geometry and scanning subtitle rows during playback adds
    CPU noise exactly where the iPad needs 120Hz visual cadence.
  - 원칙: on media load, zoom, viewport, or scale changes, rebuild
    frame-to-X caches and subtitle interval indexes. During playback, resolve
    `currentFrame -> x` with O(1) lookup and current subtitle with binary search
    or interval index, then update the playhead layer/surface directly.
- AVPlayer cadence is source-video cadence, not display cadence.
  - 이유: the latest iPad log showed `observer_fps=120` while playing 29.97fps
    media and CPU stayed around 100%. That makes AVPlayer/time observation part
    of the hot UI loop instead of a source-frame anchor.
  - 원칙: AVPlayer, decoder work, and periodic observation follow source FPS:
    about 30Hz for 30fps media and 60Hz for 60fps media. iPad Pro 120Hz
    smoothness belongs to the timeline visual clock and dynamic overlay
    transform, not to AVPlayer callback frequency.
- 1 physical pixel line must be centered on the physical pixel, not rounded to
  the pixel edge.
  - 이유: SwiftUI `Rectangle().frame(width: 1 / scale).position(x: round(x * scale) / scale)`
    can put the line center on a pixel edge, so the renderer distributes it
    across adjacent pixels and the playhead tail still looks blurred.
  - 원칙: 1px vertical timeline chrome uses `(floor(x * scale) + 0.5) / scale`
    with edge clamps. Wider filled rects align edges; thin centered lines align
    centers.
- Timeline Canvas borders should not use stroked paths for hard subtitle chrome.
  - 이유: even after rect alignment, `context.stroke(Path(rect), ...)` still
    rasterizes a centered stroke and can anti-alias the top/bottom subtitle
    border on real iPad screenshots.
  - 원칙: hard segment chrome, red adjusted dashes, and playhead-tail-like
    guides should be drawn as pixel-aligned filled rectangles whenever the
    desired look is square 2D UI, not vector art.
- Do not trade away the 120Hz timeline cadence to hide CPU pressure.
  - 이유: build 73 real-iPad logs showed `process_cpu_p95=93.2` with Metal and
    no high-frequency Metal trace events, but the immediate 60Hz cap candidate
    made owner-visible screen stutter worse.
  - 원칙: 120Hz is a default UX contract for the iPad timeline. CPU work must
    reduce playback/video/sync cost while preserving the 120Hz cap, and
    performance logs must report the effective capped render FPS rather than
    only hardware display FPS.
- Timeline panes should share one playback render clock instead of each owning
  a 120Hz `CADisplayLink`.
  - 이유: waveform and subtitle panes are both playback-centered during
    editing/playback. If each pane owns a separate display link, the app keeps
    the nominal 120Hz cap but creates duplicated main-run-loop wakeups and can
    show slight phase disagreement between ruler/waveform and subtitle chrome.
  - 원칙: keep 120Hz, but make the subtitle track the render-clock driver and
    let waveform/ruler panes observe the same clock. Do not solve this by
    lowering waveform/timeline cadence.
- Pixel-align the timeline motion transform, not only the primitives inside it.
  - 이유: segment fills, hard borders, and playhead tails can all be individually
    pixel-aligned, but a parent SwiftUI `transformEffect` with a fractional x
    translation can still place the whole subtitle track between physical
    pixels and recreate the owner-visible blur/jitter.
  - 원칙: visual timeline content offsets and the playhead screen x used by the
    viewport render layer must be aligned to `displayScale`. Pinned waveform/
    ruler counter-offsets must use the same alignment policy so the net
    transform remains on the device-pixel grid.
- AVPlayerLayer is already the GPU playback path; do not invent a custom GPU
  renderer before reducing CPU-side sync churn.
  - 이유: Taption's `LightweightPlayerLayerView` owns an `AVPlayerLayer`, so the
    video frame presentation path is already hardware/GPU-backed. The observed
    120Hz CPU pressure remained while Metal/video rendering was active, which
    points to main-queue playback sync and SwiftUI invalidation overhead first.
  - 원칙: preserve `AVPlayerLayer`, remove redundant main-actor hops, and avoid
    same-frame timeline cache derivation before considering a custom
    pixel-buffer/Metal playback renderer.
- Subtitle segment border and subtitle body playhead tail must share one 2D
  renderer owner.
  - 이유: if the segment top border is drawn by `SubtitleSegmentTrackCanvasLayer`
    but the playhead tail is drawn by each SwiftUI `SegmentTimelineBlockView`,
    the two layers can meet on adjacent physical pixels and look blurred even
    while stopped on a fixed frame.
  - 원칙: when the 2D subtitle Canvas owns segment fill/border chrome, it also
    owns the subtitle body tail. The tail is a 1 physical pixel filled rect,
    excludes top/bottom border pixels, and keeps the stable normal green color
    instead of inheriting transient snap/moving state.
- Filled 2D UI primitives need edge alignment, not stroke-style center
  alignment.
  - 이유: Metal `pixelAlignedRect` center-aligns thin rects, which is useful for
    stroke-like chrome but can expand or shift a 1 physical pixel filled rect.
    A subtitle playhead line drawn as 1pt while the body tail is 1 physical
    pixel still jitters at the segment boundary.
  - 원칙: Taption's lightweight 2D UI path is pixel-edge-aligned filled rect
    primitives on a single render owner. SwiftUI views stay for text/input;
    hard chrome, playhead body lines, dashes, and guide bars should be
    fixed-size filled rect primitives with explicit scale.
- Playback edit-mode cursor follow must not move the live `UITextView` owner on
  every subtitle boundary.
  - 이유: active subtitle boundary changes during playback can move the visual
    edit target, but build 73 real-iPad logs showed that changing
    `editingTimelineSubtitleID` during playback dismantles the existing
    `UITextView`, triggers `keyboardWillHide`, and then reacquires focus.
  - 원칙: while playing, keep the actual text-view editing owner stable and let
    selection/active visual chrome follow playback. Move the actual editing
    target once after playback stops.
- Hard 2D subtitle chrome should not keep translucent stroke/offscreen
  compositing in the default path.
  - 이유: even with pixel-locked filled rects, alpha stroke colors and always-on
    `compositingGroup()` can pass segment borders through extra blending layers,
    making the top line look dim or blurred on real iPad screenshots.
  - 원칙: Canvas-owned hard segment fill/stroke should use opaque-composited
    colors over the panel background, and per-segment SwiftUI blocks should only
    use offscreen compositing while they actually draw chrome or move previews.

### 2026-06-24
- Metal timeline chrome은 SwiftUI `strokeBorder`와 같은 픽셀 정렬을 자동으로 해주지 않는다.
  - 이유: `TimelineRenderRectPrimitive`를 Metal triangle로 바로 변환하면 fractional point 좌표가 Retina pixel grid 중간에 걸리고, 자막 경계선, 이동/merge preview stroke, playhead tail이 흐릿하게 rasterize된다. 시뮬레이터 smoke가 통과해도 실기기 스크린샷에서는 경계가 번지거나 빨간 이동 경계가 어긋나 보일 수 있다.
  - 원칙: Metal renderer로 넘기는 rect/polygon primitive는 vertex 생성 직전에 device drawable scale 기준으로 pixel-align한다. 얇은 line/stroke는 두께를 보존한 채 중심을 pixel grid에 맞추고, 넓은 fill rect는 edge를 grid에 맞춘다. Metal 기본값 전환 이후 chrome 회귀 closeout은 실기기 스크린샷/로컬 로그까지 분리해 확인한다.
- Metal backend만 켠 상태를 timeline 전체 Metal화로 착각하지 않는다.
  - 이유: 실기기 로그에서 `timeline_render_backend=metal`이어도 boundary/diamond/arrow chrome과 input hit target이 SwiftUI fallback에 남으면 `input_subtitle_boundary_handle` reset이 수천 번 발생하고, 빨간 점선/경계 preview가 한 틱 늦게 남거나 흐릿하게 보일 수 있다.
  - 원칙: Metal 성능/시각 회귀를 닫을 때는 backend 값뿐 아니라 UIKit input overlay, Metal boundary chrome, SwiftUI overlay node estimate, handle reset count를 함께 확인한다. 기본 Metal 전환 이후에는 body renderer와 input/chrome path를 분리해 말하지 않는다.
- trace foundation은 계획서의 event contract 이름과 실제 emitted event 이름을 먼저 맞춘다.
  - 이유: `timeline_metal_pipeline_trace`처럼 임의 이름으로 추가하면 빌드는 통과해도 parser, UI test, 다음 agent 실행 계획이 `timeline_metal_pipeline_rebuilt`를 찾지 못해 같은 계측을 다시 구현하게 된다.
  - 원칙: 새 trace를 추가할 때는 `docs/planning_queue/ACTION_ITEMS.md`와 active handoff의 required event name/field를 먼저 대조하고, high-frequency owner(Metal draw loop, packet rebuild, keyboard lifecycle)는 diagnostics flag와 sampling/coalescing을 유지한다.
- 자막 drag preview cache는 preview mode 진입/해제를 key에 포함해야 한다.
  - 이유: frame range preview가 비워진 직후 nil-preview base collection을 재사용하면 이전 빨간 이동 경계/점선이 다음 frame까지 남아 사용자에게 "안 없어지는" 것처럼 보인다.
  - 원칙: preview frame range 전체 값을 cache key에 넣어 매 drag tick마다 rebuild하지 말고, `has preview` 상태만 key에 포함해 preview enter/exit에서만 base collection을 재생성한다.
- 명시적 keyboard hide intent는 keyboardDidHide settle까지 보존한다.
  - 이유: explicit hide 직후 focus context가 `.none`으로 바뀌었다고 navigation controller를 먼저 clear하면 pending explicit hide가 사라지고, didHide 단계에서 `policy_preserve`가 다시 선택되어 키보드가 한 번에 닫히지 않거나 다시 올라온다.
  - 원칙: `hasPendingExplicitKeyboardHide`는 focus transition preservation 조건에 포함하고, didHide finalize에서 별도 `explicit_hide_settled` 경로로 focus reacquisition을 취소한 뒤 닫는다.

### 2026-06-22
- 덮치기 / merge / delete action은 팝업 표시보다 commit 이후 edit-session 보존이 더 중요하다.
  - 이유: popup rect를 키보드 위로 올려도 action path가 `.normal` teardown을 타면 키보드가 사라졌다 다시 올라오고, 자막 에디터 커서가 선택된 세그먼트에서 이탈한다.
  - 원칙: overwrite/merge/delete confirm은 root overlay에서 처리하되, commit 이후 `EditorMode.editing` target을 selected/playhead subtitle과 reconciliation하고 텍스트 focus 복구는 drag/action end 이후 한 번만 예약한다.
- 플레이헤드 이동은 highlight와 editing cursor를 같은 target으로 동기화해야 한다.
  - 이유: selected subtitle, active playback subtitle, editingTimelineSubtitleID가 따로 움직이면 화면상 하이라이트는 따라오는데 실제 텍스트 커서가 예전 row에 남거나, 반대로 커서만 이동해 segment highlight가 두 개처럼 보인다.
  - 원칙: playhead navigation 로그와 구현은 `selectedSubtitleID`, `activeSubtitleID`, `editingTimelineSubtitleID`, pending transfer target을 한 이벤트에서 보여야 한다. 편집모드에서는 일반모드 sync 알고리즘을 공유하고, 차이는 text focus/session 보존만 둔다.
- 재생 중 inline text focus acquisition은 금지하고, 정지 시점에만 지연 복구한다.
  - 이유: 재생 중 자막 경계 통과마다 text view focus를 다시 잡으려 하면 키보드가 접혔다 올라오거나 playback이 멈칫한다.
  - 원칙: `isPlaying == true` 동안은 stale scrub preview 정리와 active subtitle sync만 수행한다. `isPlaying == false`가 된 뒤 deferred restoration으로 edit target의 커서를 복구한다.
- 키보드 높이 보정은 이미 keyboard-reduced container인지 먼저 판정한다.
  - 이유: iPad software keyboard가 화면 대부분을 차지할 때 container frame이 이미 축소되어 있는데 keyboard height를 한 번 더 빼면 popup available height가 1pt 수준으로 붕괴한다.
  - 원칙: container 대비 keyboard 점유율이 큰 경우에는 container가 이미 keyboard-reduced라고 보고 sanitized keyboard height를 0으로 처리한다. 로그에는 raw/effective keyboard height와 `container_already_keyboard_reduced`를 함께 남긴다.
- 릴리즈 증거는 archive/upload, install/launch, behavior proof를 분리해서 말한다.
  - 이유: TestFlight `VALID`와 connected iPad launch 성공은 배포 가능성 증거이지, 사용자가 보고한 edit-mode UX가 실제로 사라졌다는 증거가 아니다.
  - 원칙: release closeout에는 TestFlight delivery UUID와 install/launch를 남기되, keyboard/popup/playback 회귀는 최신 iPad automation/input 로그와 화면 기록이 있어야 해결 증거로 취급한다.
- 앱 아이콘 후보와 live asset truth를 섞지 않는다.
  - 이유: 후보 PNG/SVG가 여러 개 남아 있으면 다음 턴에서 어떤 아이콘이 실제 반영됐는지 착각하기 쉽다.
  - 원칙: 후보는 `ios/Reports/Snapshots/Branding/`에 참고로 남기고, live truth는 `ios/Taption/Assets.xcassets/AppIcon.appiconset`와 `docs/project_reference/TAPTION_BRANDING.md`의 Current asset-catalog decision만 본다.

### 2026-06-21
- 편집모드 boundary drag는 keyboard preservation을 touch select / timeline navigation보다 먼저 켜야 한다.
  - 이유: `onTouchSelectSegment`나 normal timeline navigation release가 먼저 실행되면 timeline text input registration이 흔들리고, 이후 preservation이 켜져도 이미 `keyboardWillHide`가 예약될 수 있다.
  - 원칙: 자막 길이 조정은 선택 전환이 아니라 편집 세션 안의 boundary 작업으로 취급한다. edit-mode handle drag는 boundary preservation begin -> drag begin -> user navigation guard 순서를 유지하고, 일반 선택 teardown을 타지 않게 한다.
- 키보드 숨김 판정은 화면에 남아 있는 visible `UITextView`만 믿지 않는다.
  - 이유: 자막 편집 커서가 화면 밖으로 밀리거나 row가 remount되면 active/focused registration이 잠깐 사라질 수 있고, 이때 키보드 숨김 버튼이 편집 세션이 없는 것처럼 처리되면 좌/우 이동 같은 refresh 입력 뒤에야 숨김이 되는 증상이 생긴다.
  - 원칙: explicit keyboard hide는 visible text view 상태보다 `EditorMode.editing` session target, pending explicit hide, keyboard retention state를 우선 source of truth로 삼고 로그에도 cursor visibility와 session target을 함께 남긴다.
- 덮치기 / merge / delete popup은 timeline frame 내부 UI가 아니라 editor root overlay로 취급한다.
  - 이유: 키보드가 열린 상태에서 touch-widget frame 안에 popup을 띄우면 video chrome, open button, timeline controls와 겹치고 키보드 safe area를 침범해 전체 UI가 깨진다.
  - 원칙: popup rect는 keyboard height를 제외한 editor root available rect 안에 clamp하고, popup 외부 탭은 cancel로 닫는다. 공간이 부족하면 popup 크기를 줄여도 키보드 영역은 침범하지 않는다.
- 편집모드 재생은 일반모드 playback sync 알고리즘과 동일해야 하며 text focus/session teardown을 유발하지 않는다.
  - 이유: 재생 시작이나 자막 경계 통과 때 selection/focus refresh가 끼면 플레이헤드가 멈칫하거나 편집 커서/키보드 상태가 흔들린다.
  - 원칙: 재생 시작 시 stale scrub preview만 비우고, active subtitle sync는 일반 `PlaybackSubtitleSync` 경로를 공유한다. edit-mode playback 중에는 timeline user navigation, deferred focus cancel, normal transient release가 발생하지 않도록 별도 guard 로그를 남긴다.

### 2026-06-17
- iPad 키보드 사라짐 버그는 지금까지의 focus/retention/UI 패치를 해결 완료로 취급하지 않는다.
  - 실패 기록: `editingTimelineSubtitleID`가 잠깐 nil이어도 special next/prev를 edit navigation으로 유지하는 패치, keyboard retention lock, pending focus transfer 보강, stale blur guard, `UITextView` unregister/dismantle 방어, special button 검정 배경/세로 높이 조정, 상세 로그 추가, connected iPad install/launch proof 모두 실제 사용자 재현에서 키보드 사라짐을 막지 못했다.
  - 이유: 이 패치들은 증상 주변의 flag와 UI를 보강했지만, 실제 iPad에서 어떤 owner가 `UITextView` first responder를 잃게 만드는지, `keyboardWillHide`가 원인인지 결과인지, SwiftUI row remount와 focus callback 순서가 어떻게 엇갈리는지까지 닫지 못했다.
  - 원칙: 다음 키보드 패치는 수정 전 먼저 real-device 재현 로그 타임라인을 확보해야 한다. 최소 로그에는 user action, `textViewDidBeginEditing`/`textViewDidEndEditing`, first responder target, `keyboardWillHide`/`keyboardDidHide`, `editingTimelineSubtitleID`, `selectedSubtitleID`, pending transfer target, keyboard retention state, row mount/unmount가 같은 sequence id로 묶여야 한다.
- focused unit test와 iPad install/launch 성공을 키보드 버그 해결 증거로 보고하지 않는다.
  - 실패 기록: 최근 키보드 관련 테스트와 실기기 설치/실행은 통과했지만, 사용자가 같은 iPad UX에서 즉시 재현했다.
  - 이유: build/install/launch는 앱이 뜨는 증거일 뿐, 한글 소프트웨어 키보드가 열린 상태에서 special 버튼, row 이동, gap 진입, 비디오/터치패드 터치가 섞이는 실제 입력 순서를 검증하지 않는다.
  - 원칙: keyboard bug closeout은 `통과한 테스트`보다 `연결된 iPad에서 사용자가 실패시킨 동일 시나리오가 더 이상 실패하지 않는다`가 기준이다. 그 전까지는 "가설 패치" 또는 "관측성 패치"로만 보고한다.
- 스페셜 버튼 UI 변경은 keyboard teardown 수정과 분리해서 기록한다.
  - 실패 기록: 스페셜 버튼 배경을 검정으로 칠하거나 세로 패널을 키보드 위까지 늘리는 변경은 사용성/시각 영역의 수정이며, 키보드가 사라지는 원인 제거가 아니다.
  - 원칙: UI 배치 변경을 한 턴에서 같이 하더라도 keyboard disappearance root cause 해결로 묶지 않는다. 키보드 상태 변경 owner를 건드린 경우에만 keyboard fix로 분류한다.

### 2026-06-16
- 편집 세션 truth를 여러 boolean/ID/task로 다시 흩뜨리지 않는다.
  - 이유: subtitle editor, timeline inline edit, fast row navigation, keyboard retention, pending focus transfer가 각각 별도 flag로 흩어지면 blur/hide/select 순서가 엇갈릴 때 어떤 상태가 실제 owner인지 즉시 읽을 수 없고, stale blur가 새 편집 세션을 끊는 회귀가 반복된다.
  - 원칙: 선택 세그먼트, 실제 편집 타겟, focus acquisition 상태, keyboard navigation retention은 `EditorMode`의 단일 `EditorEditingSession` 값이 source of truth가 되어야 한다. 새 편집 상태가 필요하면 boolean을 더 만들기보다 session value를 확장한다.
- release/beta 노출 분기는 view에서 직접 `surfaceMode == .beta`로 늘리지 않는다.
  - 이유: public release scope를 유지한 채 internal/admin surface만 숨겨야 하는데, view/popup/action마다 제각각 beta 조건을 넣으면 internal settings, voice tools, export tools, special navigation 같은 cutline이 엇갈린다.
  - 원칙: feature visibility와 surface-specific navigation은 `ProductSurfaceGatingPolicy` 같은 공용 policy owner를 통과시킨다. `supportsInternalBuildControls`와 beta-tool visibility는 같은 뜻이 아니다.
- 장시간 렌더링/진단 루프에서는 `print`를 남기지 않는다.
  - 이유: subtitle video export처럼 frame loop와 writer back-pressure wait loop를 타는 경로에서 stdout `print`가 남아 있으면 릴리즈 콘솔 노이즈가 커지고, 반복 대기 상황에서는 성능/원인 분석 신호도 흐려진다.
  - 원칙: 앱 소스의 production diagnostics는 `OSLog.Logger`로 구조화하고, 반복 루프 로그는 `.debug` 레벨로 낮춘다. 정리 후에는 `rg -n "print\\(" ios/Taption`으로 실제 앱 소스 stdout 호출이 남지 않았는지 확인한다.
- 순수 DTO / text policy / privacy copy accessor는 actor 상태를 소유하지 않는다는 사실을 `nonisolated`로 명시한다.
  - 이유: Swift 6 모드로 갈수록 순수 계산 helper도 표시가 없으면 macro test 또는 background render path에서 main actor-isolation 경고가 커진다. 경고가 많아지면 진짜 UI state race와 단순 accessor 경고를 구분하기 어려워진다.
  - 원칙: mutable UI state는 격리하되, `Sendable` 값 타입의 읽기 accessor, renderer DTO initializer, keyboard/layout policy namespace, export/logging DTO, project/report/result metadata DTO, core subtitle model value, touch/keyboard UX decision policy처럼 actor state가 없는 경로는 `nonisolated`를 붙여 경계가 보이게 한다.
- async test mock에서 `NSLock.lock/unlock`을 직접 호출하지 않는다.
  - 이유: Swift 6 경고 모드에서는 async 함수 내부의 직접 lock/unlock이 "unavailable from asynchronous contexts" 경고를 만들고, optional tuple을 `lock.withLock`에서 바로 반환하면 Swift frontend diagnostic bug까지 밟을 수 있다.
  - 원칙: async mock의 mutable state는 `lock.withLock { ... }` scoped locking으로 감싸되, optional tuple 반환 대신 명시적인 local 변수에 담아 추론 부담을 낮춘다.
- typed accessor를 다시 타입 검사하지 않는다.
  - 이유: `playerLayer`처럼 이미 `AVPlayerLayer` 타입을 반환하는 accessor에 `is AVPlayerLayer`를 쓰면 항상 참인 테스트가 되어 경고만 남고 실제 backing layer 계약을 검증하지 못한다.
  - 원칙: UIKit backing layer 계약은 `view.layer`의 concrete type과 accessor identity를 검증한다.
- 비활성 gesture 경로의 무거운 callback closure를 세그먼트마다 만들지 않는다.
  - 이유: 자막 세그먼트 트랙처럼 화면에 많은 block을 그리는 View에서 현재 release UX상 꺼진 body-drag/long-press move callback을 매 block마다 조립하면 터치 반응 owner의 body가 불필요하게 커지고, 이후 실제 활성 경로와 죽은 경로를 구분하기 어려워진다.
  - 원칙: 꺼진 gesture는 child view 기본 no-op callback으로 흡수하고, 실제 move owner는 boundary-arrow hold처럼 현재 살아 있는 입력 경로에만 남긴다.
- 화면에서 제거된 overlay/window 코드는 no-op 렌더 함수 뒤에 남기지 않는다.
  - 이유: `keyboardNavigationOverlay`처럼 실제 body가 `EmptyView`가 된 뒤에도 별도 `UIWindow`/hit-test bridge와 버튼 View가 남아 있으면, 향후 터치 선점 버그를 재도입하기 쉽고 현재 특수 버튼 owner와 책임이 겹친다.
  - 원칙: release UX에서 제거된 플로팅 overlay는 파일 단위로 삭제하고, 남은 커서/row navigation은 현재 활성 text input navigation controller와 특수 버튼 경로만 소유한다.
- delayed retry / observer / deferred focus owner는 deinit 또는 onDisappear에서 명시적으로 닫는다.
  - 이유: 배너 rootViewController retry, orientation observer, subtitle editor deferred text-focus처럼 정상 경로에서 대부분 회수되는 예약 작업도 owner가 사라질 때 해제 경계가 없으면 프리뷰/테스트 재생성이나 빠른 화면 전환에서 stale callback이 남을 수 있다.
  - 원칙: 이미 cancel/remove/clear helper가 있는 owner는 새 상태를 만들지 말고 deinit/onDisappear에서 같은 helper를 호출해 수명 계약을 코드에 드러낸다.
- AV1 transcode engine을 분리할 때는 visibility를 `public`으로 넓히지 않는다.
  - 이유: ReaderWriter/ImageGenerator/VLC fallback은 서비스 facade의 내부 구현 세부사항이고, config DTO와 C callback pointer lifecycle을 외부 API처럼 열면 cancel/failure-context 계약과 retain/release 소유권이 퍼진다.
  - 원칙: 파일은 나누되 module-internal 경계에 머물게 한다. 특히 CLibVLC callback과 `Unmanaged` pointer context는 별도 분리 시에도 retain/release와 `Task.isCancelled` polling 경로를 같이 검증한다.

### 2026-06-15
- 자막편집모드의 위/아래 플로팅 내비게이션은 매 탭마다 실제 `UITextView` 포커스를 즉시 갈아끼우면 안 된다.
  - **이유**: 빠른 연타 중 이전 row의 `resign/unregister/blur`와 새 row의 `becomeFirstResponder`가 SwiftUI row 재생성과 겹치면, focus-retention shield가 비는 짧은 구간에 편집모드가 `.normal`로 내려가거나 키보드만 사라진 dead-touch 상태가 된다.
  - **원칙**: 내비게이션은 무음 세그먼트를 포함한 gap-inclusive index cache로 즉시 선택/편집 owner만 바꾸고, 실제 텍스트 포커스 획득은 마지막 target에만 짧게 지연 적용한다. active edit row와 forced text focus target은 별도 상태로 유지한다.
- 자막편집모드에서 하단 자막세그먼트 본문을 드래그하면 길이 조정/다이아몬드/전체 이동이 아니라 viewport pan만 해야 한다.
  - **이유**: 편집모드에서 세그먼트 본문이 기존 body move 또는 boundary handle gesture와 동시에 살아 있으면, 사용자는 터치패드처럼 좌우로 탐색하려는 입력을 했는데 자막 길이나 이동 preview가 개입해 편집 세션이 흔들린다.
  - **원칙**: `editingSubtitleID != nil` 동안 subtitle-track segment surface drag는 touchpad/global-canvas pan과 같은 경로로만 보낸다. 이 상태에서는 direct boundary editing, diamond handles, whole-segment body move gesture를 비활성화하고 기존 global canvas drag는 별도 owner로 유지한다.
- AV1 HEVC 변환 결과는 외부 폴더를 직접 export target으로 삼지 말고, app temp compatibility 폴더에서 먼저 완성한 뒤 원본 옆 `_HEVC` sibling 파일로 best-effort 복사한다.
  - **이유**: security-scoped file import는 보통 source file 읽기 권한만 안정적으로 보장하므로, 처음부터 원본 폴더를 export destination으로 잡으면 AVAssetExportSession / reader-writer transcode 전체가 권한 에러로 실패할 수 있다. 반면 temp 폴더에서 변환을 마치고 나면 편집 세션은 그 결과를 바로 열 수 있고, 원본 옆 저장은 후속 copy 단계에서 실패해도 편집 흐름을 깨지 않는다.
  - **원칙**: AV1 계약은 항상 `temp export -> editor load -> optional same-folder _HEVC copy` 순서로 유지한다. sibling copy는 충돌 시 `_HEVC_1`, `_HEVC_2` 식으로 넘버링하고, 복사 실패는 로그로만 남기며 edit session 자체는 성공으로 유지한다.
- AV1 HEVC 변환의 active state와 fallback 임시 파일은 caller가 아니라 각 transcode run이 소유해야 한다.
  - **이유**: `activeExportSession` / `activeOutputURL`이 성공 뒤에도 남거나, AVFoundation 실패 후 fallback 준비 중 partial output cleanup이 분기별로 흩어지면 이후 cancel, failure logging, temp cleanup이 stale state를 기준으로 동작한다. 또한 VLC/ImageGenerator fallback을 `Task.detached`로 실행하면 부모 task cancellation이 내부 `Task.isCancelled` 체크에 전달되지 않아 사용자가 취소해도 인코딩 루프가 계속 돌 수 있다.
  - **원칙**: transcode 시작/종료에서 active state를 스코프하고, fallback 전 partial output 삭제는 공통 helper로 처리한다. 최상위 transcode가 성공하지 못하면 현재 active output 파일도 버린다. software fallback은 부모 task context 안에서 실행하며, audio finalize가 끝나지 못하면 `videoOnlyOutputURL`을 즉시 삭제한다. progress polling task는 cancel만 하지 말고 종료까지 join한다. iOS 18 이상에서는 `AVAssetExportSession.export(to:as:)`, `states(updateInterval:)`, `AVAssetImageGenerator.image(at:)`를 우선 사용한다.
- AV1 HEVC 변환 최종 실패 로그는 마지막 fallback 실패 원인을 source of truth로 삼아야 한다.
  - **이유**: Direct/Composition 실패 뒤 ReaderWriter, ImageGenerator, VLC fallback까지 진행한 경우 `lastFailureContext`가 이전 AVFoundation 실패로 남으면 최종 `av1_transcode_completed` 로그가 실제 마지막 실패 원인을 숨긴다.
  - **원칙**: retry event를 emit하는 모든 fallback catch와 최종 VLC catch는 일반 `Error`를 `AV1HEVCTranscodeFailureContext`로 기록한 뒤 다음 단계로 넘어가거나 throw한다.
- Luma `.lfpackage`처럼 원본 미디어를 포함하는 패키지는 전체 비디오와 전체 ZIP을 동시에 `Data`로 만들지 않는다.
  - **이유**: `Data(contentsOf:)`로 비디오를 통째로 읽은 뒤 다시 ZIP 전체를 `Data`로 조립하면 대용량 DJI/ProRes/AV1 원본에서 원본 크기 이상의 allocation spike가 즉시 발생하고, iPadOS가 편집 세션을 OOM으로 종료할 수 있다.
  - **원칙**: 작은 archive JSON만 메모리에 두고, 미디어 payload는 CRC/size 계산과 파일 쓰기를 chunk 단위로 수행한다. 실패하면 partial package를 즉시 삭제하고, package 포맷은 더미 비디오 기반 focused test로 검증한다.
- Luma 프로젝트 파일 IO는 `ContentViewModel` actor에서 직접 실행하지 않는다.
  - **이유**: 기존 프로젝트 복제/검사/자막 주입과 `.lfpackage` ZIP 패키징은 동기 파일 IO와 CRC 계산을 포함하므로, MainActor를 상속한 `Task` 안에서 직접 실행하면 편집 화면 터치/키 입력이 멈출 수 있다.
  - **원칙**: 뷰모델은 입력값 캡처와 UI 상태/로그 갱신만 맡고, Luma 파일 작업은 `nonisolated` helper로 분리한다. Luma preparation task는 뷰모델이 소유/취소하고, ZIP writer는 시작 전과 chunk loop마다 cancellation을 확인해 취소된 작업이 대용량 파일을 끝까지 쓰지 않게 한다.
- Waveform/VAD shared extraction은 외부 loader task 취소와 in-flight memoizer task 취소를 분리해서 생각하지 않는다.
  - **이유**: 사용자가 파일을 빠르게 바꾸거나 화면을 떠난 뒤 외부 loader task만 취소되면, memoizer 안의 shared extraction task가 계속 돌아 CPU를 점유하거나 취소된 결과가 cache에 저장될 수 있다.
  - **원칙**: memoizer는 shared extraction마다 waiter token을 갖고, 취소된 waiter를 즉시 해제한다. 마지막 waiter가 사라지면 shared task를 cancel하고, cancel된 waiter가 받은 결과는 cache에 저장하지 않는다.
- 음성 스크립트 녹음 export/mixdown은 AVFoundation 콜백 API를 새로 감싸지 않는다.
  - **이유**: `exportAsynchronously`를 `withCheckedThrowingContinuation`으로 감싸면 deprecated API warning뿐 아니라 non-Sendable `AVAssetExportSession` / `FileManager` 캡처 경고가 생기고, cancellation과 partial output cleanup이 분기 밖으로 새기 쉽다.
  - **원칙**: mixdown은 `asset.load(.duration)`과 `exportSession.export(to:as:)` async API를 사용한다. copy/export 실패 또는 cancellation은 생성한 export directory와 partial mixdown 파일을 정리하고, 단순 mixdown 실패만 기존처럼 개별 녹음 파일 export 성공으로 남긴다.
- 음성 스크립트 녹음 export는 fire-and-forget `Task.detached`로 방치하지 않는다.
  - **이유**: SRT 저장 직후 녹음 파일 복사/mixdown을 task handle 없이 시작하면 모델 deinit, 새 저장, 화면 전환에서 취소할 owner가 없고 automation logger closure가 필요 이상으로 오래 살아남을 수 있다.
  - **원칙**: `ContentViewModel`이 background export task handle을 소유하고, 새 save/export 또는 deinit에서 이전 task를 cancel한다. 취소된 background file work는 실패 로그로 남기지 않는다.
- 비디오 import metadata 추출은 동기 `AVMetadataItem` value 프로퍼티로 되돌리지 않는다.
  - **이유**: `metadata(forFormat:)`, `stringValue`, `numberValue`, `dateValue`, `dataValue`, `value` 동기 접근은 최신 SDK에서 deprecated warning을 만들고, 큰 카메라 파일 import 중 메타데이터 로드 시점이 UI 반응성과 섞이기 쉽다.
  - **원칙**: format metadata는 `asset.loadMetadata(for:)`로 수집하고, 카메라/위치/녹화일/timecode 값은 기존 태그 필터를 먼저 통과한 아이템에 대해서만 `AVMetadataItem.load(...)`로 읽는다. raw `value` fallback은 correctness 보존용 최후 단계로만 둔다.
- burned subtitle beta export도 AVFoundation 콜백 export/status polling으로 되돌리지 않는다.
  - **이유**: `exportAsynchronously`, `status`, `error` 직접 접근은 callback lifecycle과 progress task cleanup을 분리해 cancellation/failure reason을 흩뜨리고 최신 SDK warning을 다시 만든다.
  - **원칙**: export는 `export(to:as:)`로 await하고 progress는 `states(updateInterval:)` stream을 별도 task로 소비한 뒤 export 종료 시 반드시 cancel/join한다. video track geometry와 duration은 composition 생성 전에 `load(...)`로 가져온다.
- feasibility probe는 raw async export error를 밖으로 던지지 않는다.
  - **이유**: `AVAssetExportSessionFeasibility.exportCompatibilityProof`처럼 capability report를 반환하는 owner는 async `export(to:as:)`의 throw를 그대로 올리면 기존 `.exportFailed` report 계약이 깨진다.
  - **원칙**: probe export는 `do/catch`로 감싸 실패를 `.exportFailed` report로 접고, export session / writer feasibility의 geometry metadata는 probe/composition 진입 시 `AVAssetTrack.load(...)`로 한 번에 가져와 중복 sync 접근을 남기지 않는다.
- AVFoundation test fixture의 writer state는 `@Sendable` 콜백 로컬 var로 두지 않는다.
  - **이유**: `requestMediaDataWhenReady` 테스트 fixture에서 `AVAssetWriter`, `AVAssetWriterInput`, pixel buffer adaptor뿐 아니라 `frame` / `didFinish` 같은 진행 상태를 클로저 로컬 캡처로 두면 Swift 6 concurrency 경고가 반복되고, 실제 writer queue가 상태 owner라는 사실도 코드에 드러나지 않는다.
  - **원칙**: tiny video fixture는 serial writer queue에서만 접근되는 `@unchecked Sendable` context가 writer/input/adaptor와 frame 진행 상태를 함께 소유하게 하고, 테스트 본문은 pixel buffer 생성과 report assertion에 집중시킨다.
- microphone permission은 iOS 18 target에서 `AVAudioSession` fallback을 되살리지 않는다.
  - **이유**: Taption의 current public target은 iOS/iPadOS 18.0이라, iOS 17 미만 fallback은 지원 범위를 넓히지 않으면서 deprecated `recordPermission/requestRecordPermission` warning만 되살린다.
  - **원칙**: speech permission owner는 `AVAudioApplication.shared.recordPermission`과 `AVAudioApplication.requestRecordPermission`만 사용하고, 하위 OS fallback이 필요해지는 제품 결정은 `docs/project_reference/COMPATIBLE_DEVICES.md` 변경과 함께 별도 승인받는다.
- hidden system bridge는 deprecated UI toggles를 직접 만지지 않는다.
  - **이유**: volume bridge처럼 실제 화면에 노출되지 않는 `MPVolumeView`에서 route button을 끄기 위해 `showsRouteButton`을 만지면, 기능 이득 없이 deprecated warning만 남는다.
  - **원칙**: 숨겨진 시스템 bridge는 필요한 slider/control만 사용하고, orientation 갱신도 iOS 18 target에서는 root view controller의 `setNeedsUpdateOfSupportedInterfaceOrientations()` 경로만 유지한다.
- 자막 에디터 무음 세그먼트(Gap) 행의 "add, sub, del" 메뉴(버튼) 유지 및 UI/UX 구조 보존
  - **이유**: 무음 세그먼트(Gap) 행에서의 키보드 유지 문제를 해결하려는 과정에서, `SubtitleEditorRowView.swift`의 `body`를 `subtitleRow` 단일 레이아웃으로 강제 통합하면서 무음 행 전용 레이아웃인 `silenceRow`가 소멸하였고, 이에 포함되어 있던 "Split" (sub), "Add" (add), "Delete" (del) OutlineButton 메뉴가 모두 사라지는 부작용이 유발되었습니다.
  - **원칙**: 사용자가 지시하지 않은 UI/UX 수정(특히 기존의 명시적인 버튼 레이아웃 변경)은 지양하고, 무음 세그먼트와 일반 자막 세그먼트의 조건부 분기(`Group { if segment.isGap { silenceRow } else { subtitleRow } }`)를 엄격히 유지해야 합니다.
- 무음 세그먼트(Gap)의 일반 세그먼트 수준 완전 대칭화(일반 세그먼트 취급)
  - **이유**: 기존에는 무음 세그먼트가 텍스트를 갖지 않는 특성 때문에, 여러 편집 가능 여부 판단(`editableSubtitle`, `hasEditableSubtitleID`), 트랙패드 타겟팅(`TimelineTrackpadEditTarget`), 재생헤드 싱크 가드(`syncPlaybackState`), 인접 네비게이션 가드(`selectAdjacentSubtitleSegment`) 등에서 `isGap` 또는 `!isGap` 필터로 강제 배제되었습니다. 이로 인해 무음 세그먼트에 진입하거나 선택하는 순간 focus 유실 blur 이벤트가 연동되면서 키보드가 강제로 Resign되고 세션이 먹통이 되는 회귀 현상이 발생했습니다.
  - **원칙**: 무음 세그먼트도 타임라인 및 에디터 상에서 일반 자막 세그먼트와 100% 동일하게 탐색, 편집 선택, 포커스 유지의 정식 주체로 취급하기 위해, 관련된 모든 `!isGap` 필터링 및 조기 차단(Guard) 로직을 소스 코드에서 완전히 걷어내어 대칭적 세션 수명을 보장합니다.
- AV1 VLC Player 탐색 시 미리보기 썸네일 실시간 갱신 최적화
  - **이유**: libVLC 미디어 오픈(`SwiftVLC.Media(url:)`)은 무거운 파일 파싱 및 demux 연산을 백그라운드 스레드에서 수행하므로, 썸네일 요청마다 새로운 미디어 인스턴스를 매번 재생성하면 3~4초 이상의 오버헤드와 타임아웃(4초)이 유발되어 드래그나 시크 시 썸네일 미리보기가 첫 장에 그대로 고착되는 버그가 있었습니다.
  - **원칙**: `ContentViewModel` 내에 영속적인 `av1SoftwarePreviewMedia` 캐시 인스턴스를 두고, 미디어 구성 시점에 단 1회만 초기화한 뒤 썸네일 추출 태스크에서 이를 전량 재사용(Reuse)함으로써, 탐색 및 탭 점프 시 썸네일 로딩 속도를 100ms 이내로 단축해 미리보기가 실시간으로 갱신되도록 제어합니다.
- 자막 에디터 모드 및 자막세그먼트 편집 모드에서의 롤백/플리커 버그 해결
  - **이유**: 무음 세그먼트(Gap)는 포커스를 가질 수 있는 텍스트 뷰가 없어, 다음/이전 세그먼트로 네비게이션 시 `completeSubtitleEditorTransferIfNeeded`가 비동기적으로 실행되지 못해 `pendingSubtitleEditorTransferTargetID` 가 해소되지 않고 락 상태로 lingering하였습니다. 이로 인해 비동기 텍스트 뷰 unregister/blur 및 keyboard retention release 타이머가 기동하며 에디터 모드가 풀리거나 롤백되는 현상이 유발되었습니다.
  - **원칙**: `beginSubtitleTextEditingCommon` 진입 시점 혹은 그 과정에서 무음 세그먼트(Gap) 임을 감지하면, 텍스트 포커스 획득 단계가 없으므로 수동으로 즉시 `completeSubtitleEditorTransferIfNeeded`를 명시적 호출하여 포커스 전이 락을 선제 해제함으로써 롤백 레이스를 원천 차단합니다.
- AV1 VLC Player 편집 모드 썸네일 미리보기 구현
  - **이유**: AV1 소프트웨어 플레이백 모드에서는 재생 중이 아닐 때 또는 드래그 시 libVLC의 프레임 스텝 업데이트가 정체되거나 화면이 먹통이 되어 편집/일시정지 상태에서 썸네일 미리보기가 제대로 렌더링되지 않았습니다.
  - **원칙**: `requestAV1SoftwarePreviewThumbnail` 메소드를 이전의 비동기 썸네일 생성 파이프라인으로 복구하여 `SwiftVLC.Media.thumbnail(...)`를 통해 캐시 이미지를 생성하게 하고, `VideoPlayerPanelView` 렌더링 시 재생 중이 아니고(`!isPlaying`) 미리보기 이미지가 존재할 때 이를 비디오 컨텐츠 박스 비율에 맞춰 aspect-fit 오버레이 렌더링하도록 뷰 레이아웃을 보강하여 시각적 반응 속도를 대폭 높입니다.
- SwiftVLC AV1 재생 복구 및 SwiftUI 레이아웃/키보드 애니메이션에 의한 렌더링 프리즈 해결
  - **이유**: SwiftVLC의 `VideoView`는 SwiftUI `UIViewRepresentable` 구조로 작성되어 있어, 레이아웃 변경이나 키보드 애니메이션 등으로 인해 뷰 계층이 갱신(recreate)될 때마다 libVLC의 OpenGL/Metal 드로어블 컨텍스트가 해제되고 재구성(rebind)되는 부작용이 유발되어 화면이 일시적으로 얼어붙거나 버벅임이 발생합니다.
  - **원칙**: `SwiftVLC.Player`에 `UIHostingController`를 활용한 persistent view associated object(`persistentVideoView`)를 구성하여, 드로어블 렌더링 컨텍스트를 최초 1회만 바인딩하고 재사용함으로써 불필요한 OpenGL 컨텍스트 해제 및 재할당 연산 비용을 완전히 회피하여 재생 및 드래그 동작을 부드럽게 유지합니다.
- AV1 Native Software Playback 비디오 화면 출력 먹통 및 검은 화면(Blank Screen) 이슈 해결
  - **이유**: 하드웨어 AV1 디코더가 없는 기기(M1/M2 iPad 등)에서 dav1d 기반 소프트웨어 디코딩 시, 비디오 재생 화면이 검게 나오는 원인은 세 가지였습니다.
    1. **Sequence Header 누락**: MP4 컨테이너의 AV1 트랙은 해상도, 프로필 등 디코더 초기화용 시퀀스 헤더를 `av1C` (Codec Configuration Box)에 저장합니다. `AVAssetReader`가 반환하는 샘플 버퍼 데이터에는 이 헤더가 제외되므로 디코더가 프레임을 해독하지 못합니다.
    2. **비동기 트랙 로드**: iOS 15 이상에서 URL로부터 새 `AVAsset`을 생성해 곧바로 `tracks(withMediaType:)`를 동기 호출하면 빈 배열이 반환될 수 있어 Demuxer가 비디오 트랙을 찾지 못합니다.
    3. **디스플레이 레이어 동기화**: `AVSampleBufferDisplayLayer`에 프레임을 수동 주입할 때 타임스탬프 동기화 옵션(`kCMSampleAttachmentKey_DisplayImmediately`)이 설정되지 않으면 레이어가 재생 제어 클럭에 맞춰 대기하다 프레임을 그리지 않습니다.
  - **원칙**:
    1. `NativeAV1Player` 생성 시 `masterPlayer.currentItem?.asset`의 이미 로드된 에셋 인스턴스를 추출 및 재사용하여 트랙 동기화 문제를 우려 없이 해결합니다.
    2. 첫 번째 샘플 버퍼의 포맷 설명(`CMFormatDescription`)에서 `av1C` 확장 데이터를 추출하고, 앞 4바이트 헤더를 건너뛴 `configOBUs` (Sequence Header OBU)를 디코딩 루프 시작 전 `dav1d_send_data`에 먼저 입력하여 디코더 상태를 올바르게 초기화합니다.
    3. `AV1SampleBufferDisplayUIView.display(_:)`에서 CMSampleBuffer를 생성한 후 `kCMSampleAttachmentKey_DisplayImmediately` 속성을 `kCFBooleanTrue`로 명시 설정하여 렌더러가 프레임을 즉시 표시하게 보장합니다.
- AV1 소프트웨어 디코더 재생/탐색 성능 최적화 및 메인 스레드 블록 방지
  - **이유**: CADisplayLink 주기에 맞춰 프레임 패킷을 읽어오고(`AVAssetReader.copyNextSampleBuffer`) dav1d로 프레임을 디코딩하는 작업을 메인 스레드에서 동기적으로 처리하면, CPU 디코딩 연산량이 프레임 렌더링 시간 예산(예: 16.6ms)을 초과하여 심각한 UI 버벅임과 프레임 드랍을 유발합니다. 또한 드래그나 탐색 시 초고속으로 Seek 요청이 밀려들면 백그라운드 큐에 수십~수백 개의 무거운 디코딩 작업이 정체되어 화면이 정지된 것처럼 얼어붙습니다.
  - **원칙**:
    1. 비디오 패킷 추출 및 프레임 디코딩 연산을 메인 스레드에서 완전히 분리해 사용자 인터랙티브 등급의 전용 직렬 백그라운드 큐(`decodeQueue`)에서 비동기 처리합니다.
    2. 메인 스레드에는 디코딩된 프레임들을 담는 thread-confined 버퍼 큐(`decodedFramesQueue`)를 두어 백그라운드에서 디코딩 완료된 `CVPixelBuffer`들을 순차 적재합니다. Swift 컴파일러의 Actor-Isolation 경고를 예방하기 위해, 뮤터블 제어 상태(`currentSeekSequence`, `isDecoding`, `decodedFramesQueue`)는 `@unchecked Sendable` 프로토콜을 따르는 `NativeAV1PlayerState` 클래스로 격리하고 `NSLock`으로 보호합니다.
    3. 재생(DisplayLink) 시 메인 스레드는 메트로놈 역할만 수행하며, 버퍼 큐가 부족할 때 백그라운드 큐에 비동기 디코딩 작업(`triggerDecodeIfNeeded`)을 요청합니다. 연산 지연을 예방하기 위해 dav1d 초기화 설정을 기기 성능 프로필(`DeviceResourceManager.currentProfile()`)에 맞춰 동적으로 할당합니다. 고성능(M1/M2/M3 iPad 등) 기기는 12개 프레임/타일 스레드와 36프레임 선행 버퍼, 일반 기기는 8개 스레드와 24프레임 버퍼, 저사양/온도 스로틀링 시에는 4개 스레드와 16프레임 버퍼로 제어하여 성능을 쥐어짜면서도 발열/메모리 균형을 유지합니다.
    4. 재생헤드 이동(Seek) 시에는 백그라운드 작업 시작 및 작업 중간에 일련번호(`currentSeekSequence`) 유효성을 검사해 새로운 Seek이 발생하면 이전 작업을 즉시 중단(Early Return)하여 백그라운드 큐의 백로그 누적을 원천 차단합니다.
    5. 초기 시작 시 비디오 트랙을 찾지 못해 검은 썸네일로 멈춰있는 현상을 방지하기 위해, `ContentViewModel`에서 비동기 로드를 끝마친 `loadedAVAsset`을 Demuxer 생성 시 전달받아 트랙을 즉시 식별 및 Seek-to-0를 완료하게 설계합니다.

### 2026-06-14
- 잼민이 협업 상태는 root `ACK`와 worker `WORKING`을 분리해서 확인해야 한다.
  - 이유: worker/team 대화에 패킷이 배달되어도 root conversation에 `WORKING`만 올라오고 `ACK`가 없으면 사용자는 잼민이가 일감을 받은 사실을 명확히 볼 수 없다. 이 상태를 정상 협업으로 보고하면 “잼민이가 논다”는 오판과 실제 라우팅 장애가 섞인다.
  - 원칙: `docs/agent_communication/scripts/jammini_watchdog.sh --ack-probe`에서 `root_ack_protocol=ok`와 worker receipt가 같이 보여야 정상이다. root에 non-ACK signal만 있으면 broken route로 보고, 덱스는 파일 handoff를 직접 검토해 relay하되 live 협업이라고 주장하지 않는다.
- 자석 off여도 무음 세그먼트 1개를 닫아 자막 경계에 붙이는 attach는 유지해야 한다.
  - 이유: 사용자가 일반 magnet snap은 끄더라도 `[자막][무음][자막]` 구조에서 gap을 정확히 닫거나 gap을 넘겨 붙이는 의도 자체는 여전히 유효하다. 이 attach까지 같이 꺼버리면 1프레임 gap이 남거나, 무음 경계를 넘긴 뒤에도 자막이 경계에 붙지 않아 기대한 “붙이기” 동작이 깨진다.
  - 원칙: 일반 magnet snap과 single-gap-close attach를 분리한다. `enableMagnetSnapping == false`여도 `singleGapAttachmentFrameIfNearOneGapClose`와 exact gap attachment는 유지하고, 대신 일반 subtitle/playhead/VAD magnet snap만 비활성화한다. 무음 1개를 닫는 경우 popup suppression은 그대로 유지한다.
- floating `<-` / `->` 커서 버튼은 커서가 텍스트 처음/끝에 있어도 편집모드를 종료하면 안 된다.
  - 이유: 좌/우 커서 이동은 버튼 touch lifecycle이 `begin/endKeyboardNavigationInteraction`을 소유한다. 액션 함수 안에서 즉시 `endKeyboardNavigationInteraction`을 호출하면, 커서가 더 이상 움직이지 않는 경계 상황에서 UIKit resign 방어막이 touch-ended 전에 풀려 자막세그먼트/자막에디터 편집모드가 `.normal`로 내려갈 수 있다.
  - 원칙: left/right 액션은 커서 이동만 시도하고 interaction 종료는 floating button touch-ended callback에 맡긴다. `moveCursorLeft/Right == false`는 edit exit 신호가 아니다.
- floating 위/아래 이동 직후 늦게 도착한 `keyboardWillHide`는 새 텍스트 focus가 살아 있으면 무시한다.
  - 이유: 이전 row의 `resignFirstResponder`가 예약한 keyboard-hide notification이 새 row의 `becomeFirstResponder` 이후 뒤늦게 들어오면, pending transfer와 navigation source가 이미 비어 있어 software keyboard hide key처럼 오판될 수 있다.
  - 원칙: `shouldDismissEditingOnSoftwareKeyboardHide`는 `isSubtitleEditorTextFocused` 또는 `isTimelineSubtitleTextFocused`가 true이면 false를 반환한다. 실제 키보드 숨기기 버튼으로 편집 종료하는 계약은 텍스트 focus가 사라진 상태에서만 허용한다.
- 자막세그먼트 이동모드 커서는 드래그 방향의 segment edge를 기준으로 표시한다.
  - 이유: 이동모드 자체가 안정화된 상태에서 커서를 항상 start frame에 두면 오른쪽 이동 시 사용자는 자막의 왼쪽 끝을 끌고 있는 것처럼 느낀다. 반대로 커서를 길이/재정렬 결과에 묶으면 긴 자막에서 이동 거리가 왜곡되어 보인다.
  - 원칙: 왼쪽으로 이동할 때 커서는 이동 대상의 왼쪽 시작점, 오른쪽으로 이동할 때 커서는 이동 대상의 오른쪽 끝점에 둔다. 실제 reorder/snap/pause-lock 동작은 건드리지 말고 cursor frame 계산만 방향별 leading/trailing edge로 분리한다.
  - 재발 방지: `singleEdgeMove` release commit은 raw finger frame이 아니라 화면에 표시한 `segmentMoveInsertionCursorFrame`을 source of truth로 사용한다. 손가락이 이전 row 내부에 있어도 빨간 점선이 그 row 끝에 표시되면 commit도 그 끝 경계에 들어가야 하며, raw frame으로 재계산하면 한 row 더 왼쪽으로 건너뛴다.
- 무음 구간(Gap) 닫기 드래그 시 덮어쓰기 팝업 억제 및 강제 자석 결합 보장
  - 이유: 자막 화살표(Single Edge)를 드래그해서 무음 구간을 닫을 때, 손가락이 인접 자막 내부로 더 길게 침범하더라도 자막이 겹쳐서 덮어쓰기 팝업이 뜨지 않아야 하고, 자석처럼 딱 붙는 결과(0프레임 Gap)로만 고정되어야 한다.
  - 원칙: `resolvedSingleEdgeOverwriteAdjustment`에서 무음 구간이 존재하는 경우에 한해, 드래그 위치 `targetFrame`이 인접 자막 경계(`previousRange.endFrame` 또는 `nextRange.startFrame`)를 넘어서는 드래그 입력일 때는, `gapClosingAttachmentAllowed` 판정과 관계없이 한계선(`lowerFrame`, `upperFrame`)을 해당 경계선 프레임으로 즉시 강제 클램핑한다. 이를 통해 1프레임 무음구간이 남거나 덮어쓰기 팝업이 뜨는 현상을 원천 방지한다.
- 자막 세그먼트 전체 이동모드(`.singleEdgeMove`) 릴리즈 시 선택 화살표와 이동 방향에 따른 targetFrame 정렬 일치화
  - 이유: 화살표를 꾹 누르는 이동 모드 시, 릴리즈 시점의 최종 프레임(`finalTargetFrame`)은 이동 방향에 따라 다르게 매핑(왼쪽 이동 시 startFrame, 오른쪽 이동 시 endFrame)되므로, 선택한 화살표(edge)에 맞춰 시작 프레임 또는 끝 프레임으로 바르게 타겟을 정렬해주어야 리오더링 및 이동 시 심각한 시간 밀림 부작용이 유발되지 않는다.
  - 원칙: `finishBoundaryDrag` 시점에는 `segmentMoveInsertionCursorRange`를 활용하여 `edge == .start` 이면 `startFrame`을, `edge == .end` 이면 `endFrame`을 `finalTargetFrame`으로 사용함으로써 어떤 화살표를 누르고 드래그하여 이동하더라도 동일하고 정상적인 이동 동작이 일어나도록 보장한다.
- 자막/무음 세그먼트 편집 및 탐색 시, 무음 세그먼트(Gap) 진입 시 키보드 해제 방지 및 탐색 대상 포함
  - 이유: 기존에는 무음 세그먼트(isGap == true)를 텍스트 편집이 불가능한 대상으로 보고 인접 세그먼트 탐색 시 스킵(adjacentEditableSubtitleID에서 Gap 필터링)했었다. 이로 인해 타임라인 탭, 재생헤드 이동 등으로 selectedSubtitleID가 무음 세그먼트가 되면, UITextView Focus 해제(blur)와 함께 focus transfer target이 지정되지 않아 키보드가 그대로 내려가며 편집 모드에서 이탈하는 현상이 유발되었다.
  - 원칙: 무음 세그먼트도 탐색 및 편집 세션의 유효한 일원으로 포함하여 `adjacentEditableSubtitleID` 탐색 시 스킵하지 않는다. 또한, 편집 중 selectedSubtitleID가 변경될 때는 UITextView focus 해제 전에 선제적으로 `prepareTextEditingTransferIfNeeded(to:)`를 호출해 keyboard retention을 활성화함으로써, 텍스트 입력창이 없는 무음 세그먼트로 이동하더라도 키보드가 유휴 상태로 계속 유지되도록 보장한다.


### 2026-06-13
- 핫픽스로 들어간 외부 리소스 플레이어/타이머/장기 Task는 ViewModel/UI에 직접 누적하지 말고 lifecycle owner를 분리한다.
  - 이유: SwiftVLC/libVLC player, StoreKit transaction stream, CADisplayLink, Timer, AVAudioEngine 같은 리소스는 SwiftUI state와 달리 명시적 stop/cancel/invalidate가 필요하다. ViewModel extension에 임시로 붙이면 deinit에서 빠뜨리기 쉽고, helper가 자기 자신을 강하게 잡는 retain cycle도 생긴다.
  - 원칙: third-party player는 dedicated controller가 소유하고, `ContentViewModel.deinit`은 모든 long-running Task를 cancel한다. `CADisplayLink` target은 weak proxy를 사용하고, 반복 Timer는 `onDisappear`에서 반드시 invalidate한다. 긴 audio sample-buffer loop는 `autoreleasepool`로 frame/sample 단위 임시 객체를 배출한다.
- Admin Mode 기본값은 앱 실행/새 모델 세션에서 항상 disabled이고, 내부 채널과 admin 활성 상태를 절대 동일시하지 않는다.
  - 이유: `channel == .internalBuild`를 admin fallback으로 쓰면 앱 실행 직후 설정 footer에 `Admin Mode` 메뉴가 노출되어 App Store/release surface와 내부 테스트 surface가 섞인다.
  - 원칙: `AppEnvironment.isInternalBuild`는 `channel == .internalBuild && adminModeOverride == true`일 때만 true다. `supportsInternalBuildControls`는 secret activation/내부 샘플 광고처럼 채널 특성이 필요한 곳에만 쓰고, Settings/Admin UI 노출에는 쓰지 않는다. release/App Store 채널은 override가 실수로 true가 되어도 admin surface가 열리면 안 된다.
- 무음 세그먼트 1개만 덮는 boundary drag release는 덮치기 popup을 띄우면 안 되고, gap만 삭제한 뒤 현재 자막이 그 길이만큼 늘어나서 인접 자막 경계에 붙는 것으로 끝나야 한다.
  - 이유: 타임라인 경계 드래그는 `timelineSubtitles` 기준으로 preview되고, release 직전에는 frame smoother가 직전에 잠깐 넘겼던 1프레임 overwrite 후보를 붙잡고 있을 수 있다. 이 상태에서 사용자가 손가락을 gap 끝으로 되돌린 뒤 뗐더라도 stale overwrite frame을 그대로 쓰면 “무음 1개만 덮음”이 실제 자막 overwrite로 오판되어 popup이 다시 열린다.
  - 원칙: release 시 최종 판정은 preview용 smoothed frame보다 사용자의 실제 손가락 마지막 frame을 우선해야 한다. raw release가 single-gap close이거나 gap 경계에서 1-4프레임 정도 흔들린 near-boundary close라면 popup을 억제하고 gap 삭제 + 자막 확장만 커밋한다. popup은 실제 다음/이전 자막까지 명확히 깊게 겹친 경우에만 허용한다.
  - 재발 방지: popup 판단뿐 아니라 `finishSubtitleBoundaryDrag` / `updateSubtitleBoundaryDrag` / direct ViewModel adjust 경로도 같은 single-gap-close target 보정을 통과해야 한다. UI track이 gap row를 보고 있어도 ViewModel source가 real subtitle 배열만 들고 있으면 near-boundary frame이 다음 자막 trim/overwrite로 새어 나간다.
  - 재발 방지: UI track에 explicit gap row가 있는 `[자막][무음][자막]` 케이스는 merge proposal resolver가 gap row를 제거하기 전에 차단해야 한다. 드래그 frame이 즉시 이웃 자막 내부까지 들어와도 gap 반대편 경계로 magnet snap만 하고 popup 후보를 만들지 않는다.
- 자막세그먼트 편집모드의 keyboard lift는 panel 안쪽 padding이 아니라 `subtitleSegmentsWidgetFrame` 자체를 올리는 frame-level 이동이어야 한다.
  - 이유: 고정 widget frame 안에 bottom padding만 넣으면 iPad 키보드가 올라와도 실제 자막세그먼트 패널 위치가 그대로 남아 키보드에 가려질 수 있다.
  - 원칙: 편집 중 keyboard height가 잡히면 `KeyboardNavigationOverlayPolicy`에서 계산한 lifted frame을 subtitle segments widget 배치 단계에 적용한다.
  - 추가 원칙: "자막세그먼트가 키보드 바로 위"는 패널 전체 하단이 아니라 실제 subtitle track 하단이 키보드 top에 붙는다는 뜻이다. `SubtitleSegmentsPanelLayoutMetrics.trackHeight`를 기준으로 올리고, 글로벌 캔버스/터치패드 영역은 편집 중 키보드 뒤에 가려져도 된다.
- 자막세그먼트 편집모드와 자막에디터 편집모드의 keyboard UX를 다시 섞지 않는다.
  - 이유: timeline inline edit(자막세그먼트 편집모드)는 사용자가 수정 중인 세그먼트가 키보드 바로 위에 있어야 하고, subtitle editor row edit(자막에디터 편집모드)는 화면이동 없이 키보드만 떠야 한다. 둘 다 text focus라는 이유로 같은 lift 조건에 묶으면 한쪽 UX가 계속 깨진다.
  - 원칙: `shouldIgnoreKeyboardSafeAreaDuringTextEditing`은 두 편집모드 모두의 루트 화면 밀림 방지에 쓰되, `subtitleSegmentsKeyboardLiftInset` / `subtitleSegmentsKeyboardLiftedFrame`은 timeline subtitle editing(`isTimelineSubtitleTextFocused` 또는 `editingTimelineSubtitleID`)에서만 적용한다.
- 자막세그먼트 전체 이동모드는 long-press body/arrow 공통 계약으로 유지한다.
  - 이유: 과거 long-press merge 실험을 막기 위해 `SubtitleSegmentLongPressMergeGesturePolicy.isEnabled = false`로 두면, body long-press 이동모드가 아예 진입하지 않는다. 또 preview frame ranges에서 현재 세그먼트만 원래 위치로 되돌리면 빨간 점선이 "움직이는 세그먼트"가 아니라 주변 압축 결과만 보여줘 사용자가 늘어나는 것처럼 느낀다.
  - 원칙: body/arrow long-press는 같은 `canEnterWholeSegmentMove` 규칙을 공유한다. gap row 자체는 이동하지 않지만, 텍스트 자막세그먼트는 양옆이 자막에 붙었는지/무음인지와 무관하게 어디를 길게 눌러도 전체 이동모드에 진입할 수 있어야 한다. segment move preview는 현재 세그먼트도 fixed-duration moved range로 그린다.
- AV1 preview/playback 문구는 현재 release path와 direct original-AV1 future gate를 섞지 않는다.
  - 이유: `AVPlayerViewController`를 패널 preview surface로 쓰면 AV1을 못 그리는 기기에서 QuickTime `Q` placeholder만 보일 수 있다. 반대로 현재 release path는 AV1 감지 후 HEVC compatibility output을 만들어 native AVPlayer 편집으로 들어가므로, 이를 direct original-AV1 playback이라고 부르면 C9/C11 proof boundary가 무너진다.
  - 원칙: 현재 release path는 AV1 detection -> HEVC compatibility transcode -> native AVPlayer editing이다. direct original-AV1 editor playback을 되살릴 경우 별도 checkpoint와 실기기 proof를 요구한다.
- direct original-AV1 playback future gate를 다시 열 때도 pause/scrub thumbnail overlay를 single source처럼 쓰지 않는다.
  - 이유: libVLC thumbnail request도 AV1 소스에서는 요청 시각이 아니라 첫 프레임을 반환할 수 있다. 이 이미지를 paused/scrub overlay로 올리면 실제 player가 올바른 시간으로 seek되어도 첫 프레임 이미지가 화면을 가린다.
  - 원칙: 현재 release path는 HEVC compatibility output을 native AVPlayer로 편집한다. direct original-AV1 playback을 별도 future gate로 되살릴 때만 AV1 초기 로드 fallback thumbnail을 허용하되, play/pause/seek/timeline drag가 시작되면 thumbnail task와 image를 즉시 비우고 실제 playback surface만 보이게 한다.
- SwiftVLC처럼 GitHub release binary target을 추가한 뒤 Xcode가 `Resolve Package Graph`에서 멈추면 keychain auth lookup을 먼저 의심한다.
  - 이유: SwiftPM의 기본 keychain authorization provider가 공개 GitHub artifact 다운로드 전 `SecItemCopyMatching`에서 블록될 수 있다.
  - 원칙: Taption Xcode wrapper는 기본으로 `-packageAuthorizationProvider netrc`를 붙여 keychain 조회를 피한다. 직접 xcodebuild를 실행할 때도 SwiftVLC package graph가 멈추면 같은 옵션을 먼저 붙인다.
- 플로팅 키보드 버튼은 SwiftUI button gesture가 시작되기 전에 overlay window hit-test 단계에서 keyboard navigation retention을 먼저 켜야 한다.
  - 이유: 버튼을 누르는 순간 다른 window touch로 `UITextView` resign이 먼저 발생하면, 실제 버튼 action이 실행되기 전에 편집모드가 종료된다.
  - 원칙: floating overlay safe rect 또는 overlay rect에 들어온 touch는 즉시 `beginKeyboardNavigationInteraction`을 선점 호출하고, 버튼 hit area는 visual circle보다 넓은 rect로 잡는다.
- 플로팅 키보드 버튼 터치로는 자막세그먼트/자막에디터 편집모드가 종료되면 안 되지만, 버튼 터치가 끝난 뒤에는 키보드 숨기기 버튼이 즉시 편집모드 종료로 동작해야 한다.
  - 이유: retention을 시작만 하고 끝내지 않으면 빠른 화살표 탭은 안전해 보이지만, 이후 iPad 키보드 숨기기 버튼을 눌렀을 때 stale retention이 `UITextView` resign을 계속 막아 키보드가 다시 올라온다.
  - 원칙: overlay hit-test 단계의 `beginKeyboardNavigationInteraction` 선점은 유지하되, directional/control touch ended에서는 `endKeyboardNavigationInteraction`을 호출한다. software keyboard hide 정책은 stale retention 전체가 아니라 실제 floating navigation interaction/pending transfer만 편집 유지 예외로 본다.
- AV1 export policy의 `requiresCompatibilityProxy`와 editor media-open compatibility transcode를 같은 의미로 섞지 않는다.
  - 이유: `requiresCompatibilityProxy`는 burned-subtitle export policy 안의 proxy flag이며, 현재 editor media-open flow는 AV1을 감지하면 사용자 승인 후 HEVC compatibility output을 만들고 그 결과물을 native AVPlayer에 로드한다.
  - 원칙: `requiresCompatibilityProxy`는 AV1에서도 false로 유지하고, HEVC 강제는 export session policy에서 처리한다. 현재 editor release path 설명은 compatibility-transcode 기준으로 유지하며, direct original-AV1 playback은 별도 future gate로 분리한다.
- `singleEdgeMove` 화살표 이동을 일반 body move로 단순 우회하면 안 된다.
  - 이유: 화살표 이동은 길이 유지처럼 보이더라도 기존 `resolvedSingleEdgeGapClosingShiftAdjustment`와 overwrite carry-over 경로를 통해 gap 닫기, 이웃 edge 밀기, magnet snapping 계약을 함께 보존한다. 이 경로를 body move로 바꾸면 `SubtitleTimelineRowsTests`의 gap-close/carry-over 기대값이 한꺼번에 무너진다.
  - 원칙: popup 생성은 `SubtitleSegmentMergeProposal`에서 `singleEdgeMove`를 nil 처리해 막고, frame 조정은 기존 single-edge gap-closing/carry-over path를 유지한다.
- 자막세그먼트 body move는 앞/뒤 세그먼트를 “벽”으로 clamp하지 말고 최소 길이만 남기는 push 대상으로 다뤄야 한다.
  - 이유: 현재 세그먼트를 이전 세그먼트 안으로 옮길 때 이전 end를 lower bound로 삼으면 현재 세그먼트가 target 위치까지 못 가고 되밀린다. 사용자가 기대하는 동작은 현재 길이를 유지한 채 target start에 놓고, 겹치는 이전/다음 세그먼트를 `pushLeft`/`pushRight`로 압축해 overlap을 제거하는 것이다.
  - 원칙: `resolvedFrameMove`의 이동 가능 범위는 이웃의 현재 edge가 아니라 앞/뒤 row의 minimum-frame capacity로 계산하고, 이동 range를 먼저 확정한 뒤 이웃 overlap을 push로 정리한다.

### 2026-06-12
- 자막 경계 화살표 드래그에서 무음 세그먼트 1개만 닫는 계약은 유지하되, long-press로 `singleEdge`에서 `singleEdgeMove`로 승격될 때 drag 원본(`originalSubtitles` / `dragContext`)을 현재 preview 상태로 다시 잡으면 안 된다.
  - 이유: mode promotion 시 원본이 이미 늘어나거나 이동한 preview rows로 바뀌면, exact single-gap close 직전 상태가 새 출발점이 되어 덮치기 popup 판단이 앞당겨진다. 결과적으로 같은 화살표 드래그라도 손가락 체류 시간에 따라 popup contract가 흔들린다.
  - 원칙: boundary drag의 popup/overwrite 판단은 최초 drag 시작 시점의 원본 rows와 같은 magnet 설정을 끝까지 유지해야 한다. behavior가 `singleEdgeMove`로 바뀌더라도 source-of-truth는 새로 캡처하지 않고 이어받는다.
- 자막에디터 편집모드와 자막세그먼트 편집모드는 화면 터치나 외부 키보드 `Escape`로 취소되면 안 되고, iPad 소프트웨어 키보드 숨기기 또는 외부 키보드 `Enter`로만 종료되어야 한다.
  - 이유: 전역 outside-touch dismiss나 trackpad/video touch intercept가 살아 있으면, 텍스트 입력과 무관한 화면 터치만으로 편집 세션이 무너져 사용자가 “키보드만 닫고 계속 편집한다”는 iPad UX 계약을 잃는다. `Escape`까지 종료로 열어두면 외부 키보드 경로도 동일하게 계약이 넓어져 재발 포인트가 된다.
  - 원칙: text editing teardown은 `keyboardWillHide` 기반 소프트웨어 키보드 종료와 hardware `Return/Enter` 경로에만 묶는다. owner view에서 outside tap, trackpad touch, video touch, `Escape`를 별도 dismiss trigger로 추가하지 않는다.
- 자막세그먼트 편집모드에서 iPad 소프트웨어 키보드가 올라오면, 타임라인의 자막 세그먼트 패널도 키보드 높이만큼 함께 올라가야 한다.
  - 이유: 루트 캔버스가 `ignoresSafeArea(.keyboard)`를 유지하더라도, 실제 `SubtitleSegmentsPanelView` bottom inset이 subtitle editor에만 묶여 있으면 timeline inline edit 중인 세그먼트는 다시 키보드 아래로 눌린다. 그러면 “세그먼트가 키보드 위로 따라 올라오는” 기존 UX가 사라진다.
  - 원칙: timeline inline edit의 키보드 UX는 공용 `KeyboardNavigationOverlayPolicy`를 통해 safe-area ignore와 panel lift를 같이 공유해야 한다. owner view에서 `isSubtitleEditorTextFocused` 단일 조건으로 keyboard lift를 분기하지 않는다.
- 자막세그먼트(타임라인 inline text) 편집모드에서도 플로팅 키보드 오버레이용 루트 캔버스는 subtitle editor와 동일하게 software keyboard safe area를 무시해야 한다.
  - 이유: subtitle editor만 `ignoresSafeArea(.keyboard)`를 적용하고 timeline edit는 그대로 두면, 키보드가 올라온 순간 루트 geometry가 먼저 줄어든다. 그 상태에서 플로팅 키보드 clamp가 다시 `keyboardHeight`까지 반영되어, 결과적으로 세로 이동 범위가 거의 사라지고 가로로만 움직이는 것처럼 보이는 이중 clamp가 생긴다.
  - 원칙: floating keyboard overlay는 “실제 화면 높이 - 키보드 영역” 기준으로만 clamp되어야 한다. 따라서 subtitle editor와 timeline subtitle edit 모두 동일한 keyboard-safe-area ignore 규칙을 공유해야 한다.
- 자막에디터/타임라인 편집모드에서 같은 세그먼트로 빠르게 재진입할 수 있는 경우, stale `UITextView`의 blur/unregister가 새 편집 세션까지 같이 끊지 못하게 막아야 한다.
  - 이유: 위/아래 화살표 연타나 편집모드 재진입 중 `A -> B -> A`처럼 같은 세그먼트로 빠르게 돌아오면, 예전 `UITextView`가 늦게 보내는 `textViewDidEndEditing`이 새 `UITextView`가 이미 활성화된 뒤에도 도착할 수 있다. 이때 segment ID만 보고 unregister/blur를 처리하면 새 세션까지 종료되어 편집모드가 풀리고, 바로 다시 더블클릭해도 즉시 튕기는 현상이 재발한다.
  - 원칙: `textViewDidEndEditing`에서는 SwiftUI focus 바인딩을 내리기 전에 navigation controller unregister를 먼저 처리하고, controller는 “현재 active text view와 정확히 일치하는 종료”만 세션 teardown 대상으로 본다. 같은 segment에 대해 더 새로운 active registration이 이미 존재하면 blur downgrade는 무시한다.
- 자막세그먼트 에디터의 `"<<"/">>"` 같은 세그먼트 점프 버튼은 blur/focus transfer가 끝나기 전에도 pending target을 현재 선택으로 취급해야 한다.
  - 이유: keyboard navigation source를 이전 row에 그대로 두면, 다음 row로 이동 중인 짧은 구간에서 같은 버튼을 눌러도 다시 이전 row 기준으로 계산되어 글로벌 세그먼트 이동이 멈춘 것처럼 보이거나 한 박자 늦게 반응한다.
  - 원칙: `keyboardNavigationCurrentSegmentID`는 active source보다 `pendingSubtitleEditorTransferTargetID`를 우선해야 한다. 점프 버튼의 다음 계산 기준은 “방금 이동하려는 target row”여야 한다.
- 선택 자막 세그먼트 중앙 정렬은 selection token이 처음 바뀌는 순간만 의존하면 안 된다.
  - 이유: 재생 해제, focus transfer, layout 재계산 순서가 엇갈리면 token은 이미 세팅됐는데 `selectionFocusFrame` 또는 playback-follow 해제가 늦게 도착해서 글로벌 타임라인이 중앙 follow를 놓칠 수 있다.
  - 원칙: 타임라인 selection centering은 `selectionFocusToken`뿐 아니라 `selectionFocusFrame` 변경과 `followsPlaybackCentered` 해제 시점에도 다시 평가한다.
- 자막세그먼트 에디터의 플로팅 네비게이션 버튼은 iPad 소프트웨어 키보드가 떠 있어도, 키보드 바깥 영역에서는 아래쪽으로 충분히 이동할 수 있어야 한다.
  - 이유: 오버레이 전체 다이아몬드 높이 기준으로 keyboard clamp를 걸면 실제 사용자가 잡는 중앙 move handle이 키보드보다 훨씬 위에 묶여, “아래로 안 내려가는” 것처럼 느껴진다.
  - 원칙: 키보드 회피 clamp는 전체 버튼군이 아니라 실제 draggable handle 기준으로 계산한다. 기본 배치는 보수적으로 유지해도 되지만, 사용자가 직접 끌어내릴 때는 handle이 키보드 상단 바로 위까지 자유롭게 이동해야 한다.
- 자막에디터 편집모드 첫 진입도 row 간 이동과 동일하게 focus acquisition lock으로 보호해야 한다.
  - 이유: 기존에는 다른 row로 이동할 때만 `pendingSubtitleEditorTransferTargetID`를 걸었고, 첫 진입은 target text view가 실제 first responder가 되기 전까지 무방비였다. 그래서 중간 blur나 keyboard hide notification이 먼저 오면 편집모드가 들어가자마자 취소되는 레이스가 다시 발생할 수 있다.
  - 원칙: `beginSubtitleEditorTextEditing` / `beginTimelineSubtitleTextEditing`로 들어가는 모든 편집 진입 경로는 현재 편집 row가 없더라도 target focus lock을 먼저 걸고, target text view의 `textViewDidBeginEditing`에서만 lock을 해제한다.
- Save 광고가 한 번 당첨되면, 사용자가 광고를 끝까지 보지 않고 취소한 경우 다음 save에서도 같은 광고 요구 상태를 유지해야 한다.
  - 이유: 20% 확률 판정이 한 번 걸렸는데 cancel만으로 다시 추첨해버리면, 광고를 보지 않고도 저장을 반복 시도해서 우회하는 경로가 생긴다.
  - 원칙: SRT save ad gate는 단순 확률 이벤트가 아니라 “미시청 save 광고 requirement”로 유지한다. gate cancel이나 닫기에서는 requirement를 지우지 않고, 실제 ad completion 또는 기술적 fallback으로 save를 계속 허용하는 시점에만 해제한다.
- 재생 재개 시 stale timeline scrub preview frame을 먼저 비워야 실제 플레이어 시간이 플레이헤드를 다시 움직일 수 있다.
  - 이유: `activeTimelineScrubPreviewFrame`가 남아 있으면 `syncPlaybackState`가 실제 player time observer 값 대신 preview frame을 계속 우선 적용해서, 사용자가 재생 버튼을 눌러도 플레이헤드가 고정된 것처럼 보일 수 있다.
  - 원칙: `togglePlayback()`나 loop playback처럼 재생을 시작하는 모든 경로에서 stale scrub preview를 먼저 해제한 뒤 `play()`를 호출한다.
- Save 액션 광고는 누적 저장 횟수 기반이 아니라 각 저장 시도마다 독립적으로 20% 확률로 판정해야 한다.
  - 이유: 누적 카운터 기반 4~6회 주기 노출은 사용자가 느끼는 저장 UX가 예측 불가능하게 뭉치고, 세션 길이에 따라 광고 편차가 과도하게 커진다.
  - 원칙: `requestSRTExport()` 진입 시점마다 무료 상태의 base ad decision을 먼저 계산한 뒤, 실제 노출 여부는 20% 확률로 독립 판정한다. 테스트는 확률 분기로 흔들리지 않도록 `srtSaveAdGateOverride` 같은 명시적 override로 결정론을 유지한다.
- 앱 구동 시 시작 광고(Launch Interstitial Ad)가 비정상적으로 노출되지 않는 버그가 있었다.
  - 이유: `TaptionApp.swift` 및 `ContentViewModel.swift`에서 어드민 모드 리셋 조건으로 `AppEnvironment.adminModeOverride = false`를 강제 설정했다. 이로 인해 internal/development 채널 빌드에서도 `isInternalBuild`가 `false`로 강제 오버라이드되었다. 그 결과, AdMob 실제 광고 로딩 실패 시 샘플 광고로의 Fallback 동작(`internalSampleFallbackRequestIfNeeded`)이 수행되지 않고 스킵되었다.
  - 원칙: 앱 시작 시 admin mode는 항상 비활성화 상태에서 시작해야 한다. 다만 채널 속성 자체는 훼손하지 않아야 하므로, `adminModeOverride`를 `false`가 아닌 `nil`(오버라이드 없음)로 강제 초기화하여 빌드 채널의 특성이 그대로 활용되게 한다. 이 launch reset 계약은 유지해야 하며, persistent 저장이나 `false` 고정으로 다시 바꾸지 않는다.
- 무료 모드(Free Mode) 상단 배너 광고 가시성 및 플레이스홀더 가시화 정책
  - 이유: `AdMobConsentManager`의 `#else` 분기(SDK 미임포트 환경)에서 `canRequestAds = false`로 덮어쓰는 모순이 존재하여 시뮬레이터 빌드 등에서 가짜 광고/플레이스홀더가 차단되는 버그가 있었고, `HomeBannerAdPlaceholderView`가 투명한 `Color.clear`여서 실제 광고 로드 실패 시 상단 영역이 텅 빈 상태로 방치되었다.
  - 원칙: UMP/AdMob SDK가 컴파일되지 않는 fallback 환경에서도 일관되게 `canRequestAds = true` 상태를 유지하여 시각적 플레이스홀더 렌더링을 유도하고, `HomeBannerAdPlaceholderView`에 다크모드 무채색 톤과 배너 규격을 담은 프리미엄 플레이스홀더 UI를 적용하여 광고의 존재와 위치를 사용자가 시각적으로 항상 인지하도록 보정해야 한다.
- 자막 에디터 빠른 연속 탐색 시 딜레이 제거 및 편집모드 해제 방지 잠금(Lock) 기법
  - 이유: (1) `forceTextFocus || isTextFocused` 조건으로만 UITextView를 조건부 렌더링하면, 포커스가 이동할 때마다 뷰가 파괴되고 새로 마운트되는 레이아웃 갱신 시간과 `becomeFirstResponder()` 실행을 위한 50ms의 인위적 딜레이가 더해져 무거운 버벅임이 발생했다. (2) 연속적인 위/아래 버튼 클릭 시 포커스 획득 전에 포커스 해제(blur) 이벤트가 늦게 도착하면서 키보드 세션을 강제로 클리어하여 에디터 편집모드가 닫혀버리는 레이스 결함이 있었다.
  - 원칙: (1) 선택된 행(`isSelected`)에 대해 투명하고 1x1 크기인 `SubtitleMultilineTextInputView`를 백그라운드에 미리 마운트(Pre-mount)해 둠으로써, 실제 편집 모드 진입 시 윈도우 계층 추가 딜레이 없이 즉각 포커스를 잡도록 최적화한다. (2) 포커스 전이 중(`pendingSubtitleEditorTransferTargetID != nil`)에는 중간에 날아오는 어떠한 포커스 해제(blur) 이벤트가 도달하더라도 에디터 모드가 풀리지 않도록 `onTextFocusChanged` 및 `handleTimelineTextFocusChanged` 콜백 내에 명시적인 조기 반환 잠금(Lock) 처리를 적용한다.
- 플레이헤드 스와이프업 무음 세그먼트 삭제 및 슬라이스 팝업 왼쪽 끝(0자) 분할 구현
  - 이유: (1) 플레이헤드가 무음 세그먼트(Gap) 위에 위치할 때 `target`은 `nil`이나 `silenceTarget`은 활성화된다. 기존에는 `target`만 검사하여 스와이프업 삭제 동작이 무시되었다. (2) 슬라이스 팝업 내에서 글자 없이 무음세그먼트를 남기는 분할을 할 때, 오른쪽 끝(trailing split)은 가능하지만 왼쪽 끝(leading split)은 cursor 하한이 1글자로 제한되고 split 확인 버튼이 비활성화되는 버그가 있었다.
  - 원칙: (1) 플레이헤드 스와이프업 시 `silenceTarget`이 존재하면 그 ID를 `onCommitDelete`로 전달하고, `requestSubtitleDelete`에서 무음세그먼트에 대해서는 선택 여부 가드 조건을 생략하고 `onDeleteSubtitleRow`로 즉각 라우팅하여 에디터 del 버튼과 동일한 병합/삭제 UX를 보장한다. (2) 슬라이스 팝업의 cursor 하한을 0으로 허용하고 split 버튼의 비활성화 조건을 left/right 둘 다 비어있을 때로 완화한 뒤, `splitSubtitleSegment`에서 `isLeadingSplit`인 경우 왼쪽에 Gap 세그먼트, 오른쪽에 original text를 대칭 배치하여 leading split을 완전 지원한다.
- 어드민 모드(Admin Mode) 활성화의 1회성(Ephemeral) 보장 및 기본 비활성화 정책
  - 이유: 기존에는 `AppEnvironment.adminModeOverride`가 `nil`일 때 개발/테스트 채널 특성을 유지한다는 이유로 `channel == .internalBuild`를 폴백 반환했다. 이로 인해 개발 빌드나 TestFlight 앱 실행 시 어드민 모드(내부 테스트 컨트롤 및 플레이스홀더)가 항상 활성화된 상태로 오프닝되는 문제가 유발되었다.
  - 원칙: 어드민 모드는 보안 및 의도치 않은 기능 오버라이드를 방지하기 위해 로컬에 저장하지 않고 항상 메모리 상에서만 1회성(One-time)으로 유지해야 하며, 앱을 켤 때마다 항상 완전히 비활성화(Release Mode 상태)로 시작하는 것이 철칙이다. 이를 위해 `isInternalBuild`를 `Self.adminModeOverride ?? false`로 변경하여, 채널 유형에 상관없이 사용자가 제스처 및 비밀 코드를 입력하여 명시적으로 인증(Toggle)을 거쳤을 때만 1회성으로 내부 모드를 해제하도록 제약한다.

### 2026-06-07
- `MPVolumeView`에서 내부 슬라이더(`UISlider` / `MPVolumeSlider`)가 생성되지 않아 시스템 볼륨 동기화가 실패하는 문제가 있었다.
  - 이유: 투명도가 완벽한 `0`이거나 크기가 극소한 `1x1`인 `MPVolumeView`는 UIKit 레이아웃 엔진이 렌더링 대상에서 제외(Pruning)하여 내부 서브뷰들을 아예 인스턴스화하지 않는다.
  - 원칙: `MPVolumeView`를 보이지 않게 감추려면 `alpha = 0.0001`을 설정하고 크기를 최소 유효 규격(`64x44` 이상)으로 확보한 뒤, 화면 밖(`x: -2000, y: -2000`)으로 마이너스 오프셋 오프스크린 배치하여 렌더러가 정상 레이아웃 패스를 타도록 유도해야 한다.
- iPad/시뮬레이터에서 볼륨 슬라이더 이벤트가 안 나오는 경우, 시작부터 `video_panel_volume_slider_drag_*` 로그 존재 유무를 먼저 확인한다.
  - 조치: `VerticalVolumeSlider` 트랙 제스처를 루트 뷰로 통합하고 시작점이 트랙 안일 때만 `drag_*` 경로가 동작하도록 정규화했다.
  - 원칙: 시작점 체크(`trackInteractionFrame.contains`) 없이 트랙 외곽에서 들어온 입력은 반응하지 않게 하고, 트랙 좌표는 오프셋 보정 후 `1 - y/height`로 볼륨을 계산한다.
- 시작 광고가 타임아웃만 반복되어도 바로 실패로 종료하지 않고, root VC 재조회 기반 1회 재시도 경로를 둔다.
  - 조치: `interstitial_show_timeout_retry` 로그를 남기고 동일 인터스티셜을 재프레젠트한 뒤 재타임아웃을 기다린다.
  - 원칙: 재시도 후에도 미표시면 `finishCurrentRequest`로 상태를 clear 해 다음 `launch_interstitial_task`가 회복되도록 한다.
- 자막 에디터를 더블클릭하여 자막 편집 모드로 진입할 때, 키보드가 팝업되었다가 즉시 사라지는 현상을 방지하려면 `prepareSubtitleEditorTransfer(to:)`를 편집 시작 시점에 호출해야 한다.
  - 이유: 자막 편집 모드 진입 과정에서 playhead와 selection의 동기화로 인해 기존 포커스를 가진 row가 redraw될 때, transfer가 먼저 설정되어 있어야 hidden text field를 통해 키보드가 유지된다.
  - 원칙: 편집 모드를 수동으로 시작하는 모든 입구(예: `beginSubtitleEditorTextEditing`)에서 `prepareSubtitleEditorTransfer`를 선제적으로 선언해 준다.
- 설정 화면(`EditorSettingsPopupView`)의 카테고리 뷰들을 `ZStack`으로 묶어 한 번에 렌더링하면, 프로젝트/비디오가 아직 로드되지 않은 실행 초기(fresh launch) 상태에서 미초기화된 데이터나 바인딩을 가진 하위 카테고리(예: speech, system)가 강제로 평가되어 앱 크래시가 유발될 수 있다.
  - 원칙: 탭 형식의 설정 화면이나 여러 카테고리를 가지는 팝업 뷰에서는 모든 카테고리 콘텐츠를 `ZStack`으로 감싸지 않고, 선택된 카테고리만 `switch` 문으로 동적으로 평가하도록 구성해야 안전하다.
- 자막 세그먼트가 비디오보다 길어질 때, `timelineDuration`이 `videoState.durationFrameTime`보다 길어지므로 `DetailedWaveformView`에 `waveformDuration`으로 `timelineDuration`을 넘겨주면 안 된다.
  - 이유: `DetailedWaveformView`에 `timelineDuration`을 `waveformDuration`으로 넘겨주면, `WaveformVisibleRegionLayout.resolve()`에서 실제 60초짜리 오디오 파형이 65초로 늘어나서(stretching) 렌더링되므로, 오디오 파형과 비디오 싱크가 어긋나는(drift) 현상이 재발한다.
  - 원칙: `DetailedWaveformView`를 생성할 때는 반드시 `waveformDuration`으로 `cache.descriptor.duration`을 사용해야 실제 오디오 구간만큼만 파형이 렌더링되고 싱크가 정확히 맞는다.
- launch 광고가 앱 시작 시 `unavailable`로 끝나도 바로 다음 단계로 넘어가지 않게, launch 전용 internal sample interstitial 재시도 로그와 2차 요청 경로를 유지한다.
  - 원칙: `launch_interstitial_internal_sample_fallback_requested` 이벤트를 남기고, `app_launch_interstitial`은 첫 요청 실패 시 `ca-app-pub-3940256099942544/4411468910` 샘플 요청을 1회 더 시도한 뒤 다음 단계로 진행한다.
- iPad 볼륨 슬라이더 동작 디버깅은 slider 터치/드래그 이벤트를 자동화 로그로 추적해야 실제 적용여부를 판단한다.
  - 원칙: `video_panel_volume_slider_tapped`, `video_panel_volume_slider_drag_started`, `video_panel_volume_slider_drag_changed`, `video_panel_volume_slider_drag_ended`, `video_panel_volume_slider_apply_requested`와 `system_volume_bridge_*` 조합으로 iOS 물리볼륨 연동 루프를 증적한다.
- 앱 시작 광고 모드 강제 판정은 `AISS_FORCE_LAUNCH_AD_MODE` 명시 비활성(0/off/false) 외에는 항상 강제 모드로 동작한다.
  - 원칙: `shouldForceLaunchInterstitialAdMode` 기본 경로를 true로 변경해 내부빌드/시뮬레이터에서도 시작 광고 요청이 `disabled`로 스킵되지 않게 하고, 필요 시 명시 환경변수로만 회피한다.
- 앱 시작 광고가 표시되지 않고 `interstitial_show_timeout`만 올라오는 경우, 광고가 실제로 보여졌는지 판별할 수 없어서 `adDidPresent` 플래그와 timeout 취급 분기를 분리한다.
  - 원칙: `interstitial_show_presenting`에서 요청 토큰을 부여하고, `adDidPresentFullScreenContent`를 받으면 `interstitial_did_present` 로그 후 timeout은 단순 경고로만 남기고 `finishCurrentRequest`는 `adDidDismiss`/`didFail` 경로에서만 수행한다.
- iPad 볼륨 조절은 `player.volume` 반영 로그를 분리해, 시스템 슬라이더 반영 실패와 플레이어 반영 실패를 구분해 수집한다.
  - 원칙: `video_panel_volume_slider_apply_requested` 뒤에 `video_panel_volume_slider_player_synced`를 추가해 실제 플레이어 볼륨 반영값(`actual_player_volume`)을 남긴다.
- 우측 패널 볼륨 슬라이더는 터치 범위가 좁고 작은 경우 동작 로그가 거의 안 남을 수 있으므로 트랙 타겟팅 영역을 확대한다.
  - 원칙: `VerticalVolumeSlider`의 트랙 제스처를 0 거리 drag로 넓은 터치 영역에서 받되, 이동량 임계값을 둬 탭은 토글(`0 ↔ 0.5`)로 처리하고 드래그는 볼륨 변경으로 처리한다.
- `interstitial_will_present`와 `interstitial_did_present` 이벤트를 분리해 광고 시작/완료 콜백을 구분한다.
  - 원칙: `adWillPresentFullScreenContent`와 `adDidPresentFullScreenContent`에서 서로 다른 로그명을 남겨 타임아웃 구간에서의 실제 표시 유무를 정확히 판별한다.
- 시작 광고 조치가 실제 기기에서 유효했는지 검증할 때는 시스템 로그를 함께 보며 `interstitial_show_presenting`, `interstitial_show_timeout`, `interstitial_fail_to_present`를 연계해 판단한다.
  - 원칙: 표시 준비는 `presenting` 로그가 있어야 하고, 실패는 반드시 `fail_to_present` 또는 `did_dismiss`로 닫혀야 한다.
- iPad에서 시작 광고가 가끔 안 뜨는 원인은 광고 SDK 준비 상태를 안 기다린 상태로 `showAd`를 호출해 타임아웃이 나서였다.
  - 원칙: `AdMobConsentManager.waitForMobileAdsStartup(timeoutSeconds:)`로 `canRequestAds / didStartMobileAds` 준비를 짧게 대기한 뒤 `app_launch_interstitial`을 실행하고, `launch_interstitial_mobile_ads_startup` 로그로 실제 준비 상태를 남겨 추적한다.
- 오디오 볼륨 슬라이더는 트랙 기준 오프셋 계산이 너무 빡빡해 터치가 영역 안이어도 적용되지 않은 구간이 있었던 것으로 보인다.
  - 원칙: 오른쪽 슬라이더 트랙 오프셋은 아이콘/간격/패딩 기반의 단일 보정으로 정리하고, `volumeTrackStartOffset`/`clampVolumeY` 계산을 단순화해 `video_panel_volume_slider_*` 이벤트가 항상 발생하도록 만든다.
- 앱 시작 광고가 `interstitial_show_presenting` 직후 `interstitial_show_timeout`으로 멈추는 경우, 다음 `onAppear`에서 광고가 다시 걸리지 않고 `already_requested`만 반복되어 시작 광고가 누락되는 상황을 확인했다.
  - 원칙: `interstitial_show_timeout`에서 `activeInterstitial` 존재 여부와 관계없이 `finishCurrentRequest`를 호출해 인터스티셜 coordinator 상태를 즉시 clear 하도록 하고, 다음 시작 광고 호출이 다시 `launch_interstitial_task_started`까지 이어지게 한다.
- SwiftUI `UIViewRepresentable` 내부의 `UIPanGestureRecognizer`/`UITapGestureRecognizer`가 `hitTest` → `self` 반환해도 `touchesBegan`이 호출되지 않는 문제가 있었다.
  - 근본 원인: SwiftUI modifier들(`.clipped()`, `.clipShape()`, `.opacity()` 등)이 UIKit 레벨에서 `_UIInheritedView`라는 컨테이너 뷰를 생성하고 `clipsToBounds = true`를 설정한다. 자식 UIView의 `hitTest`가 `self`를 반환해도, 부모 `_UIInheritedView`의 `pointInside` 체크에서 좌표가 bounds 밖으로 판정되어 UIKit touch dispatch가 터치를 전달하지 않는다.
  - 디버깅 방법: `hitTest` override에서 superview 체인을 로깅하여 `clipsToBounds: true`인 부모 뷰를 특정한다. `hitTest` 호출은 되지만 `touchesBegan`이 안 오면 UIKit 부모 뷰의 clipping 문제이다.
  - 해결: 제스처를 UIView가 아닌 `UIWindow`에 직접 추가하여 SwiftUI 터치 체인을 완전 우회한다. `gestureRecognizerShouldBegin`에서 `convert(_:from: window)`로 터치 좌표를 변환하여 슬라이더 영역일 때만 제스처를 활성화한다.
  - 원칙: SwiftUI 안에서 UIKit 제스처가 필요할 때, 뷰 계층 깊이 2단계 이상이면 Window-level 제스처를 우선 고려한다. `_UIInheritedView`의 `clipsToBounds`는 SwiftUI가 내부적으로 관리하므로 직접 제어가 불가능하다.
- subtitle segment chrome은 성능이 급해도 `drawingGroup` 또는 `Canvas(rendersAsynchronously: true)`를 기본으로 켜지 않는다.
  - 이유: 두 방식 모두 SwiftUI 드로잉을 별도 텍스처/오프스크린 버퍼로 넘겨 GPU 합성에는 유리할 수 있지만, 1~2px 경계선, 빨간 점선, playhead tail처럼 pixel-locked sharpness가 필요한 요소에서 샘플링 blur나 stale buffer mismatch를 만들 수 있다.
  - 원칙: 01.00.15와 같은 선명도 계약이 필요한 subtitle track은 pixel-aligned filled rect 경로를 유지한다. GPU 이전은 SwiftUI `drawingGroup` 튜닝이 아니라 동일 pixel contract를 재현하는 dedicated Metal/CALayer owner로만 진행한다.


### 2026-06-05
- 타임라인 자막세그먼트/터치패드 double click과 자막에디터 double click은 같은 편집모드가 아니다.
  - 원칙: 타임라인 자막세그먼트 double click과 터치패드 double click은 `beginTimelineSubtitleTextEditing`으로 연결하고, 자막에디터 row/text double click만 `beginSubtitleEditorTextEditing`으로 연결한다.
  - 이유: timeline inline edit는 세그먼트가 키보드 위로 올라가는 편집 UX이고, subtitle editor edit는 리스트 row 안에서 현재 텍스트를 수정하는 UX라서 owner와 keyboard behavior가 다르다.

### 2026-05-31
- iPadOS에서 영상 선택 후 같은 폴더의 sibling SRT를 자동 로드하려면, 앱 내부 권한 안내 alert를 끼우지 말고 folder document picker를 바로 띄운다.
  - 이유: 파일 하나를 선택해도 같은 폴더의 다른 파일 read 권한은 보장되지 않는다. 사용자에게 한 번 더 설명 alert를 띄우면 UX가 꼬이고, 실제 해결은 폴더 security-scoped access다.
  - 원칙: matching SRT를 찾았지만 read가 막히면 기존 file picker를 닫고, `UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`를 `directoryURL = selectedVideo.deletingLastPathComponent()`로 열어 현재 폴더에서 바로 선택하게 한다.

- 새 채팅 부트스트랩은 `AGENTS.md` 하나로 끝나야 한다.
  - 이유: 루트 MD가 너무 많아지면 다음 대화가 문서 복구에 시간을 쓴다.
  - 원칙: 현재 상태, 브랜치, hotfix 배치, live queue, 기본 검증법은 `AGENTS.md`에 직접 쓴다.

### 2026-05-27
- connected iPad 설치가 가능할 때는 build / install / launch를 한 번에 증명하는 경로를 유지한다.
  - 원칙: `Scripts/list_test_devices.sh` 또는 `xcrun devicectl list devices`로 먼저 기기를 보고, 설치는 `Scripts/install_connected_device.sh`를 쓴다.

### 2026-05-25
- subtitle editor edit와 timeline inline edit의 키보드 UX는 별개다.
  - 원칙: 같은 keyboard context로 뭉개지 않는다.

- simulator UI runner 불안정은 별도 트랙으로 기록한다.
  - 원칙: unit/build/snapshot 증거를 분리해서 남긴다.

- 데스크탑과 다르게 구현한 UX는 이유를 남긴다.
  - 원칙: 모바일 터치, Pencil, iOS 정책, 성능 중 어떤 이유인지 문서에 적는다.
