# Taption 실기기 성능 기록

이 문서는 **정확성 계약을 모두 통과한 물리 iPad 결과 중 가장 빠른 기록만**
상단에 유지한다. 더 느린 후보는 하단의 `패배한 방법`에 남겨 같은 접근을
반복하지 않도록 한다.

## 측정 계약

- 기존 전체 성능 기준 소스: `7e30a8e71eac2af514847147e82e0c55597b8961`
- 기존 전체 성능 설치 앱: `01.04.38 (470)`
- 최신 프로젝트 열기 후보: `1ef7180e8bcef9f5b6bcd203d519b0693ee089a0`
  기반 작업 트리, `01.05.01 (533)`
- 기기: iPad Pro 12.9-inch 6세대 (`iPad14,6`), iPadOS `26.5.2`
- 화면: 최대 `120 Hz`, 가로 `1366 × 1024`
- fixture: `taption-perf-30m.mp4`, 30분, 자막 1,000개
- 클립 편집 fixture: 단일 비디오 트랙, 클립 300개, 자막 1,000개
- 프로젝트 열기 fixture:
  `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide`, Photos 영상
  28분 12초, 프로젝트 모델 101,555프레임, 현재 원본 자막 643개
- 프로젝트 열기 비교: `01.04.42 (474)` 기준선 대
  `01.04.43 (475)` 후보. 후보는 `22062d8c5423a74673e372dbf6e2141bd345b66b`
  기반 작업 트리에서 측정했다.
- 주 지표: p95 지연시간. 낮을수록 좋다.
- `f591d14f9` 이후 수락 계약은 재생·탐색·seek·scrub·drag 전부에서
  플레이헤드 전체의 중앙 X를 고정하고, 눈금·파형·클립·자막을 하나의
  타임라인으로 그 아래 이동시키는 것이다. visible playhead X 이동을
  요구했던 과거 수치는 성능 참고값일 뿐 현재 최고 기록으로 인정하지
  않는다.
- 기록 인정 조건:
  - 제품의 scrub 모델 경로와 투영 좌표가 모든 줌 단계에서 단조롭게 이동한다.
  - 릴리스 프레임이 정확히 일치한다.
  - 실제 터치, 표시된 `CALayer`, 실제 `AVPlayer` 재생은 별도 물리 증거로 확인한다.
  - 편집 결과와 자막 동기화가 정확하다.
  - p95가 120Hz 한 프레임 예산 `8.333 ms` 이내다.

빌드, 물리 기기 XCTest, XCUI 실터치, 앱 내부 성능 계측은 서로 다른
증거로 취급한다. p95 통과는 디스플레이 구간 드롭이 0이라는 뜻이 아니다.

`8.333 ms`는 **120Hz 표시(display-presentation) p95** 기준이며, 이 문서의
드래그/자막/클립 hot-path 표는 전부 이 기준으로 판정한다. 별도로
**240Hz 동기 작업 예산 `4.167 ms`**(`InteractionFrameBudgetPolicy.
targetRefreshHz`)가 GPU drawable-wait 등 다른 게이트에 적용되며, 이 문서의
p95 표와는 다른 지표다 — 두 수치를 섞어서 인용하지 않는다. 전체 계약
문구와 4구간 측정 방법(동기 입력 경로/표시/프리뷰 seek/decoder settle)은
`docs/quality_validation/VALIDATION.md`의 "Absolute timeline synchronization
contract"가 원본이다.

## 최고 기록과 현재 채택 구현

| 기능 | 현재 채택 알고리즘·함수 | 최고 지연·p95 | 최고 기록 |
| --- | --- | ---: | --- |
| Photos 기반 대형 프로젝트 열기 | `scheduleProjectOpenWaveformLoadAfterPlayerReady` + `ProjectOpenWaveformGatePolicy`로 AVPlayer 준비를 먼저 끝내고, 파형 추출은 bounded gate 뒤 `.utility` 작업으로 실행 | **플레이어 준비 983 ms** | `01.04.43`; 직전 13,247 ms 대비 92.6% 단축. 프로젝트 셸 94 ms, 자막 retained surface 267 ms, media attach 735 ms |
| 동일 NLE 프로젝트 재열기 파형 | 정확한 `nleMultisourceWaveformCacheKey` + player-ready/interaction-idle gate + `prepareProjectBundledWaveformRestore` detached utility 준비 + bounded MainActor apply | **164 ms background / 2 ms apply** | `01.05.01`; 162,488 peaks, 재추출 0회. 파형보다 첫 입력을 우선하며 첫 drag p95 4.814 ms |
| 0~100% 뷰포트 pan 계산 | `SubtitleSegmentMaterializationWindowCache.resolve`의 방향 편향 retained window + `TimelineViewportLayout` | **0.000833 ms** | `01.04.37`; 기존 계산 0.107750 ms 대비 99.227% 단축, window 변경 275→61 |
| 프레임→X / X→프레임 변환 | `TimelineFrameXCoordinateCache`의 스칼라 투영 | 뷰포트 기록에 포함 | frame→X는 O(1), X→frame은 정확한 경계 검색 O(log totalFrames) |
| 자막 길이 조정 | `SubtitleFrameTrackGestureManager.updateBoundaryDrag`의 준비된 preview-only 문맥 | **4.242 ms** | `01.04.37` |
| 자막 분할 | `splitSubtitleSegment` + `TimelineCache.replacingSegments`의 국소 구조 splice | **5.447 ms** | `01.04.15` |
| 자막 덮치기 | `deleteCoveredSubtitleSegment`의 연속 범위 치환 + 국소 cache splice | **5.631 ms** | `01.04.37` |
| 자막 1개 이동 | `SubtitleFrameTrackGestureManager.updateSegmentMove`의 preview-only 문맥 | **4.656 ms** | `01.04.37` |
| 자막 3개 이동 | `SubtitleFrameTrackGestureManager.updateSelectionMove`의 준비된 선택 문맥 | **4.677 ms** | `01.04.38` |
| 클립 트림 + 자막 ripple | `NLEMulticlipTimelinePlanner.adjustingClip`의 shorten hot path + `NLESubtitleTrimSync.DirectPlacementIndex` | **5.363 ms** | `01.04.38`; 결과 정확성 검사는 측정 직후 별도 게이트 |
| 클립 컷 + 걸친 자막 분할 | `splittingClip` + `DirectPlacementIndex.singleTopologyChange` | **5.798 ms** | `01.04.38`; 결과 정확성 검사는 측정 직후 별도 게이트 |
| 인접 클립 합치기 | `joiningAdjacentClip` + 단일 topology 변화 direct placement | **6.933 ms** | `01.04.38`; 결과 정확성 검사는 측정 직후 별도 게이트 |
| 클립 이동 + 자막 동반 이동 | `movingClip(toSameTrackIndex:)`의 1회 immutable reorder + pure-reorder ID direct placement | **6.604 ms** | `01.04.21` direct-reorder 반복 실행 |

공통으로 `NLESubtitleTrimSync.recomputedSubtitles`는
`TimelineClipIntervalIndex`로 이전 위치를 찾고, trim/reorder/cut/join은
`DirectPlacementIndex`로 배치한다. 결과가 이미 시간순이면 전체 정렬을
생략한다. 모호한 topology만 정확성 보존용 `SourceClipIntervalIndex`
fallback을 사용한다.

## 절대 중앙 고정 계약 재측정 기준

현재 계약을 모두 통과한 timeline drag/scrub 최고 기록은 아직 없다. 다음
후보는 플레이헤드 handle/tail의 중앙 X 불변, 전체 타임라인의 동시 이동,
정확한 프레임·선택·하이라이트, 실제 AVPlayer 재생을 먼저 증명해야 한다.
그 뒤에만 아래 과거 scheduler 기준과 비교한다.

현재 알려진 구체적 잔여 사유(코드 확인됨): 재생 중에는 리테인드 4레인
(연속 시간 기반 오프셋)과 Metal 파형(양자화 프레임 기반 오프셋)이 같은
샘플 시각에서 서로 다른 값을 발행해 최대 `0.5 × pointsPerFrame`까지
벌어진다 — 레인 허용치 `contentOffsetTolerance` 0.5pt의 8배이며, 고배율
줌에서는 수십 pt급이다. 정지 중에는 앵커 정책이 양자화해 일치한다.
드래그 경로의 프레임·선택·하이라이트 동기화 검증은 별도로 진행 중이며
최신 상태는 `KPD_OWNER_DIRECTIVES.md`가 원본이다. 그 결과가 이 문서의
최고 기록으로 승격되려면 위 재생 중 이중 발행 문제가 먼저 닫혀야 한다.

| 과거 참고 경로 | 기존 p95 | 현재 용도 |
| --- | ---: | --- |
| 일반 모드 실제 첫 drag | 4.814 ms | 새 중앙 고정 구현의 성능 비교 기준 |
| 소프트 키보드 편집 중 drag | 5.840 ms | 키보드 first responder 유지 비교 기준 |
| 0~100% 줌 scheduler | 4.660 ms | 표시 완료가 아닌 callback 비용 하한 참고 |
| 0% 줌 scheduler | 4.610 ms | 표시 완료가 아닌 callback 비용 하한 참고 |

## 01.05.01 `How-to-Filter` 첫 드래그 실기기 실행

물리 iPad Pro 12.9-inch 6세대, iPadOS `26.5.2`, 앱 `01.05.01 (533)`에서
관리 프로젝트 브라우저의 원본 프로젝트를 두 번 열었다. XCUI는 프로젝트
행 tap 반환 직후 추가 접근성 조회 없이 첫 drag를 요청했고, 새 회귀
assertion은 그 첫 gesture 자체가 저장 프레임을 바꾸지 않으면 실패한다.

| 지표 | 실행 1 | 실행 2 | 판정 |
| --- | ---: | ---: | --- |
| 첫 drag 전 저장 프레임 | 48,083 | 48,083 | 동일 원본 기준 |
| 첫 drag 후 프레임 | **48,195** | **48,195** | 첫 gesture 소비 PASS |
| touch move→visual p95 | **4.814 ms** | **5.057 ms** | 둘 다 8.333 ms 이내 |
| touch move→visual max | 5.347 ms | 5.552 ms | 둘 다 8.333 ms 이내 |
| touch sample rate | 114.281 Hz | 117.651 Hz | 합성 XCUI 표본; display target은 120 Hz |
| project-open main-actor sample p95 | **288.754 ms** | 290.029 ms | 직전 344.620 ms 대비 최고 표본 16.2% 단축 |
| 프로젝트 파형 background 준비 | 164 ms | 168 ms | drag 종료 뒤 연속 idle 확인 후 시작 |
| 프로젝트 파형 MainActor apply | 2 ms | **1 ms** | bounded publish |
| 프로젝트 파형 재추출 | 0회 | 0회 | exact 162,488 peaks 재사용 |

파형 bundle의 파일 읽기, SHA-256, binary decode와 8단계 render cache 생성은
모두 detached `.utility` executor에서 수행한다. 결과는 player item,
project URL, composition fingerprint, generation, waveform request ID를
다시 확인한 뒤 MainActor에서 적용한다. 실행 2에서 첫 drag 종료 시각은
`19:47:35.613Z`, 파형 준비 시작은 `19:47:36.484Z`로, 750 ms 연속 idle
gate를 지나기 전에는 cache 작업이 첫 입력과 겹치지 않았다.

## 01.05.00 `How-to-Filter` 프로젝트 실기기 실행

물리 iPad Pro 12.9-inch 6세대, iPadOS `26.5.2`, 앱 `01.05.00 (532)`에서
관리 프로젝트 브라우저의 원본 이름을 정확히 일치시켜 실행했다. 복사본은
측정 대상에서 제외했다.

### 프로젝트 열기·파형

| 지표 | 최초 실행 | 재실행 | 결과 |
| --- | ---: | ---: | --- |
| 프로젝트 행 touch→셸·자막 첫 표시 | 74 ms | 64 ms | 즉시 편집 shell 유지 |
| touch→Photos 영상 attach | 649 ms | 520 ms | 19.9% 단축 |
| touch→NLE player ready | 918 ms | 1,470 ms | 재실행 표본은 552 ms 느림; 파형 승자 판정과 분리 |
| touch→파형 전체 ready | 34,376 ms | **664 ms** | **98.1% 단축, 후보 채택** |
| 파형 load 자체 | 31,094 ms, 추출 | **0 ms, 프로젝트 asset 복원** | 162,488 peaks |
| 프로젝트 asset 백그라운드 저장 | 245 ms | 불필요 | 편집·재생 경로와 분리된 `.utility` 작업 |
| main actor 첫 resume delay | 506.855 ms | **30.271 ms** | 94.0% 단축 |

최초 실행은 영상·자막·드래그를 먼저 활성화하고 파형을 background에서
추출한다. 추출 완료 후 exact NLE composition fingerprint와 peaks를
프로젝트 자산에 저장한다. 재실행은 이 자산을 즉시 복원하며 composition
rebuild가 시작되어도 기존 peaks를 지우지 않는다. 클립 trim·cut·이동처럼
composition signature가 달라지면 fingerprint가 달라져 오래된 peaks를
재사용하지 않는다.

### 편집 모드 실제 드래그

앱의 `input_touch_trackpad_drag_summary`에서 touch move→다음 retained
visual update를 측정했다. XCTest 전체 action 시간은 XCUI 이벤트 합성과
접근성 snapshot 비용을 포함하므로 120Hz 판정값으로 사용하지 않는다.

| 모드 | 실행 결과 | p50 | p95 | max | 120Hz 판정 |
| --- | --- | ---: | ---: | ---: | --- |
| 일반 | 1/1 PASS | 3.150 ms | **5.813 ms** | 6.375 ms | PASS |
| 자막 편집 + 소프트 키보드, drag 1 | 1/1 PASS의 첫 gesture | 4.609 ms | **5.867 ms** | 6.280 ms | PASS |
| 자막 편집 + 소프트 키보드, drag 2 | 1/1 PASS의 둘째 gesture | 4.973 ms | **5.840 ms** | 5.991 ms | PASS |
| 자막 편집 + 외부 키보드 | 테스트 본문 실행 후 전제 FAIL | — | — | — | 실기기에 외부 키보드가 없어 측정 불가 |

외부 키보드 실행에서는 자막 편집과 text first responder까지 정상
진입했지만 실제 소프트 키보드 높이 `498 pt`가 표시됐다. 강제 레이아웃이나
가짜 hardware flag를 사용하지 않는 fail-closed 계약에 따라 성능값을
생성하지 않았다.

## 이번 실행과 직전 결과 비교

### `How-to-Filter` 프로젝트 열기

앱 내부 이벤트는 프로젝트 행 touch-down을 0 ms로 삼는다. XCUI 수치는
접근성 트리 snapshot 비용까지 포함하므로 앱 이벤트와 같은 지표로 섞지
않는다.

| 앱 내부 지표 | 직전 `01.04.42` | 이번 `01.04.43` | 판정 |
| --- | ---: | ---: | --- |
| 프로젝트 셸/자막 모델 준비 | 별도 FCPXML trace 없음 | 94 ms | FCPXML도 표준 project-open trace에 포함 |
| 실제 자막 retained surface 첫 rebuild | 205 ms | 267 ms | 62 ms 느림, 여전히 media attach 전에 표시 |
| Photos media attach 완료 | 685 ms | 735 ms | 50 ms 느림 |
| AVPlayer ready | 13,247 ms | **983 ms** | **92.6% 단축, 후보 채택** |
| 파형 추출 시작 | 685 ms, player와 동시 `.userInitiated` | 1,139 ms, player ready 뒤 `.utility` | 첫 프레임 우선; UI를 막지 않는 background lane |

후보 trace는 셸 94 ms → media attach 735 ms → player ready 983 ms →
파형 시작 1,139 ms 순서를 보였다. 파형 gate는 player failure/unavailable
또는 5초 timeout에도 fail-open해 파형 자체가 영구 대기하지 않는다.

| XCUI 관측 지표 | 직전 `01.04.42` | 후보 `01.04.43` | 판정 |
| --- | ---: | ---: | --- |
| 접근성에서 global canvas 탐지 | 13,472 ms | 13,277 ms | 1.4% 단축 |
| 접근성에서 subtitle surface 탐지 | 14,495 ms | 14,303 ms | 1.3% 단축 |
| 첫 드래그 프레임 변경 | 1,662 ms | 1,519 ms | 8.6% 단축 |
| 탭→재생 프레임 전진 | 20,850 ms | 20,353 ms | 2.4% 단축 |
| play 요청→프레임 전진 | 1,089 ms | 909 ms | 16.5% 단축 |

XCUI 탐지 지연은 제품 로그의 94~983 ms 준비 시간보다 훨씬 크므로
“화면이 13초 동안 비어 있었다”는 증거가 아니다. 후보 실행은 물리 iPad
1/1 PASS였고 캡처에서 영상·자막 블록·내부 텍스트·클립 레인을 확인했다.
최종 코드 재시도 2회는 iPad Automation Mode 초기화 timeout으로 제품
본문이 0개 실행되어 별도 인프라 실패로 남긴다.

### 플레이해드·화면 드래그

직전 결과는 같은 fixture의 `01.04.38` 최종 실행이다.

| 지표 | 직전 `01.04.38` | 이번 `01.04.43` | 판정 |
| --- | ---: | ---: | --- |
| 전체 44단계 worst p95 | 8.260 ms | 7.630 ms | 7.6% 향상, 역대 4.660 ms 유지 |
| 전체 44단계 worst max | 8.460 ms | 8.670 ms | 2.5% 느림 |
| 0% 줌 worst p95 | 5.480 ms | 7.630 ms | 39.2% 느림, 역대 4.610 ms 유지 |
| 0% 줌 worst max | 8.250 ms | 8.670 ms | 5.1% 느림 |
| 뷰포트 candidate p95 | 0.001625 ms | 0.001708 ms | 5.1% 느림, 역대 0.000833 ms 유지 |
| 모델 scrub 경로 줌 단계 | 44/44 PASS | 44/44 PASS | 실제 touch injection 증거 아님 |
| 이동/릴리스 프레임 | PASS | PASS | 빈 프레임·단조 위반·릴리스 불일치 0 |
| 과거 재생 좌표 투영 | centered/non-centered PASS | centered/non-centered PASS | AVPlayer timebase 실행 증거도, 현재 절대 중앙 고정 계약의 수락 증거도 아님 |

이번 전체 줌 scheduler p95 `7.630 ms`는 120Hz 예산 안이지만, 역대 최고
`4.660 ms`를 이기지 못했으므로 최고 기록을 교체하지 않는다.

위 D3 지연은 `EditingLatencyTierBProbe`가 입력 뒤 다음
`CADisplayLink` callback에서 확인한 값이다. 실제 `CALayer.presentation()`
좌표를 읽지 않으므로 “input-to-visible” 또는 실터치 지연으로 사용하지
않는다. XCUI/화면 녹화와 실제 AVPlayer 재생은 별도 검증 결과만 인정한다.

### 자막 편집

직전 결과는 `01.04.38` 자막 성능 최종 실행이다.

| 기능 | 직전 `01.04.38` p95 | 이번 `01.04.43` p95 | 결과 |
| --- | ---: | ---: | --- |
| 길이 조정 | 4.423 ms | 4.581 ms | 3.6% 느림, 역대 4.242 ms 유지 |
| 분할 | 6.496 ms | 7.134 ms | 9.8% 느림, 역대 5.447 ms 유지 |
| 덮치기 | 5.695 ms | 5.703 ms | 0.1% 느림, 역대 5.631 ms 유지 |
| 1개 이동 | 4.772 ms | 4.815 ms | 0.9% 느림, 역대 4.656 ms 유지 |
| 3개 이동 | 4.677 ms | 4.705 ms | 0.6% 느림, 기존 최고 유지 |

모든 항목이 `8.333 ms` 예산을 통과했다.

### 클립 편집

직전 결과는 `01.04.38` planner-hotpath 실행이다.

| 기능 | 직전 `01.04.38` p95 | 이번 `01.04.43` p95 | 결과 |
| --- | ---: | ---: | --- |
| 트림 + 자막 ripple | 5.363 ms | 5.582 ms | 4.1% 느림, 기존 최고 유지 |
| 컷 + 걸친 자막 분할 | 5.798 ms | 5.850 ms | 0.9% 느림, 기존 최고 유지 |
| 합치기 | 6.933 ms | 7.197 ms | 3.8% 느림, 기존 최고 유지 |
| 이동 + 자막 동반 이동 | 7.029 ms | 7.157 ms | 1.8% 느림, 역대 6.604 ms 유지 |

모든 항목이 클립 300개·자막 1,000개에서 topology·자막 프레임 정확성
검사와 `8.333 ms` 예산을 통과했다. p95는 planner와 자막 remap만
포함하고, 정확성 순회는 그 직후 별도 게이트로 실행한다.

## 편집 기능 실기기 검증

- 리뷰 수정 집중 시뮬레이터 XCTest: **5/5 PASS**
  - 삭제 경계를 가로지르는 자막의 생존 구간 보존
  - clip overwrite 자막 remap 및 단일 undo
  - 공유 retained playhead owner 구조
- 물리 iPad 전체 `TaptionTests`: **3,562 PASS / 108 FAIL / 1 SKIP**
  - 현재 clip 삭제·overwrite·버전 회귀 테스트는 PASS
  - 다수 source-inspection 테스트가 iPad sandbox에서 Mac 절대경로를
    열 수 없어 실패
  - 별도 실제 실패에는 cold 1,000자막 cache p95 `8.480 ms`,
    snapshot 쓰기 권한, AVFoundation `-17913`, 키보드 responder 및
    오래된 shortcut 기대값이 포함됨
- 앱 내부 전체 기능 console 24개 plan: **12 PASS / 12 FAIL**
  - PASS에는 `nle_clip_editing_assertions`, `nle_playback`,
    `editor_workflow`, `real_device_full_validation` 포함
  - FAIL에는 fixture가 필요한 codec/basic 경로, playback start/stop,
    speaker·STT lifecycle·video analysis 경로 포함
- XCUI 실제 터치 manifest 64개: **0 PASS / 0 FAIL / 64 UNKNOWN**
  - 테스트 러너가 `Timed out while enabling automation mode`로 초기화되지
    않아 제품 테스트 본문은 0개 실행됨
  - 같은 패턴이 이후 빌드에서도 3회 연속 재현됐고 근본 원인은 설정이 아니라
    기기 automation 데몬 wedge로 확인됐다(진단은
    `docs/quality_validation/VALIDATION.md`의 "Automation-mode timeout"
    항목이 원본)
- 앱 내부 성능 plan:
  - 전체 줌 드래그 assertion **3/3 PASS**
  - 자막 편집 assertion **1/1 PASS**
  - 클립 편집 assertion **1/1 PASS**

따라서 현 리뷰 수정의 집중 회귀와 30분 성능 게이트는 통과했지만,
전체 앱 기능과 실제 터치 자동화를 전부 PASS로 주장하지 않는다.

## 패배한 방법 — 다시 시도하지 말 것

### 프로젝트 열기

| 패배한 방법 | 관측 결과 | 결론 |
| --- | --- | --- |
| 동일 NLE composition을 프로젝트 재열기마다 다시 추출 | 28분 원본에서 162,488 peaks 생성 31,094 ms, touch→파형 ready 34,376 ms | exact composition fingerprint의 project-bundled peaks를 최초 완료 시 background 저장하고 재열기에서 복원한다. |
| `scheduleNLEMultisourcePlayerRebuild` 진입 시 project bundle을 MainActor에서 동기 읽기·해시·decode·render-cache 생성 | 파형은 touch 후 664 ms에 표시됐지만 project-open main-actor p95 344.620 ms, 첫 drag p95 5.813 ms. `waveform_loaded elapsed_ms=0`은 준비 비용을 측정하지 않은 잘못된 계측 경계였다. | 파형의 조기 표시보다 첫 입력을 우선한다. player-ready/interaction-idle 뒤 detached 준비하고 MainActor에는 검증된 결과만 한 번 적용한다. |
| Photos 기반 28분 영상을 AVPlayer에 연결하는 즉시 같은 asset의 전체 파형 추출을 `.userInitiated`로 시작 | `How-to-Filter`에서 탭→player ready 13,247 ms. 파형은 탭 후 685 ms에 시작해 player 준비와 약 12.6초 동안 경쟁 | player ready를 먼저 통과시키고 파형은 bounded gate 뒤 `.utility`로 실행한다. |
| 프로젝트 열기 성능을 XCUI 접근성 element 탐지 시간만으로 판정 | 앱 trace는 셸 94 ms·player ready 983 ms였지만 XCUI element 탐지는 13~20초 | 앱 내부 render/media 이벤트와 XCUI snapshot 비용을 분리한다. |

### 플레이해드·드래그

| 패배한 방법 | 관측 결과 | 결론 |
| --- | --- | --- |
| 고정된 indicator만 남기고 전체 타임라인 동시 이동을 증명하지 않은 과거 중앙 고정 시도 | 모델 프레임은 바뀌었지만 눈금·파형·클립·자막의 동일-frame 이동과 선택·하이라이트를 증명하지 못했다. 당시 visible playhead X 이동을 요구한 판정 규칙은 현재 폐기됐다. | 플레이헤드는 모든 상태에서 중앙 고정한다. 한 retained frame-to-X transform으로 전체 타임라인을 이동시키고 실제 표시·AVPlayer·정확한 release frame을 함께 검증한다. |
| `@Published` 재생 시계가 매 tick 전체 SwiftUI timeline body를 갱신 | p95 642.800 ms, max 767.490 ms, 44/44 단계 실패 | retained `CALayer` spine을 유지한다. |
| retained spine 없이 SwiftUI 플레이해드만 이동 | body 재평가와 전체 segment tree 재구축이 프레임 예산을 초과 | fallback 비교 외에는 활성화하지 않는다. |
| preview seek마다 JSON 2개를 encode/append | 비동기화만 했을 때 전체 줌 p95 6.290 ms | hot loop에서는 `TimelineScrubTelemetryAccumulator`에만 누적하고 release 때 1회 요약한다. |
| 움직임 중 매 tick materialization 범위를 교체 | window 변경 275회, p95 0.107750 ms | 방향 편향 retained window를 사용해 61회로 제한한다. |
| 0% 줌에만 중앙 고정 content translation을 적용 | 다른 줌과 편집 모드에 같은 geometry 계약이 적용되지 않아 동작이 불연속이었다. | 0~100% 모든 줌과 일반·소프트/외부 키보드 편집 모드에 동일한 중앙 고정 transform을 적용한다. |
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
| 결과 정확성 전체 순회를 성능 측정 구간 안에 포함 | 7.992 | 8.444 | 9.488 | 9.755 | 편집 비용과 검증 비용을 섞어 I2~I4가 예산을 넘음. planner+remap 직후 시간을 확정하고 정확성은 별도 fail-closed 게이트로 유지 |

단위는 모두 p95 `ms`다. pure reorder의 ID direct placement는 I4 최고
`6.604 ms`를 만들었으므로 유지한다. clip bucket, flat reorder, run merge를
독립 최적화 전략으로 다시 도입하지 않는다.

## 증거 파일

- `01.05.01` 162,488-peak MainActor 비차단 집중 XCTest 1/1:
  `ios/Reports/BetaDeviceTest/20260725-howto-first-drag-010501-unit/result.xcresult`
- `01.05.01` 원본 프로젝트 첫 drag 실행 1:
  `ios/Reports/BetaDeviceTest/20260725-howto-first-drag-010501-ui/`
- `01.05.01` 원본 프로젝트 첫 drag 실행 2:
  `ios/Reports/BetaDeviceTest/20260725-howto-first-drag-010501-ui-repeat/`
- `01.05.00` 최초 추출·프로젝트 asset 저장:
  `ios/Reports/BetaDeviceTest/20260725-howto-waveform-cache-seed-010500/`
- `01.05.00` 일반 모드 warm-cache drag:
  `ios/Reports/BetaDeviceTest/20260725-howto-normal-warm-010500/`
- `01.05.00` 소프트 키보드 편집 모드 drag:
  `ios/Reports/BetaDeviceTest/20260725-howto-software-keyboard-warm-v2-010500/`
- `01.05.00` 외부 키보드 전제 실패:
  `ios/Reports/BetaDeviceTest/20260725-howto-external-keyboard-warm-010500/`
- `01.05.00` exact fingerprint 집중 XCTest 2/2:
  `ios/Reports/TestResults/20260725-waveform-project-cache-focused-010500/results.xcresult`
- `How-to-Filter` 기준선 XCUI:
  `ios/Reports/TestResults/how-to-filter-project-open-baseline-010442.xcresult`
- `How-to-Filter` 채택 후보 XCUI:
  `ios/Reports/TestResults/how-to-filter-project-open-candidate-010443.xcresult`
- `How-to-Filter` 채택 후보 앱 trace:
  `ios/Reports/Automation/20260724-090311-how-to-filter-open-candidate-010443-latest.jsonl`
- `How-to-Filter` project-open 분석:
  `ios/Reports/Automation/20260724-090311-how-to-filter-open-candidate-010443-project-open-summary.json`
- 이번 전체 줌:
  `ios/Reports/BetaDeviceTest/20260724T-full-global-drag-010443-r3/beta-device-test.jsonl`
- 이번 자막 편집:
  `ios/Reports/BetaDeviceTest/20260724T-full-subtitle-010443/beta-device-test.jsonl`
- 이번 클립 편집:
  `ios/Reports/BetaDeviceTest/20260724T-full-clip-010443/beta-device-test.jsonl`
- 최종 XCUI Automation Mode 초기화 실패:
  `ios/Reports/BetaDeviceTest/20260724T-how-to-filter-project-open-final-010443-r2/connected-ipad-taption-ui-tests.json`
- 직전 전체 줌:
  `ios/Reports/BetaDeviceTest/20260724T-final-global-drag-010438/beta-device-test.jsonl`
- 직전 자막 편집:
  `ios/Reports/BetaDeviceTest/20260724T-final-subtitle-010438/beta-device-test.jsonl`
- 직전 클립 편집:
  `ios/Reports/BetaDeviceTest/20260724T-final-clip-010438/beta-device-test.jsonl`
- 그 이전 전체 줌:
  `ios/Reports/BetaDeviceTest/20260724T-final-global-drag-30m1000-010436/final-global-drag-30m1000-010436.jsonl`
- 전체 줌 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-all-zoom-telemetry-batch-010428/beta-device-test.jsonl`
- 0% 줌 p95 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-all-zoom-async-log-010427/beta-device-test.jsonl`
- 자막 국소 splice 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-subtitle-performance-local-overlap-010415/beta-device-test.jsonl`
- 클립 이동 최고 기록:
  `ios/Reports/BetaDeviceTest/20260723T-clip-performance-direct-reorder-repeat-010421/beta-device-test.jsonl`
- 리뷰 수정 집중 시뮬레이터 테스트:
  `ios/Reports/ReviewFixes-Focused-Sim-010438-r2.xcresult`
- 물리 iPad 전체 `TaptionTests`:
  `ios/Reports/ReviewFixes-Full-TaptionTests-iPad-010438.xcresult`
- 앱 내부 전체 기능 console:
  `ios/Reports/AllTaptionTests/20260724T0434Z-010438-full/console-current-lane-summary.json`
- XCUI 자동화 모드 실패:
  `ios/Reports/AllTaptionTests/20260724T0441Z-010438-real-touch/real-touch/taption-ui-tests.xcresult`

새 후보는 동일 fixture·동일 기기에서 정확성 계약을 먼저 통과하고, 이 문서의
해당 p95 최고 기록을 실제로 낮춘 경우에만 상단 기록을 교체한다.
