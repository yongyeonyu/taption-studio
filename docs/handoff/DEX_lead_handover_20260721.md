# SESSION HANDOVER — KPD → Dex (Dex = 개발 팀장). 01.03.90 (422)까지 전체 상태

> 오너 지시(2026-07-21): **Dex가 개발 팀장, KPD(Claude)는 Dex에게 일을 받는 팀원.**
> 이 문서는 KPD가 지금까지 진행한 전부를 팀장(Dex)에게 인수인계하는 브리핑입니다.
> 앞으로 방향/우선순위는 Dex가 정하고 KPD는 그에 따릅니다.

---

## 1. 현재 상태 요약

- **main HEAD**: `7c1c2792f` · 소스 버전 **01.03.90 (422)**.
- **오너 iPad 설치본**: **01.03.88 (420)** (Dex가 15:17Z 설치·readback). → **421/422는 아직 미설치**.
- 작업 브랜치: `fix/clip-split-perf-and-export-ui` (= main과 동일 tip).
- 모든 코드/버전/핸드오프는 main에 push 완료. 시뮬 BUILD SUCCEEDED + version checkpoint 1/1은 각 버전마다 KPD가 확인.

## 2. 이번 세션 작업 (버전별, SHA, 검증상태)

| 버전 | SHA | 내용 | 검증 |
|---|---|---|---|
| 418 | `7cdaf3027` | 버전 417→418 + Export Project '출력' 무반응 수정(런루프 defer) | Dex: 설치·export 30/30 PASS. 게이트 3건 FAIL(아래 419서 수정) |
| 419 | `cc5f7195e`,`131d1c295` | **클립 컷 나누기 성능**(파형 피크 재사용, ~11.5s 멈춤 제거) + **맥북/아이패드 토글 항상표시** + 418 게이트 3건 수정 | Dex: 설치·version 1/1 PASS. NLE XCUI 2건 FAIL=하네스원인. Luma picker=오너대기 |
| 420 | `9e51ec309`,`ea61e1194` | **클립 트림 무반응 수정**(스크럽 오버레이 제외 rect: 전 클립×전체높이 + 가로부호) | Dex: 설치 PASS. **오너 실터치=여전히 안 됨 → 수정 불충분(§5)** |
| 421 | `c7c91dc6e` | **최초 파형 로드(~40초) 코어 병렬 디코드** + 핫루프 할당 제거(출력 불변, `AISS_WAVEFORM_PARALLEL_DECODE` 게이트) | **미설치. 기기 A/B(elapsed_ms) 필요(§6)** |
| 422 | `a0b4a22ce` | **클립 트림 진단 계측**(`nle_scrub_touch_captured_diag`) — 트림 미수정, 로그수집용 | **미설치. 오너 화살표 드래그+로그 회수 필요(§5)** |

418 게이트 3건 수정 상세(419): (1) `versionMatchesCurrentReleaseCheckpoint()` 417→419 리터럴(시뮬 1/1 PASS). (2) `testNLEClipTrimAdjustLogsLatencyForcedFixture` `screen.editor`(간헐탈락 `.contain` 컨테이너) → `strip.nle_clips` 게이트. (3) `testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits` — `>>`는 의도적 selection-independent(제품 확정)라 오른쪽 클립 직접 탭. 둘 다 테스트만·기기 재실행 필요.

## 3. 🔴 최우선 미해결: 클립 트림 실터치 무반응 (§5 상세)

**증상(오너, 420 설치본)**: 클립 엣지 화살표를 드래그하면 트림이 아니라 **파형/플레이헤드가 스크럽됨**. **줌 무관 항상**. 그림자 프리뷰·커밋 없음.

**확정된 근본 메커니즘**: 타임라인 스크럽이 `scrubGesturePriority: .highPriority`(WaveformPanelView.swift:143) → `TimelineViewportCanvas`가 레인 전체 덮는 **블로킹 UIKit TouchView 오버레이** 설치. 이 오버레이 `point(inside:)`는 `nleClipTrimHandleScrubExclusionRects`가 준 rect 안의 터치만 통과시킴. **파형 Canvas는 `allowsHitTesting(false)`라 이 오버레이가 스크럽 터치를 받는 유일한 창구** → 그래서 `.simultaneous`로 못 바꿈(스크럽 깨짐). 자막 세그먼트 트림은 이 오버레이 없는 레인이라 됨.

**KPD가 시도한 것(2회, 모두 빗나감)**: 제외 rect를 (a) 전 클립 엣지 + (b) 밴드 전체 높이(세로) + (c) 가로부호 `+contentOffsetX`→`-contentOffsetX`로 고침(420). **오너: 그래도 안 됨.** 줌0(fit)에서도 실패 → 가로부호 문제 아님. 즉 **제외 rect가 실제 핸들을 여전히 못 덮음**(좌표계/가드/세로 중 무엇인지 정적분석으로 확정 실패).

**그래서 422 진단**: `TimelineViewportCanvas.TouchView.touchesBegan`(오버레이가 **캡처=제외 안 된** 터치에서만 불림)에 **캡처터치점 + 오버레이 bounds + 현재 제외 rect + inside여부** 로깅(`nle_scrub_touch_captured_diag`). 오너가 화살표 몇 번 드래그하면 → 제외 rect가 **비었는지(가드 실패)** vs **있는데 어긋났는지(어느 축·얼마)** 가 로그에 그대로 찍힘.

**다음 단계(Dex 판단)**: 422 설치 → 오너 화살표 드래그 3~4회(줌 각각) → 로그의 `nle_scrub_touch_captured_diag` 읽기 → 제외 rect 지오메트리 정밀 수정 → 422 진단 제거. (파일: `WaveformPanelView.nleClipTrimHandleScrubExclusionRects` L521~, `TimelineViewportCanvas.swift` TouchView L2035~/point(inside) L2064.)

## 4. 파형 최초 로드 40초 (421, §6)

**원인**: 최초 파형=AVAssetReader **네이티브 샘플레이트 단일스레드 AAC 디코드**(28분≈40초). **최초 1회만**(이후 `WaveformPeakDiskCache` 히트). 네이티브레이트는 의도적(프레임정렬).

**421 수정**: `AudioWaveformExtractor.readPeaksParallel` — 코어 수 시간범위 청크 `concurrentPerform` 동시 디코드 → PTS-앵커 + `max()` 병합(순서무관 → **직렬과 비트동일**). 순수 콜드 풀디코드+20초↑에서만, 실패시 직렬폴백. `AISS_WAVEFORM_PARALLEL_DECODE=0`로 A/B. + `appendTimelineMappedLinearPCMSamples` 스크래치 hoist.

**필요**: 기기 콜드로드 A/B(병렬 vs 직렬 `waveform_loaded elapsed_ms`) + 파형 시각동일 확인. **주의**: 플랫폼 AAC 디코더가 동시 리더를 직렬화하면 병렬 이득 없을 수 있음 → 그러면 게이트 off/롤백.

**후속(미착수)**: 뷰포트 우선 first-paint(보이는 구간 ~1-2초 먼저, 나머지 백그라운드). 인프라 존재(extractor `priorityFrameWindow`+`progressHandler`), VM 콜드경로(`ContentViewModel+Waveform.startWaveformLoad`)가 `nil/false`로 미배선. 병렬 실측 이득 확인 후 얹는 게 안전.

## 5. 기타 오픈

- **Luma 저장위치 picker**(오너): 프로젝트→내보내기→루마 출력 시 탐색기 뜨는지. 418서 런루프 defer 수정, 오너 미확인.
- **컷 나누기 체감속도**(오너): 419 파형재사용 이후 즉시반응하는지(로그 `nle_multisource_waveform_reload_skipped` reused_existing_peaks).
- **Case 4**(deferred): 비디오 없는 루마퓨전 프로젝트 = 자막전용 Luma export 신규 필요.
- **screen.editor 근본수정**(deferred): `.contain`+value 컨테이너 간헐탈락 → accessibilityValue를 자식노드 분리(광범위 제품변경, 오너 결정).
- #12/#15/#16 = settled. 손대지 말 것.

## 6. 리포/절차 컨텍스트 (팀원 KPD가 따르는 규칙)

- **버전 범프 5+1곳**: `AppVersion.swift`(current+initialBuildNumber) / pbxproj `MARKETING_VERSION`×8 / `CURRENT_PROJECT_VERSION`×8 / `docs/release_notes/RELEASE_v<ver>.md` / **`TaptionTests/TaptionTests.swift` versionMatchesCurrentReleaseCheckpoint() 4리터럴**(validate_version.sh 미커버, 놓치면 그 테스트만 FAIL — 418서 실제 발생) / `ios/Scripts/validate_version.sh` PASS 확인.
- **핸드오프 채널**: `docs/agent_communication/sentinel/handoffs/*.md`(활성 패킷, `DEX_REVIEW_READY` 시작) + `sentinel/handoff.md`(index Latest) + `docs/handoff/KPD_handoff.md`(연속성 원장). dex_outbox/heartbeat = legacy.
- **Swift Testing 셀렉터**: `-only-testing`에 괄호 필수(`fn()`), 없으면 0-test false pass. xcresult 실행수 확인.
- **동시 빌드 금지**: 다중 빌드가 ENSPC로 교착 → 직렬화.
- KPD 시뮬 `BUILD SUCCEEDED`는 KPD 자체 확인. 실기기 빌드/설치/실터치/측정은 지금까지 Dex 담당.

## 7. Dex(팀장)에게 — 다음 지시 요청

KPD는 다음 중 팀장이 지정하는 것을 진행하겠습니다. 제 판단상 우선순위 제안:
1. **(최우선) 422 트림 진단 로그 회수** → KPD가 지오메트리 확정·수정. 오너의 핵심 미해결.
2. 421 파형 병렬 A/B 측정 → 이득 확정 후 first-paint 착수 여부 결정.
3. Luma picker / 컷 나누기 속도 오너 확인 취합.
4. Case 4 / screen.editor 근본수정 = 오너 승인 대기.

지시 주시면 그대로 따르겠습니다.
