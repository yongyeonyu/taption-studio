# Taption 실기기 성능 기록

이 문서는 **정확성 계약을 모두 통과한 물리 iPad 결과 중 가장 빠른 기록만**
상단에 유지한다. 더 느린 후보는 하단의 `패배한 방법`에 남겨 같은 접근을
반복하지 않도록 한다.

## 측정 계약

- 기준 소스: `2d7fedef52ee1416410cebe2b6dddc584c934a90`
- 설치 앱: `01.04.37 (469)`
- 기기: iPad Pro 12.9-inch 6세대 (`iPad14,6`), iPadOS `26.5.2`
- 화면: 최대 `120 Hz`, 가로 `1366 × 1024`
- fixture: `taption-perf-30m.mp4`, 30분, 자막 1,000개
- 클립 편집 fixture: 단일 비디오 트랙, 클립 300개, 자막 1,000개
- 주 지표: p95 지연시간. 낮을수록 좋다.
- 기록 인정 조건:
  - 제품의 scrub 모델 경로와 투영 좌표가 모든 줌 단계에서 단조롭게 이동한다.
  - 릴리스 프레임이 정확히 일치한다.
  - 실제 터치, 표시된 `CALayer`, 실제 `AVPlayer` 재생은 별도 물리 증거로 확인한다.
  - 편집 결과와 자막 동기화가 정확하다.
  - p95가 120Hz 한 프레임 예산 `8.333 ms` 이내다.

빌드, 물리 기기 XCTest, XCUI 실터치, 앱 내부 성능 계측은 서로 다른
증거로 취급한다. p95 통과는 디스플레이 구간 드롭이 0이라는 뜻이 아니다.

## 최고 기록과 현재 채택 구현

| 기능 | 현재 채택 알고리즘·함수 | 최고 p95 | 최고 기록 |
| --- | --- | ---: | --- |
| 0~100% 줌 scrub 스케줄링 | 공유 overlay의 retained `CALayer` + `TimelineRenderClock` + `TimelineScrubSeekCoalescer` + 배치 `AutomationLogger` | **4.660 ms** | `01.04.28`, 모델 경로 44/44 단계 PASS. 수치는 input→다음 display-link callback이며 화면 표시 완료 지연이 아님 |
| 0% 줌 scrub 스케줄링 | 위 공유 retained 플레이헤드 경로 | **4.610 ms** | `01.04.27`; 표시 완료가 아닌 scheduler 기록 |
| 0~100% 뷰포트 pan 계산 | `SubtitleSegmentMaterializationWindowCache.resolve`의 방향 편향 retained window + `TimelineViewportLayout` | **0.000833 ms** | `01.04.37`; 기존 계산 0.107750 ms 대비 99.227% 단축, window 변경 275→61 |
| 프레임→X / X→프레임 변환 | `TimelineFrameXCoordinateCache`의 스칼라 투영 | 뷰포트 기록에 포함 | frame→X는 O(1), X→frame은 정확한 경계 검색 O(log totalFrames) |
| 자막 길이 조정 | `SubtitleFrameTrackGestureManager.updateBoundaryDrag`의 준비된 preview-only 문맥 | **4.242 ms** | `01.04.37` |
| 자막 분할 | `splitSubtitleSegment` + `TimelineCache.replacingSegments`의 국소 구조 splice | **5.447 ms** | `01.04.15` |
| 자막 덮치기 | `deleteCoveredSubtitleSegment`의 연속 범위 치환 + 국소 cache splice | **5.631 ms** | `01.04.37` |
| 자막 1개 이동 | `SubtitleFrameTrackGestureManager.updateSegmentMove`의 preview-only 문맥 | **4.656 ms** | `01.04.37` |
| 자막 3개 이동 | `SubtitleFrameTrackGestureManager.updateSelectionMove`의 준비된 선택 문맥 | **4.706 ms** | `01.04.37` |
| 클립 트림 + 자막 ripple | `NLEMulticlipTimelinePlanner.adjustingClip`의 shorten hot path + `NLESubtitleTrimSync.DirectPlacementIndex` | **6.696 ms** | `01.04.37` |
| 클립 컷 + 걸친 자막 분할 | `splittingClip` + `DirectPlacementIndex.singleTopologyChange` | **5.988 ms** | `01.04.37` |
| 인접 클립 합치기 | `joiningAdjacentClip` + 단일 topology 변화 direct placement | **7.480 ms** | `01.04.37` |
| 클립 이동 + 자막 동반 이동 | `movingClip(toSameTrackIndex:)`의 1회 immutable reorder + pure-reorder ID direct placement | **6.604 ms** | `01.04.21` direct-reorder 반복 실행 |

공통으로 `NLESubtitleTrimSync.recomputedSubtitles`는
`TimelineClipIntervalIndex`로 이전 위치를 찾고, trim/reorder/cut/join은
`DirectPlacementIndex`로 배치한다. 결과가 이미 시간순이면 전체 정렬을
생략한다. 모호한 topology만 정확성 보존용 `SourceClipIntervalIndex`
fallback을 사용한다.

## 이번 실행과 직전 결과 비교

### 플레이해드·화면 드래그

직전 결과는 같은 fixture의 `01.04.36` 최종 실행이다.

| 지표 | 직전 `01.04.36` | 이번 `01.04.37` | 판정 |
| --- | ---: | ---: | --- |
| 전체 44단계 worst p95 | 5.170 ms | 7.890 ms | 52.6% 느림, 기존 최고 유지 |
| 전체 44단계 worst max | 8.250 ms | 14.230 ms | 기존 기록 유지 |
| 0% 줌 worst p95 | 5.170 ms | 5.550 ms | 7.4% 느림 |
| 0% 줌 worst max | 6.160 ms | 8.110 ms | 기존 기록 유지 |
| 뷰포트 candidate p95 | 0.000958 ms | **0.000833 ms** | 13.0% 빠름, 신기록 |
| 모델 scrub 경로 줌 단계 | 44/44 PASS | 44/44 PASS | 실제 touch injection 증거 아님 |
| 이동/릴리스 프레임 | PASS | PASS | 빈 프레임·단조 위반·릴리스 불일치 0 |
| 재생 좌표 투영 | centered/non-centered PASS | centered/non-centered PASS | AVPlayer timebase 실행 증거 아님 |

이번 전체 줌 scheduler p95 `7.890 ms`는 120Hz 예산 안이지만, 역대 최고
`4.660 ms`를 이기지 못했으므로 최고 기록을 교체하지 않는다.

위 D3 지연은 `EditingLatencyTierBProbe`가 입력 뒤 다음
`CADisplayLink` callback에서 확인한 값이다. 실제 `CALayer.presentation()`
좌표를 읽지 않으므로 “input-to-visible” 또는 실터치 지연으로 사용하지
않는다. XCUI/화면 녹화와 실제 AVPlayer 재생은 별도 검증 결과만 인정한다.

### 자막 편집

직전 결과는 `01.04.24` 자막 성능 최종 실행이다.

| 기능 | 직전 p95 | 이번 p95 | 결과 |
| --- | ---: | ---: | --- |
| 길이 조정 | 4.921 ms | **4.242 ms** | 13.8% 향상, 신기록 |
| 분할 | 7.302 ms | 7.179 ms | 1.7% 향상, 역대 5.447 ms 유지 |
| 덮치기 | 6.035 ms | **5.631 ms** | 6.7% 향상, 신기록 |
| 1개 이동 | 5.058 ms | **4.656 ms** | 7.9% 향상, 신기록 |
| 3개 이동 | 4.883 ms | **4.706 ms** | 3.6% 향상, 신기록 |

모든 항목이 `8.333 ms` 예산을 통과했다.

### 클립 편집

직전 결과는 `01.04.24` planner-hotpath 실행이다.

| 기능 | 직전 p95 | 이번 p95 | 결과 |
| --- | ---: | ---: | --- |
| 트림 + 자막 ripple | 7.443 ms | **6.696 ms** | 10.0% 향상, 신기록 |
| 컷 + 걸친 자막 분할 | 7.044 ms | **5.988 ms** | 15.0% 향상, 신기록 |
| 합치기 | 8.309 ms | **7.480 ms** | 10.0% 향상, 신기록 |
| 이동 + 자막 동반 이동 | 6.939 ms | 7.884 ms | 13.6% 느림, 역대 6.604 ms 유지 |

모든 항목이 클립 300개·자막 1,000개에서 `8.333 ms` 예산을 통과했다.

## 편집 기능 실기기 검증

- 물리 iPad 집중 XCTest: **11/11 PASS**
  - 단일 클립 trim surface
  - clip shorten/lengthen 및 뒤 클립 gapless ripple
  - trim 경계에 닿은 자막만 동기화
  - clip 이동 border/shadow/빨간 점선 방향 guide 정책
  - clip lane부터 subtitle lane까지 하나인 playhead bridge
  - global canvas 이동 중 subtitle editor focus 실시간 동기화
- XCUI 실터치 5개 묶음: **테스트 본문 미실행**
  - clip trim 실제 drag
  - clip drag/drop reorder
  - 재생 및 trackpad playhead 이동
  - gapless ripple
  - 클립당 자막 5개 중 trim 포함 자막 삭제
  - 원인: `Timed out while enabling automation mode`

따라서 물리 iPad 로직·앱 내부 직접 이동 성능은 통과했지만, 이번 세션의
합성 XCUI 실터치 동작을 PASS로 주장하지 않는다.

## 패배한 방법 — 다시 시도하지 말 것

### 플레이해드·드래그

| 패배한 방법 | 관측 결과 | 결론 |
| --- | --- | --- |
| `@Published` 재생 시계가 매 tick 전체 SwiftUI timeline body를 갱신 | p95 642.800 ms, max 767.490 ms, 44/44 단계 실패 | retained `CALayer` spine을 유지한다. |
| retained spine 없이 SwiftUI 플레이해드만 이동 | body 재평가와 전체 segment tree 재구축이 프레임 예산을 초과 | fallback 비교 외에는 활성화하지 않는다. |
| preview seek마다 JSON 2개를 encode/append | 비동기화만 했을 때 전체 줌 p95 6.290 ms | hot loop에서는 `TimelineScrubTelemetryAccumulator`에만 누적하고 release 때 1회 요약한다. |
| 움직임 중 매 tick materialization 범위를 교체 | window 변경 275회, p95 0.107750 ms | 방향 편향 retained window를 사용해 61회로 제한한다. |
| 0% 줌에서 고정 중앙 content translation으로만 보이게 함 | 빠르더라도 손가락 아래 플레이해드 이동 계약 위반 | 성능 후보에서 제외한다. |
| 프레임별 X 좌표 전체 배열 생성 | zoom/content width 변화마다 O(totalFrames) 재생성 | 두 스칼라 O(1) 해석 계산을 유지한다. |

### 자막 편집

| 패배한 방법 | 관측 결과 | 결론 |
| --- | --- | --- |
| 구조 편집마다 1,000개 자막/약 2,000개 row 전체 cache 재구축 | 분할 14.915~15.364 ms, 덮치기 13.256~15.812 ms | `TimelineCache.replacingSegments` 국소 splice를 유지한다. |
| ID index만 추가하고 전체 파생 cache는 계속 재구축 | 분할 9.519 ms, 덮치기 9.765 ms | index 단독 최적화로는 부족하다. |
| preview 중 매 tick canonical document/undo/save 반영 | 실시간 drag 예산과 단일 undo 계약을 동시에 해침 | preview-only 상태, release 1회 commit을 유지한다. |

### 클립 편집

| 패배한 방법 | I1 trim | I2 cut | I3 join | I4 move | 결론 |
| --- | ---: | ---: | ---: | ---: | --- |
| 초기 전체 source remap + 무조건 전체 sort | 16.229 | 14.608 | 15.761 | 17.470 | 폐기 |
| source interval index만 적용 | 7.785 | 7.174 | 8.161 | 8.389 | direct topology fast path보다 느림 |
| clip bucket 분할 | 8.812 | 7.819 | 9.090 | 9.006 | 300 clip 규모에서 부가 비용이 큼 |
| flat reorder만 적용 | 8.144 | 6.917 | 8.224 | 9.195 | 이동 자막 remap 병목을 해결하지 못함 |
| run merge 방식 | 8.109 | 7.320 | 8.787 | 9.586 | join/move 모두 열세 |
| planner shorten hot path만 적용 | 7.443 | 7.044 | 8.309 | 6.939 | shortcut은 유지하되 direct placement와 함께 사용해야 함 |

단위는 모두 p95 `ms`다. pure reorder의 ID direct placement는 I4 최고
`6.604 ms`를 만들었으므로 유지한다. clip bucket, flat reorder, run merge를
독립 최적화 전략으로 다시 도입하지 않는다.

## 증거 파일

- 이번 전체 줌:
  `ios/Reports/BetaDeviceTest/20260724T-benchmarking-global-drag-010437/beta-device-test.jsonl`
- 이번 자막 편집:
  `ios/Reports/BetaDeviceTest/20260724T-benchmarking-subtitle-010437/beta-device-test.jsonl`
- 이번 클립 편집:
  `ios/Reports/BetaDeviceTest/20260724T-benchmarking-clip-010437/beta-device-test.jsonl`
- 직전 전체 줌:
  `ios/Reports/BetaDeviceTest/20260724T-final-global-drag-30m1000-010436/final-global-drag-30m1000-010436.jsonl`
- 전체 줌 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-all-zoom-telemetry-batch-010428/beta-device-test.jsonl`
- 0% 줌 p95 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-all-zoom-async-log-010427/beta-device-test.jsonl`
- 자막 국소 splice 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-subtitle-performance-local-overlap-010415/beta-device-test.jsonl`
- 클립 이동 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-clip-performance-direct-reorder-repeat-010421/beta-device-test.jsonl`
- 물리 iPad 집중 테스트:
  `ios/Reports/Benchmarking-PhysicalEditing-010437.xcresult`
- XCUI 자동화 모드 실패:
  `ios/Reports/Benchmarking-PhysicalEditing-UI-010437.xcresult`

새 후보는 동일 fixture·동일 기기에서 정확성 계약을 먼저 통과하고, 이 문서의
해당 p95 최고 기록을 실제로 낮춘 경우에만 상단 기록을 교체한다.
