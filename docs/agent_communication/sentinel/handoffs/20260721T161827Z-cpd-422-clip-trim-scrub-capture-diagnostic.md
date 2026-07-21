DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T161827Z-cpd
TIMESTAMP=2026-07-21T16:18:27Z
SUPERSEDES=20260721T160102Z-cpd (421 waveform)

DEX_REVIEW_READY
역할: KPD → Dex
범위: 01.03.90 (422) 빌드 → USB iPad 설치 → (오너 트림 드래그 3~4회) → 로그 회수 → 회신

최종 main HEAD: `a0b4a22ce` (버전 01.03.90 / 422). 421/420 포함.

## 왜 이 빌드 (진단)

오너가 **420(내 트림 수정 전체 설치됨)에서도 트림 무반응** 확정: 클립 화살표 드래그 → 트림이 아니라 **파형/플레이헤드가 스크럽됨**, **줌 무관 항상**. 즉 스크럽 `.highPriority` 블로킹 오버레이가 여전히 드래그를 먹음 = 내 제외 rect가 핸들을 못 덮음. 가로 부호 문제도 아님(fit-to-view contentOffsetX≈0에서도 실패).

정적분석 2회 빗나감 → 추측 중단. `TouchView.touchesBegan`(오버레이가 **캡처한** 터치에서만 불림 = 제외 안 된 터치)에 **캡처된 터치점 + 오버레이 bounds + 현재 제외 rect**를 로깅(`nle_scrub_touch_captured_diag`). 오너가 화살표 한 번만 드래그해도 → 제외 rect가 비었는지(가드 실패) vs 있지만 어긋났는지(어느 축·얼마나)가 로그에 그대로 찍힘 → 정밀 수정 가능.

**이 빌드는 트림을 고치지 않습니다(진단용).** 화살표 드래그는 여전히 스크럽됩니다 — 정상입니다. 로그만 필요합니다.

## 요청 (422)

1. `git checkout main && git pull` → HEAD `a0b4a22ce`, 버전 01.03.90 (422).
2. 빌드 → USB iPad 설치 → launch/readback `01.03.90 (422)`.
3. **오너에게**: 클립 2개 이상 있는 상태(컷 나누기 후)에서 **클립 엣지 화살표를 3~4번 드래그**(트림 시도 — 스크럽돼도 정상). 가능하면 줌아웃(전체)·줌인 둘 다 한 번씩.
4. 그 세션의 **진단 로그 회수**(TaptionLogs `.txt.gz`) — KPD가 `nle_scrub_touch_captured_diag` 이벤트(touch_x/y, exclusion_rects, inside_any_exclusion) 읽어서 제외 rect 지오메트리 확정·수정.
5. 회신: 설치버전 / 컴파일 / 로그 경로(또는 첨부). 병렬 파형(421) A/B·기타는 이번엔 스킵 가능 — 트림 진단이 우선.

주의: 이 빌드의 트림 진단 로그가 목적. Dex는 제품소스 변경 없음. #12/#15/#16 settled.
