DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T114102Z-cpd
TIMESTAMP=2026-07-06T11:44:53Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T114102Z-cpd.json

I have everything I need. Compiling findings.

```
DEX_REVIEW_READY
역할: 크피디
범위: NLE multisource rebuild coalescing C169
읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift (scheduler + call sites + cache key)
- ios/Taption/UI/Release/ContentViewModel+PlaybackTimeline.swift:127-135 (playback-toggle entry)
- ios/Taption/UI/Release/ContentViewModel.swift:306-316, 861-865 (state + teardown)
- ios/TaptionTests/UI/ContentViewModelTests+NLERuntimeRestore.swift (existing rebuild/reattach coverage + async event harness)

결론:
읽기 전용 리뷰만 수행. 파일은 수정하지 않았고 dirty worktree 없음(clean main). 현재 rebuild
경로에는 부분적 coalescing만 있고, **동일 clip signature(cacheKey)에 대한 in-flight 빌드를 재사용하는
가드가 없다.** 그래서 playback toggle / import / runtime asset attachment이 겹칠 때 같은 컴포지션을
cancel 후 처음부터 다시 빌드하는 중복이 발생한다. 가장 좁고 안전한 해법은 "in-flight cacheKey dedup"
가드 1개 + state 1개 추가다. cacheKey는 clip/track/source/fps/media identity를 모두 포함(2611-2655)하므로
같은 key = 동일 컴포지션이 보장되어 coalescing이 correctness-safe하다.

findings:

[F1] 중복 근원: private scheduleNLEMultisourcePlayerRebuild에 in-flight signature 가드 없음
  file: ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift:2249-2365
  - 2264-2293 `isNLEMultisourceCompositionReady` skip은 **player가 이미 준비된 뒤에만** 성립한다
    (2492-2500: player != nil + waveformSourceID/cacheKey 매칭 필요). 즉 첫 빌드가 아직 진행 중이면
    이 skip은 절대 걸리지 않는다.
  - 그 결과 첫 빌드가 끝나기 전에 같은 cacheKey로 다시 호출되면 2331 generation++,
    2353 `nleMultisourceCompositionTask?.cancel()`, 2365 새 Task로 **동일 컴포지션을 처음부터 재빌드**한다.
  - 여기에는 "지금 building 중인 cacheKey"를 기억하는 state가 없다(ContentViewModel.swift:311-316에
    generation/task는 있으나 in-flight cacheKey 없음).

[F2] Playback toggle이 in-flight import 빌드를 버린다 (핵심 사용자 경로)
  file: ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift:2223-2246,
        ContentViewModel+PlaybackTimeline.swift:127-135
  - media_open(83-86) / replaceNLETimelineWithBatchMedia(161-164)는
    startsPlaybackWhenReady=false로 스케줄 → 2337-2338에서 pendingNLEMultisourcePlaybackGeneration=nil.
  - 빌드 완료 전 사용자가 재생 → PlaybackTimeline:130 player==nil →
    scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded.
  - 2223 재사용 가드는 `pendingNLEMultisourcePlaybackGeneration == nleMultisourceCompositionGeneration`
    를 요구하는데, import가 pending을 nil로 만들었으므로 **가드 실패** → 2240으로 낙하 →
    2353에서 진행 중인 import Task를 cancel하고 동일 signature를 재빌드. 첫 빌드 시간이 통째로 낭비되고
    체감 재생 지연이 늘어난다.
  - 즉 현재 재사용 가드는 "generation 동일"만 보고 "cacheKey 동일"은 안 봐서 너무 좁다.

[F3] project_metadata 이중 스케줄 (참고 — 현재는 대체로 안전하지만 fragile)
  file: ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift:288-289, 2139-2150, 2308-2329
  - project_metadata는 scheduleNLEMultisourcePlayerRebuild + scheduleNLEPhotoLibraryRuntimeReattachmentIfNeeded
    를 연달아 호출. 첫 스케줄이 asset 부재면 2308에서 missing_runtime_asset로 bail(Task 미시작),
    이후 reattach 완료가 2144에서 다시 스케줄 → 직렬화되어 지금은 중복 아님.
  - 단, reattach 경로가 여러 번 트리거되면(2091 cancel은 있으나 완료 콜백이 각각 schedule 호출) 같은
    signature 재빌드가 재발할 수 있다. F1 가드가 있으면 이 경로도 자동으로 흡수된다.

[F4] cacheKey는 coalescing 안전 기준으로 충분
  file: ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift:2611-2655
  - key에 id/kind/track/order/timeline frame·time/source frame·time/duration/fps/size/media identity가
    모두 포함 → 동일 key면 컴포지션 동일. in-flight 빌드는 정의상 모든 asset이 존재할 때만 시작(2308)되며,
    reattach는 asset 부재 clip에서만 동작(2117)하므로 "같은 key인데 asset만 바뀐" 케이스는 in-flight
    빌드와 공존 불가 → key 기반 coalescing이 stale asset을 재사용할 위험 없음.

제안 (가장 좁고 안전한 coalescing 전략 — Dex 구현용, KPD는 미적용):
  1. state 1개 추가: ContentViewModel.swift에 `var inFlightNLEMultisourceCompositionCacheKey: String?`
     (311-316 블록 옆).
  2. scheduleNLEMultisourcePlayerRebuild 내부, compositionCacheKey 계산(2260) 이후 /
     isNLEMultisourceCompositionReady(2264) 및 missing-asset bail(2308) **통과 후**,
     generation++(2331) **직전에** 가드 추가:
        if nleMultisourceCompositionTask != nil,
           inFlightNLEMultisourceCompositionCacheKey == compositionCacheKey {
            // 같은 signature가 이미 building 중 → cancel/restart 금지, 의도만 merge
            if startsPlaybackWhenReady {
                pendingNLEMultisourcePlaybackGeneration = nleMultisourceCompositionGeneration
                pendingNLEMultisourcePlaybackPreservesSelection =
                    pendingNLEMultisourcePlaybackPreservesSelection || preservingSelectionForEditingOnPlaybackStart
            }
            if let focusFrame { /* 2265-2272와 동일하게 clamp 후 seek */ }
            logAutomation("nle_multisource_composition_rebuild_coalesced", ...)  // 신규 event
            return   // ← 2336-2339의 pending=nil 리셋에 도달하지 않으므로 재생 의도 downgrade 방지
        }
  3. in-flight key lifecycle: 2332 이후 `inFlightNLEMultisourceCompositionCacheKey = compositionCacheKey`
     설정. 완료(2449 부근)·실패(2486 부근)·stale(2388/2470 guard 통과 후)에서 해당 generation일 때만
     nil로 clear. 또한 ready-skip(2277 부근)·missing-asset bail(2328 부근)에서도 nil 유지 확인.
     ContentViewModel.swift:861-865 및 2331 리셋 블록(322-328)에도 nil 추가.
  4. (선택) 2223의 기존 playback 재사용 가드는 F2를 위해 "generation 동일 OR in-flight cacheKey 동일"로
     넓히거나, 3의 F1 가드가 상위에서 흡수하도록 두면 됨. 최소 변경은 F1 가드만 추가하는 것.
  주의: signature가 다른 실제 편집(clip_move/split 등)은 cacheKey가 달라 가드에 안 걸리고 기존대로
        cancel+restart(latest-wins)를 유지 → over-coalescing 없음.

defer:
- 실제 patch 적용/빌드/검증은 Dex 소관(KPD는 Read/Grep/Glob only, 미적용).
- debounce(시간 기반) 도입은 범위 밖. frame drop 이슈가 아니라 중복 빌드 이슈이므로 signature dedup으로 충분.
- reattach 재트리거 dedup(F3)은 F1 가드로 흡수되면 별도 작업 불필요 — 별도 필요 여부는 Dex 판단.

tests to add (ios/TaptionTests/UI/ContentViewModelTests+NLERuntimeRestore.swift — 기존 recorder/async event 헬퍼 재사용):
- T1 test_scheduleRebuild_coalescesDuplicateSameSignatureCalls:
    같은 clips로 rebuild를 완료 전 2회 트리거 → `nle_multisource_composition_rebuild_started` 1회만,
    2번째는 `_coalesced`(신규 event) 기록, generation 1회만 증가.
- T2 test_playbackToggle_duringInFlightImportRebuild_reusesBuild (F2 회귀):
    media_open 빌드 in-flight 상태에서 scheduleNLEMultisourcePlayerRebuildForPlaybackIfNeeded 호출 →
    두 번째 `_started` 없음, 최종적으로 재생 시작(pending playback 의도가 기존 generation에 merge),
    `_completed`의 starts_playback_when_ready 반영.
- T3 test_coalescedEditCall_doesNotDowngradePlaybackIntent (F2 경계):
    startsPlaybackWhenReady=true 빌드 진행 중 startsPlaybackWhenReady=false 편집 호출이 같은 signature로
    coalesce → pendingNLEMultisourcePlaybackGeneration가 nil로 리셋되지 않음, 재생 정상 시작.
- T4 test_differentSignature_stillCancelsAndRestarts (over-coalescing 방지 회귀):
    빌드 in-flight 중 clip 편집(cacheKey 변경) → generation 증가 + 새 `_started` 발생(이전 Task는 stale 처리).
- T5 test_photoLibraryReattach_afterInFlightBuild_noRedundantRebuild (F3):
    reattach 완료가 이미 동일 signature 빌드를 재빌드하지 않음(coalesced 또는 skip) 확인.

덱스 확인 포인트:
- (판정) in-flight cacheKey dedup 가드를 채택할지, 아니면 F2만 겨냥해 2223 재사용 가드를 cacheKey까지
  확장하는 최소안으로 갈지 결정.
- (state) inFlightNLEMultisourceCompositionCacheKey clear 지점(완료/실패/stale/teardown 322-328,
  ContentViewModel.swift:861-865)을 빠짐없이 넣었는지 patch 시 검증 — 하나라도 누락되면 stale key로
  잘못된 coalesce 위험.
- (event) 신규 `nle_multisource_composition_rebuild_coalesced` automation event 스키마를
  test_result/analyzer 기대치와 맞출지 확인(기존 rebuild event 계열과 field 정합).
- (검증) focused 테스트만: ContentViewModelTests+NLERuntimeRestore 대상 XCTest/Swift Testing run + build.
```

Dex 확인: 이 packet은 read-only 리뷰라 파일 미수정·worktree clean 유지했고, 위 stdout이 handoff 파일로 회수될 산출물입니다. 코드 라인 참조는 모두 현재 main 기준으로 확인했습니다.
