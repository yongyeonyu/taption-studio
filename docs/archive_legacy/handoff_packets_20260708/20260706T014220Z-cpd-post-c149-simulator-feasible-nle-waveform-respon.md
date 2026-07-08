DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T014220Z-cpd
TIMESTAMP=2026-07-06T01:44:58Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T014220Z-cpd.json

역할: 크피디 (KPD, Claude Code CLI bounded support delegate)
범위: post-C149 simulator-feasible NLE/waveform responsiveness next slice — code-review 추천 (파일 수정 없음)

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Taption/UI/Release/DetailedWaveformView.swift`
- `ios/Taption/UX/Release/WaveformColumnRenderCache.swift`
- `ios/Taption/UI/Release/WaveformPanelView.swift`
- `ios/TaptionTests/UX/WaveformColumnRenderCacheTests.swift`
- (glob 확인) waveform owner 파일군 / C149 commit `84daa2129` 범위 대조

결론:
- **추천 slice 1개: `DetailedWaveformView` 렌더 패스에서 `WaveformColumnRenderSignature` 이중 계산 제거 (dense-primitive/efficiency reduction).** waveform first-load/reload/cache 후보보다 이걸 고른 이유: (a) 순수 계산 중복 제거라 behavior 무변경 → risk 최저, (b) C149 global-canvas geometry cache와 owner 파일/관심사가 겹치지 않음, (c) 물리 iPad 없이 focused unit test + generic build만으로 검증 가능(첫로드/reload disk cache_hit 슬라이스는 본질적으로 connected-iPad `cache_hit=true` proof가 필요해 시뮬레이터/source로 닫히지 않음 → 이번 전제에 부적합).
- 이 slice는 live touch-latency item(1/10)을 **닫지 않는다**. 물리 same-direction two-finger UITouch proof는 여전히 미해결이며, 이건 그 item의 "Remaining actions #6" acceleration-ideas ledger에 landed source-slice로만 기록될 성격이다.

findings:
1. **[중복 계산 / hot render path] `DetailedWaveformView.body`가 동일 signature를 프레임당 2회 구축한다.**
   - 위치: `ios/Taption/UI/Release/DetailedWaveformView.swift:50-59` (`renderSignature` = `WaveformColumnRenderSignature(...)`, `.id(renderSignature)` 용도) 와 `:60-69` (`columnRenderCache.columns(...)`) — 후자는 `WaveformColumnRenderCache.columns` 내부 `ios/Taption/UX/Release/WaveformColumnRenderCache.swift:92-98`에서 **같은 인자로 `WaveformColumnRenderSignature`를 또 만든다.**
   - 각 signature 구축 비용(`WaveformColumnRenderCache.swift:23-46`): `cache.levels.map { LevelSignature(...) }` 배열 alloc(레벨 수 비례) + `cache.level(forVisibleDuration:pixelWidth:)` + `contentFingerprint`가 최대 128 peak FNV 해시(`:48-76`). 이게 body 평가마다 2배로 돈다.
   - 트리거 빈도: `visibleRange` 변경(scrub/zoom)과 재생 중 `playheadClipRange`(WaveformPanelView `livePlaybackFrame` 갱신 → 부모 re-render → 자식 body 재평가, `WaveformPanelView.swift:164-189`, `:259-270`)에서 반복 재평가된다. 긴 파일(레벨 다수)일수록 효과 큼.
   - 제안 방향(구현은 덱스): signature를 body에서 1회만 만들고, `WaveformColumnRenderCache`에 precomputed signature를 받는 오버로드(예: `columns(signature:cache:width:visibleStart:visibleEnd:maxHeight:)`)를 추가해 내부 재구축을 제거. `.id(renderSignature)`에 들어가는 값은 **바이트 동일**하게 유지(Canvas identity/redraw cadence 불변). owner 파일 2개 안에서 닫힘.
   - width 계산도 동일 중복: `Int((waveformRect.width * multiplier).rounded(.up))`가 `:54`와 `:64`에서 두 번 계산됨 → 같은 dedup으로 흡수.

owner files/functions:
- `ios/Taption/UI/Release/DetailedWaveformView.swift` → `body` (renderSignature/columns 계산 블록 `:34-93`)
- `ios/Taption/UX/Release/WaveformColumnRenderCache.swift` → `WaveformColumnRenderCache.columns(...)` `:85-113`, `WaveformColumnRenderSignature.init` `:23-46`
- (읽기 참조만, 수정 대상 아님) `ios/Taption/UI/Release/WaveformPanelView.swift` `waveformLayer` `:224-282`

false-confidence risks:
1. **기존 테스트가 dedup을 증명하지 못함.** `WaveformColumnRenderCacheTests`는 `rebuildCount`만 검사(`:26`, `:49`, `:81`) — signature를 body에서 몇 번 만드는지는 커버 안 됨. 잘못 리팩터해도 green 가능. → signature 단일 구축을 강제하는 구조(1개 construction site) 또는 construction counter/전달-경로 테스트 추가 필요.
2. **`.id` 값 변형 회귀.** dedup 중 `.id(renderSignature)`에 먹이는 값이 미세하게라도 달라지면 Canvas 재생성/redraw 주기가 바뀌어 waveform 깜빡임·stale 렌더 회귀 가능. signature 동일성 유지가 acceptance 조건.
3. **디바이스 responsiveness 종결로 착각 금지.** simulator/source 검증은 프레임타임 감소를 증명하지 못한다. `analyze_nle_perceived_delay.py`의 `playback_start` alias는 재생 시작 proxy이지 waveform scrub/zoom 프레임타임 gate가 아니다. 이 slice는 source-level efficiency reduction으로만 보고, connected-iPad p95 frame-time/dropped-frame proof는 별도 device 배치로 남긴다.
4. **cache 정합성 유지.** 내부 signature는 캐시 정확성용이므로, precomputed signature 오버로드가 기존 `lastSignature` 비교 semantics(peak content fingerprint 포함 `:44-45`)를 100% 보존해야 progressive load 중 stale column 재사용이 안 생긴다.

최소 focused tests / build gate:
- `WaveformColumnRenderCacheTests` 확장: (a) precomputed-signature 오버로드에 동일 signature 재전달 시 `rebuildCount` 불변 + 반환 columns 동일, (b) `.id`에 쓰는 signature == 캐시가 비교에 쓰는 signature 임을 잠그는 assertion(단일 source-of-truth).
- 회귀 커버: `WaveformVisibleRegionLayoutTests`, `WaveformSpeechOverlayLayoutTests`, `WaveformSpeechOverlayMergeCacheTests` 동반 실행(같은 렌더 경로).
- build gate: `cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet` (성공 시 로그 경로만).
- 실기기 미연결 시에만 `iPad Air 11-inch (M4)` simulator focused test로 보조. broad regression은 사용자 요청 전 실행 금지(ACTION_ITEMS Operating Rules).

ACTION_ITEMS / complete_action_item 정리 기준:
- Live queue 순서/개수 변경 없음: item `1 touch-latency-procreate-class-input-pipeline`은 **open 유지**(물리 two-finger UITouch proof 미해결).
- 이 slice는 item 1의 `Remaining actions #6` acceleration-ideas ledger에 "post-C149 dense-primitive reduction: DetailedWaveformView signature dedup"으로 landed 표기(C137/C145/C146/C147/C148 스타일). 완료 시 상세 proof는 `docs/planning_queue/complete_action_item.md`로 이동하되, **source/build/focused-test proof only**로 명시하고 device responsiveness/perceived-delay gate 종결은 하지 않는다.
- `waste_action_item.md` 대상 아님(폐기 실험 아님).
- C149 global-canvas geometry cache row와 별개 항목으로 기록(중복 아님).

defer (이번 slice 밖, 요청 전제상 제외):
- waveform first-load/reload **disk `cache_hit=true` (cache_source=disk/combined_disk) 재사용 proof** — connected-iPad 로그가 본질적 gate(item 1 Remaining actions #7·#9). 시뮬레이터/source로 닫히지 않아 이번 전제에서 제외.
- retained CALayer/Metal-backed timeline surface — 더 큰 효과지만 범위/risk 큼, 별도 배치.

덱스 확인 포인트:
1. 채택 여부: DetailedWaveformView signature/width 이중계산 dedup을 다음 dense-primitive slice로 채택할지.
2. `.id(renderSignature)` byte-identical 보존을 acceptance 조건으로 잠글지(회귀 risk #2/#4).
3. 이 slice를 item 1 open 유지 하에 acceleration ledger에만 기록하는 정리 기준 승인 여부.
4. 검증을 focused test + generic build로 한정하고 device frame-time proof는 별도 배치로 미루는 것 승인 여부.
5. (미수정 보존) 현재 worktree clean 유지 — 크피디는 파일 수정하지 않았음.

덱스 판정:
- 수정채택. C150 waveform render-signature dedup으로 구현했고, 더 큰 planner-level
  clip index/cache slice는 별도 post-C150 후보로 남긴다. 이 packet은 live
  touch-latency item을 닫지 않으며 source/simulator/build proof만 인정한다.
