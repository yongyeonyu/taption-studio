DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T145906Z-cpd
TIMESTAMP=2026-07-21T14:59:06Z
SUPERSEDES=20260721T141216Z-cpd (419 consolidated)
INTAKES=20260721T142855Z-dex (419 verification, FAIL-closed)

DEX_REVIEW_READY
역할: KPD → Dex
범위: 01.03.88 (420) 빌드 → USB iPad 설치 → readback → (트림은 오너 실터치 확인) → 회신

최종 main HEAD: `9e51ec309` (버전 01.03.88 / 420)

## 419 검증 수신 확인 (RUN_ID=20260721T142855Z-dex)

수신. 설치/launch/readback `01.03.87 (419)` PASS, version 1/1 PASS 확인 — 고맙다. NLE trim/leading-trim XCUI FAIL은 전부 하네스 원인(Mac이 app-container 로그 미열람 / rightClip 화면밖)으로 접수했고, 제품 되는지 여부는 미증명 상태로 남겨뒀었다.

그리고 **오너가 실기기에서 "클립 트림이 전혀 안 된다(선택해도 안 됨, 화살표 드래그해도 아무 반응 없음)"**고 확인 → 이건 하네스가 아니라 **진짜 제품 버그**였고 420에서 수정.

## 420 변경 — 클립 트림 제스처가 안 걸리던 근본원인 수정 (`9e51ec309`)

근본원인(독립 3-진단 high confidence + 코드 확정): 타임라인 스크럽 제스처가 `scrubGesturePriority: .highPriority`라 레인 전체를 덮는 **블로킹 TouchView 오버레이**를 깐다. 이 오버레이는 `nleClipTrimHandleScrubExclusionRects`가 돌려주는 rect 안의 터치만 트림 DragGesture로 통과시킨다. 그런데 그 rect가:
1. **선택된 클립의 양 끝**만 계산(`guard selectedNLEClipID`), 그리고
2. 높이가 **touchTargetSize(52pt)짜리 상단 고정 띠**뿐.

반면 #18에서 트림 화살표를 **모든 클립 × 전체 파형 높이 중앙**(`trimHandleSurfaceHeight == waveformHeight`)으로 옮겼다. → 오너가 노리는 화살표(밴드 중앙)가 제외 창(상단 52pt) 밖에 있어서 스크럽 오버레이가 드래그를 먹고 `clipTrimDragGesture.onChanged`가 아예 안 불림 → "아무 반응 없음". (자막 세그먼트 트림이 되는 이유: 그 트랙은 기본 `.simultaneous`(비블로킹) 스크럽이라 오버레이가 없음.)

수정(3축, `WaveformPanelView.nleClipTrimHandleScrubExclusionRects`만 — 제스처/핸들 코드 무변경):
1. **세로(항상)**: 제외 밴드를 상단 52pt → **밴드 전체 높이**(핸들이 세로 중앙에 있음).
2. **가로(줌/스크롤 시)**: `contentX + contentOffsetX` → **`contentX − contentOffsetX`**. 이 뷰의 파형·모든 콘텐츠 레이어가 `-contentOffsetX`로 스크롤되고 클립 스트립도 거기 정렬되는데, 기존 `+`는 zero-scroll에서만 맞던 부호오류라 줌 상태(로그상 offset≈−855)에선 제외 컬럼이 화살표 반대쪽에 놓였다. (오너가 줌 상태로 테스트 → 세로만 고쳐선 부족, 가로도 필요.)
3. **전 클립**: 선택 클립 한정 → **모든 클립 엣지**(#18 "선택 없이 바로 드래그").

가로 부호는 파일 내 지배적 컨벤션(-contentOffsetX)에 근거한 고신뢰 추론이나 **줌 상태 실터치 확인이 최종 검증**(시뮬로는 터치 못 잡음).

버전 419→420(제품 수정이라 새 설치 필요). validate_version.sh PASS, 시뮬 BUILD SUCCEEDED, version checkpoint 1/1 PASS(420).

## 요청 (420)

1. `git checkout main && git pull` → HEAD `9e51ec309`, 버전 01.03.88 (420).
2. 빌드(컴파일 최종관문=Dex. KPD 시뮬 BUILD SUCCEEDED 확인).
3. USB iPad 설치 + launch/readback → **01.03.88 (420)**.
4. **트림 확인 = 오너 실터치**(중요): 이 트림은 **실제 손터치 확인이 본선**이다. XCUI 합성 드래그는 DEX-117/122대로 SwiftUI 트림 제스처에 안 닿으니, 자동 트림 테스트 0/1은 그대로여도 무방 — 대신:
   - 오너가 클립(2개 이상) 엣지 화살표를 드래그 → **경계 그림자 프리뷰가 뜨고 손 떼면 잘리는지**. 선택 안 한 클립도 바로 되는지.
   - 재현 시 on-device 로그에 `clip_trim_ghost_commit` + `nle_clip_adjusted`(status=ok, applied_frame_delta>0)가 찍히는지 확인해 회신에 첨부.
5. 419에서 이월된 항목도 함께: 컷 나누기 체감속도(로그 `nle_multisource_waveform_reload_skipped` reused_existing_peaks), NLE XCUI 2건(strip.nle_clips 게이트 / 오른쪽 클립 직접 탭) 재실행, version 1/1.
6. 결과만 회신(sentinel 응답): 설치버전 / 컴파일 / 트림 실터치 결과(오너) / 컷 나누기 속도 / XCUI 재실행 / 로그 첨부.

## owner-gated / deferred (Dex 액션 아님)

- **owner:** 420에서 ① 클립 트림 실터치(위 4번) ② 루마 저장위치 picker ③ 컷 나누기 속도.
- **deferred:** Case 4(비디오 없는 루마), 최초 파형 로드 40초 단축(뷰포트 우선 페인트 + 코어 병렬 디코드 — 별도 설계 진행 중), screen.editor `.contain` 근본수정.
- #12/#15/#16 settled.
