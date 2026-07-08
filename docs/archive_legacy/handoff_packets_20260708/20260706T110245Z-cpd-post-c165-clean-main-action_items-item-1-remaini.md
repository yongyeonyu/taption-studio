DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T110245Z-cpd
TIMESTAMP=2026-07-06T11:06:38Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T110245Z-cpd.json

역할: 크피디
범위: post-C165 clean main; ACTION_ITEMS item #1 (`touch-latency-procreate-class-input-pipeline`) Remaining action #6; simulator C165 budget log

읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `docs/planning_queue/complete_action_item.md` (C165/C164/C163 항목)
- `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
- `ios/Taption/UX/Release/VideoPlaybackUXController.swift`
- `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift` (rebuild caller 지점)
- `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift`
- `ios/Taption/UI/Release/ContentViewModel.swift` (composition state 선언)
- `ios/Taption/UI/Release/TimelineViewportCanvas.swift` (범위 확인용, 이번 권고 대상 아님)

결론:
- 권고 patch **1개**: `scheduleNLEMultisourcePlayerRebuild`에 **in-flight composition cache-key coalescing guard**를 추가해, 이미 동일한 composition signature로 빌드 중인(완료 전) rebuild task가 있을 때 두 번째 요청이 task를 cancel+restart하지 않고 pending 요청(focus seek / startsPlaybackWhenReady)만 병합하도록 한다. 이는 "reducing unnecessary AVPlayerItem rebuild" 방향(Remaining action #6)에 정확히 부합하고 simulator/unit로 검증 가능하다.
- 단, 이것은 **확정된 결함이 아니라 hypothesis**다. C165 로그의 `avplayer_item_rebuild_count max=2`는 fixture가 split을 강제하므로(초기 multiclip 1회 + split 후 cache-key 변경 1회) "정당한 2회"일 수도 있다. 그래서 patch 전에 **가장 싼 구분 실험**을 먼저 권한다(아래 findings 3).

findings:
1. rebuild 카운터의 유일한 증가 지점은 `VideoPlaybackUXController.preparePlayer`(`playerItemRebuildCount += 1`, VideoPlaybackUXController.swift:80). `consumePlayerItemRebuildCount()`(같은 파일:89)는 매 budget window마다 리셋되고, `ContentViewModel+Playback.swift:1650`의 `appendInteractionFrameBudgetFields`에서 `swiftui_playback_publish_budget` 샘플마다 소비된다. 즉 `max=2`는 "한 budget window 안에서 AVPlayerItem이 2번 새로 만들어졌다"는 의미다.
2. multiclip 경로에서 실제 AVPlayerItem 생성은 `scheduleNLEMultisourcePlayerRebuild`(ContentViewModel+NLEMulticlip.swift:2203) → 비동기 task 내 `prepareLoadedMediaPlayer(for: composition)`(:2355)로 일어난다. 이 함수는 상단에서 `compositionCacheKey`(:2213)를 계산하고, **완료된** player가 같은 key면 skip하는 `isNLEMultisourceCompositionReady` guard(:2217/:2446)는 있으나, **진행 중(in-flight) task**에 대한 same-cache-key dedup은 없다. cache-miss 시 매번 generation++(:2285), 직전 task cancel(:2307), composition 재빌드로 이어진다. 동일 signature 요청이 완료 전에 2번 들어오면 첫 빌드가 중간에 취소되고 두 번째가 처음부터 다시 AVPlayerItem을 만든다(=redundant rebuild). `frame_time_max_ms max=59.11`(≈60Hz 기준 3.5프레임 hitch)는 rebuild-유발 stall과 정합적이다.
3. 부분 dedup은 `scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded`(:2169)에만 있고, 이는 `pendingNLEMultisourcePlaybackGeneration` + playback-intent 기준이라 **일반 rebuild 경로 8+개 caller**(:83/:161/:242/:288/:514/:594/:734/:1271/:1404/:1626/:1698/:1764/:1868/:2144)에는 적용되지 않는다.
4. 진행 중 cache key를 저장하는 state는 없다(ContentViewModel.swift:311–316에 generation/task/pending flags만 존재). 리셋 지점은 `clearNLETimeline`(ContentViewModel.swift:861–865).
5. 대안(frame cadence 축소)은 근거가 약하다: `frame_time_p95_ms 24.51`의 source는 `playback_time_observer_callback_interval`(proxy, 실 vsync 아님, complete_action_item.md C164에 명시)이고 publish cadence는 이미 C107b/C109/C110/C111/C117/C127/C128/C129로 과도하게 coalesce돼 있다. 따라서 rebuild 경로가 더 명확한 타깃이다.

권고 patch 상세:
- 파일/함수: `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift` `scheduleNLEMultisourcePlayerRebuild` (:2203). 신규 stored var `nleMultisourceCompositionInFlightCacheKey: String?` (`ContentViewModel.swift:311–316` 인접).
- 동작: 완료-ready guard(:2217) 통과 후, `nleMultisourceCompositionTask != nil && nleMultisourceCompositionInFlightCacheKey == compositionCacheKey`이면 새 generation/새 task를 만들지 말고 (a) `focusFrame` seek, (b) `startsPlaybackWhenReady`/`preservingSelectionForEditingOnPlaybackStart`를 기존 pending 요청에 병합(`scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded`가 이미 쓰는 병합 패턴 재사용)만 하고 return. task 시작 시(:2307 이후) in-flight key 설정, 완료/실패/stale(:2402/:2440)과 `clearNLETimeline`(:861)에서 nil로 리셋.
- 로그: `nle_multisource_composition_rebuild_skipped`에 `status:"in_flight_same_cache_key_coalesced"` 값을 추가해 analyzer가 dedup 발생을 셀 수 있게 한다(additive, 문구 semantics 불변).

risks:
1. focus/seek 유실: coalesce 시 `focusFrame` seek과 playback 시작 의도를 반드시 병합해야 함. 누락하면 "playback_toggle_missing_player" 경로가 멈출 수 있음 → 기존 pending 병합 로직 재사용으로 완화.
2. cache key 완전성: `nleMultisourceWaveformCacheKey`가 composition에 영향 주는 모든 입력(clips + fps, track order 포함)을 담아야 함. 단 이 key는 이미 완료-ready guard(:2446)가 신뢰하는 동일 key이므로, 완료-guard가 안전하면 in-flight-guard도 동일 안전성(회귀 위험 추가 없음).
3. stranded in-flight: 무관한 generation bump으로 task가 취소될 때 in-flight key를 못 지우면 이후 정당한 rebuild가 막힐 수 있음 → 모든 task 종료 경로에서 리셋 필수.

focused tests (simulator, `TaptionTests/ContentViewModelTests`):
1. 신규: 동일 clips로 rebuild를 완료 전 2회 스케줄 → composition build/`prepareLoadedMediaPlayer` 및 generation 1회만 증가, 두 번째는 coalesce 로그.
2. 회귀: split 등으로 cache key가 바뀌면 정상적으로 새 rebuild 발생.
3. 회귀: coalesce 이후에도 playback-toggle-missing-player가 정상 재생 시작.
4. 기존 재실행: `playbackTickCoalescesDuplicateLivePositionFramePublisher` + C165 UITest `testNLEPlaybackPublishLogsBudgetForcedFixture` + `analyze_nle_perceived_delay.py --require-event interaction_frame_budget` — `avplayer_item_rebuild_count`가 증가하지 않음(이상적으로 감소), p95/max frame time 무회귀 확인.

가장 싼 구분 실험(patch 전 선행 권장): `nle_multisource_composition_rebuild_started`(:2309)에 `cache_key` 필드를 additive로 추가(현재 `rebuild_skipped`에만 있음). 그 뒤 C165 fixture 로그에서 같은 window의 2회 rebuild가 **동일 cache_key인지** 확인 → 동일하면 redundant(guard가 실효), 다르면 split로 인한 정당한 2회(=frame-budget는 이미 건강, 이번 patch는 defensive)임이 1줄 변경으로 판명됨.

docs updates:
- `docs/planning_queue/ACTION_ITEMS.md` item #1 Remaining action #6: 선택한 slice와 "source/simulator/build proof only, physical two-finger UITouch closure 아님" 한 줄.
- 완료 시 `docs/planning_queue/complete_action_item.md`에 `C166 NLE multisource rebuild in-flight coalescing` 항목(검증 명령/게이트 포함).

defer:
- physical same-direction two-finger UITouch slice proof (여전히 open, 이 patch로 닫히지 않음).
- 실측 CADisplayLink/vsync frame time, true layoutSubviews 카운팅.
- retained CALayer/Metal timeline surface, edit-time proxy-frame scrub 같은 더 큰 NLE100 아키텍처 pass.
- connected-iPad drag/touch feel 및 multiclip 재생 boundary rebuild 실기기 proof.

덱스 확인 포인트:
1. 선행 experiment(`rebuild_started`에 `cache_key` 추가) 먼저 돌려 "2회 rebuild가 동일 cache_key인지"를 확정할지, 아니면 방어적 guard를 바로 채택할지 판정.
2. `scheduleNLEMultisourcePlayerRebuild` in-flight coalescing이 owner 파일 경계(#1 owner는 TimelineTrackpad 계열)와 어긋나므로, 이 slice를 #1 Remaining action #6의 "non-NLE-engine acceleration / rebuild 감소"로 편입할지 별도 NLE 항목으로 뺄지 결정.
3. focusFrame/playback-intent 병합 정책을 기존 `scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded` 패턴과 통일할지.
4. 이 handoff는 파일 미수정(Read/Grep/Glob only) advisory이며, 실제 구현/검증/커밋은 덱스가 채택/수정채택/보류/폐기로 판정.
