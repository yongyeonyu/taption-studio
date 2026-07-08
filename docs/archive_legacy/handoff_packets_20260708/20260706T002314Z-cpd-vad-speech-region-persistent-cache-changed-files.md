DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T002314Z-cpd
TIMESTAMP=2026-07-06T00:26:44Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T002314Z-cpd.json

역할: 크피디 (KPD / Claude Code CLI, bounded read-only support)
범위: VAD speech-region persistent cache changed files (읽기 전용, 파일 수정 없음)

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift
- ios/Taption/Core/Release/Media/WaveformAsyncLoader.swift
- ios/Taption/UI/Release/ContentViewModel+Waveform.swift
- ios/TaptionTests/Core/WaveformSpeechRegionAsyncLoaderTests.swift

결론:
- 코어 in-flight dedup / cancel-then-populate 계약 자체는 actor 직렬화 + line 485~499 순서 덕분에 실제로는 견고하다. 지금 봐야 할 것은 "테스트가 통과한다"가 아니라 "테스트가 무엇을 실제로 커버하지 못하는가"라는 false-confidence 쪽이다. 아래 5개는 코드 버그보다 **증명 경계/계약 비대칭** 문제이며, 덱스가 채택/보류 판정만 하면 되는 수준이다. 파일은 건드리지 않았고 dirty worktree 보존.

findings:

1) (concurrent in-flight 테스트 — 커버리지 착시) `testDetachedLoaderDeduplicatesConcurrentInFlightSpeechExtractionForSameFile`
   - 두 task 사이에 "first가 inFlight 등록을 마친 뒤 second가 도착"을 강제하는 barrier가 없다. secondTask는 sleep이 없어서, 스케줄 순서에 따라 second가 먼저 `extractionTask`를 만들고 즉시 완료→memory store 하는 경로(Order A)가 나올 수 있다. 이 경우 first는 **in-flight join이 아니라 cache-hit**로 처리되어, 정작 검증 대상인 `waiterIDs.insert` (진짜 in-flight 공유) 경로가 그 실행에서는 아예 안 밟힌다.
   - 결과적으로 `invocationCount == 1`은 dedup으로도, cache-hit로도 만족되므로 이름과 달리 "진짜 동시 in-flight 공유"를 보장하지 못한다. 실패 위험이 아니라 **통과해도 의도한 경로를 증명 못 하는** false-confidence다. (진짜로 flaky해질 유일한 시나리오 — retry가 제거 전 inFlight에 join — 은 `cancelledTask.value` await가 line 486 cancelWaiter까지 기다리므로 막혀 있음. 그 부분은 안전.)

2) (empty 계약 — layer 비대칭) 메모리 memoizer가 empty를 저장한다
   - `WaveformSpeechRegionDiskCache.store`는 `!ranges.isEmpty` 가드로 empty를 거부하지만, `WaveformAsyncSpeechRegionMemoizer.store`(L48)에는 empty 가드가 없다. (참고: 같은 파일의 Peak memoizer L35는 `!waveform.isEmpty` 가드가 있음 → 비대칭.)
   - 그래서 VAD가 empty를 반환하면 **디스크엔 안 남지만 메모리엔 남아** 동일 세션 재요청 시 재추출 없이 empty를 그대로 재사용한다. `testDetachedLoaderDoesNotPersistEmptySpeechRegions`가 `invocationCount == 2`를 얻는 건 오직 중간에 `resetSpeechRegionCachesForTesting(includeDisk:false)`로 메모리를 비웠기 때문이다. 즉 이 테스트는 "empty는 항상 재시도된다"를 증명하지 않고 **디스크 미persist만** 증명한다. transient VAD 실패가 세션 내내 "stuck empty"가 될 수 있는지에 대한 결정 필요.

3) (asset load without cacheKey — "persistent cache" 적용 경계)
   - `resolvedCacheKey(for: WaveformSpeechRegionAssetLoadRequest)`는 `request.cacheKey`가 nil/empty면 nil을 반환 → loader L438 guard 실패 → memoizer/disk 둘 다 우회하고 매번 재추출. dedup도 persist도 없음.
   - ContentViewModel 경로상 세 번째 fallback(L106~126)은 `cacheKey: selectedPhotoLibraryVideoIdentifier`인데 이게 nil일 수 있는 일반 player asset이면 **speech-region persistent cache가 전혀 적용되지 않는다.** "persistent cache 들어갔다"는 진술이 asset+무cacheKey 경로엔 해당 안 됨. 범위 진술 시 이 경계 명시 필요.

4) (priority 테스트 — 텍스트 grep 기반 착시) `testStandaloneSpeechRegionTasksDeclareUtilityPriority`
   - 소스 문자열 `contains`로 `.userInitiated` 부재를 단언한다 → 런타임 priority가 아니라 텍스트 존재만 증명. 브리틀.
   - 게다가 speech-region의 **combined 경로**(`WaveformSpeechRegionCombinedAsyncLoader`, WaveformAsyncLoader.swift L756 및 memoizer L450)는 실제로 `Task(priority: .userInitiated)`를 쓴다. "speech region = utility" 의도와 상충하지만 이 테스트 대상 파일(WaveformSpeechRegionAsyncLoader.swift)만 읽으므로 잡히지 않는다. 의도가 combined 포함이면 미커버.

5) (device proof boundary)
   - AGENTS.md의 최신 실기기 proof는 `01.00.40 (96)` C125/C126 **viewport static text / high-zoom render-window**로, 이번 VAD `tpvad`(schema v1) / combined `tpwvad` on-disk persistent cache와 무관한 렌더링 작업이다.
   - 이번 배치는 `.cachesDirectory`에 새 파일 포맷을 쓰는데, 검증은 unit test + 소스 문자열 test뿐이다. **앱 재실행 후 disk 복원, cachesDirectory OS purge 대응, prune(24 files / 16MB) 실동작**은 실기기/통합 증거가 없다. 이 배치를 "device-validated"로 보고하면 false confidence. 최소한 재실행-후-cache_source=disk 로그 한 번은 실기기에서 잡아야 경계가 닫힌다.

defer (이번 범위 밖, 크피디가 판단/구현하지 않음):
- finding 2·4 의 계약 결정(메모리 empty 가드 추가 여부, priority 테스트를 behavioral로 바꿀지)은 owner file 수정이므로 덱스 몫.
- 실기기 relaunch cache proof 수집(위 finding 5)은 device 검증 범위 → 덱스/사용자 승인 하에 진행.
- combined loader(.userInitiated) priority 정합성은 별도 owner(WaveformAsyncLoader.swift) 변경이라 이번 slice에서 손대지 않음.
- release/commit/push/TestFlight/account 관련 없음.

덱스 확인 포인트:
- finding 1: concurrent 테스트에 "first inFlight 등록 완료까지 second 대기"를 강제할 barrier(예: first가 extraction 진입했음을 알리는 신호 후 second 시작)를 넣어 in-flight join 경로를 확정 커버할지.
- finding 2: 메모리 memoizer의 empty 정책을 디스크와 맞춰 empty 미저장으로 통일할지, 아니면 "empty도 캐시"가 의도인지 확정. 후자면 테스트 이름/주석에 경계 명시.
- finding 3: asset+cacheKey nil 경로에 persistent cache가 의도적으로 미적용인지, 아니면 cacheKey 유도(파일 경로 기반 등) 보강이 필요한지.
- finding 5: 이번 VAD persistent-cache 배치의 device proof를 별도로 잡을지, 아니면 로컬 unit 증거까지만으로 닫고 AGENTS의 device-proof 문구와 분리 기재할지.
