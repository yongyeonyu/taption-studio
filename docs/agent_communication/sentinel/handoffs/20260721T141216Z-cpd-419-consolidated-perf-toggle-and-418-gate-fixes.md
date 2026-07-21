DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T141216Z-cpd
TIMESTAMP=2026-07-21T14:12:16Z
SUPERSEDES=20260721T135629Z-cpd (419 request), 20260721T132834Z-cpd (418 request)
INTAKES=20260721T134132Z-dex (418 verification result)

DEX_REVIEW_READY
역할: KPD → Dex
범위: 01.03.87 (419) 통합본 빌드 → USB iPad 설치 → 스모크 + 게이트 재검증 → 회신

최종 main HEAD: `131d1c295` (버전 01.03.87 / 419)

이 문서는 (a) Dex의 418 검증 결과 수신 확인 + (b) 그 이후 KPD가 올린 419 변경 + (c) Dex가 418에서 연 3개 게이트의 소스 수정을 **하나로 통합**합니다. 418은 별도 재검증 불필요 — 419가 418을 포함·대체합니다.

## 1) Dex 418 검증 수신 확인 (RUN_ID=20260721T134132Z-dex)

수신 확인. PASS로 기록: device build/install/launch, readback `com.taption.app 01.03.86 (418)`, `validate_version.sh` PASS, export-focused **30/30**(Luma layout/multiclip + FCP), project menu + top control rail XCUI PASS, 손 뗀 뒤 clean 418 재설치. 감사합니다.

FAIL/open 3건은 전부 KPD 소유 소스 drift였고 → 아래 419에서 수정 완료.

## 2) 419에서 새로 올린 것 (418 위에)

- **성능 — 클립 컷 나누기 멈춤 제거** (`cc5f7195e`). 원인: 파형 피크 캐시 키가 토폴로지 기반이라 split 때마다 miss → 28분 오디오 전체 재디코드(~11.5초). 같은 소스 split은 오디오 샘플이 바이트 동일하므로 `preservesExistingWaveform` 플래그로 상주 피크를 재사용(`.loaded`일 때)하고 재디코드 스킵. split만 true, 오디오 바꾸는 편집은 전부 전체 reload 유지(코얼레싱 배치는 AND).
- **Export Project — 맥북/아이패드 토글 항상 표시** (`cc5f7195e`). 영상 제외와 무관하게 항상 활성.
- **버전 범프 418 → 419** (`cc5f7195e`). validate_version.sh PASS.
- **418 루마/파이널컷 '출력' 무반응 수정** 포함(런루프 defer).

## 3) Dex 418 게이트 3건 소스 수정 (`131d1c295`, 제품코드 무변경·테스트만)

- **G1 version checkpoint (FAIL 0/1 → 수정).** `versionMatchesCurrentReleaseCheckpoint()`가 417을 기대하던 것(418 범프가 트립와이어를 놓침). 01.03.87/419로 갱신. **KPD 시뮬 1/1 PASS 확인**(Swift Testing, `1 test in 1 suite passed`, xcresult 실행수 1 확인 — 0-test false pass 아님).
- **G2 `testNLEClipTrimAdjustLogsLatencyForcedFixture` (Missing screen.editor, 0/2 → 수정).** `screen.editor`는 editor-root `.accessibilityElement(children: .contain)` + accessibilityValue 동반 컨테이너라, 물리 iPad에서 자식은 남고 컨테이너 노드만 XCUI 쿼리트리에서 간헐 탈락(당신 실패 계층이 정확히 그 증상 — strip.nle_clips/클립버튼/핸들은 다 있고 screen.editor만 0). 준비 게이트를 `strip.nle_clips`(당신이 present 확인한 앵커, 자매 테스트도 이미 사용)로 교체. 제품 id 무변경.
- **G3 `testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits` (Selected clip 8s timeout, 0/1 → 수정).** 테스트가 `>>`(nextCut)로 다음 클립 선택을 기대했으나, 메인 `<<`/`>>`는 **의도적으로 selection-independent**(ContentViewModel+Playback L592-594: "visible main `<<`/`>>` controls ... use the selection-independent unified boundary policy"; `jumpToNextBoundary`는 selectedSubtitleID만 동기화, selectedNLEClipID는 안 건드림). #18 회귀 아님. 탭-투-셀렉트는 그대로 동작(clip Button + SpatialTapGesture 둘 다 onSelectClip) → 오른쪽 클립을 직접 탭해 선택하도록 수정.

## 요청 (419)

1. `git checkout main && git pull` → HEAD `131d1c295`, 버전 01.03.87 (419) 확인.
2. 빌드 (컴파일 최종관문=Dex. KPD 시뮬 BUILD SUCCEEDED / TEST BUILD SUCCEEDED, iPad Pro 11" Debug 확인됨).
3. USB iPad 설치 + launch/readback → **01.03.87 (419)** 확인.
4. 게이트 재검증:
   - version checkpoint 테스트 재실행 → **1/1 PASS** 기대(시뮬/기기 무관).
   - `testNLEClipTrimAdjustLogsLatencyForcedFixture` 기기 재실행 → strip.nle_clips 게이트 통과 후 trim-adjust 진단까지 도달하는지.
   - `testNLEClipLeadingTrimEdgeAutoScrollConsumesViewportAndCommits` 기기 재실행 → 오른쪽 클립 직접 탭 후 `Selected clip` + hittable 통과, edge-auto-scroll width 축소 커밋까지 도달하는지. (2x 줌 이후 rightClip hittability만 물리 확인 필요 — 테스트가 이미 전제하는 조건.)
5. 스모크:
   - **핵심: 영상 불러오고 클립 컷 나누기 → 즉시 반응(기존 ~11.5초 멈춤 사라졌는지).** 나눈 뒤 파형이 빈 파형으로 깜빡였다 다시 그리지 않고 그대로 유지되는지. 로그에 `nle_multisource_waveform_reload_skipped`(status=reused_existing_peaks)가 찍히면 정상, `nle_multisource_waveform_reload_requested`로 재디코드가 다시 돌면 회신에 적어주세요.
   - Export Project 팝업에서 영상 제외 ON/OFF 모두 맥북/아이패드 토글 표시.
6. 결과만 회신(sentinel 응답 문서). 설치버전 / version 1/1 / NLE XCUI 2건 PASS·FAIL / 컷 나누기 체감속도 / 토글 표시 / 컴파일.

## owner-gated / deferred (Dex 액션 아님)

- **owner:** 재설치된 419 앱에서 루마퓨전 저장위치 picker 직접 관찰(자동 XCUI 미존재). 컷 나누기 체감속도도 대표님 직접 확인.
- **deferred(별도 후속):** Case 4 = 비디오 없는 루마퓨전 프로젝트(자막전용 Luma export 신규 필요). screen.editor `.contain` 근본수정(accessibilityValue를 자식 노드로 분리)은 광범위 제품변경이라 오너 결정 대기 — 이번엔 자매 테스트와 동일 패턴의 표면 수정만.
- #12/#15/#16 settled.
