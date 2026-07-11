# MAIN_CHAT_SYNC — 크PD 메인 개발 채팅 시작 프롬프트

> 이 파일은 오너의 ACTION_ITEMS(계획) 세션이 유일하게 씁니다. 크PD 메인 개발
> 채팅은 **읽기 전용**으로 참고하세요. 우선순위/결정이 바뀌면 이 파일과
> `ACTION_ITEMS.md`의 `## Change History`가 함께 갱신됩니다.
>
> 최종 갱신: 2026-07-11 · 기준 브랜치 `claude/editor-bugs-timeline-perf-ifkqbf`
> (canonical `main`(`d190e88`)은 현재 297커밋 뒤 — KPD-148 3단 동기화로
> fast-forward 예정, 정책 자체는 불변)

## 지금 이걸 하세요 (작업 시작 전 동기화)

1. 최신 반영:
   ```
   git checkout claude/editor-bugs-timeline-perf-ifkqbf
   git pull
   ```
   그다음 `docs/planning_queue/ACTION_ITEMS.md` 하단 `## Change History`를
   읽으세요 — **2026-07-11 항목**에 이번 완료 이관/신규 항목 전체가 정리돼
   있습니다.

2. 앞으로 매 작업 사이클 시작 = **git pull → Change History 확인 → 개발**.
   싱크 규칙 상세는 ACTION_ITEMS 상단 Operating Rules의 "Ownership & sync protocol".
   `ACTION_ITEMS.md`와 이 파일은 오너 계획 세션이 유일 writer이므로 **편집/커밋하지 말고 읽고 개발만** 하세요.

## 2026-07-11 동기화 블록 (오너 지시)

### 완료 이관 요약 (상세 = `complete_action_item.md` 2026-07-11 섹션)

- **KPD-094 역사적 50건 실패 라인 종결**: focused 452/452 (DEX-134) + 풀 시리얼
  2,504/0/1 (DEX-136); stale 계약 41건 + 실버그 5건 수정.
- **거버너/reactive 라인 정착**: n=3 집계 PASS (DEX-130), Text Focus 프리즈
  수정 (KPD-120/DEX-131), 승격 DEFER (DEX-138), 증폭기 제거 (KPD-119).
- **블랙스크린 라인**: Segment Surface 수정+기기 PASS (KPD-137/DEX-148);
  Static Transform은 아티팩트/판정 오류로 재분류 (KPD-144, `7c10e73`);
  객관 픽셀 게이트 랜딩 87/87 (KPD-149, `c897a7c`).
- **mandate ①~⑪ 진척**: ① recompute 통일로 클립 트림+자막 항목 아카이브
  (KPD-133/DEX-140 460/460), ② 게이트 랜딩 12/12+기기 skip 증명
  (KPD-134/DEX-143), ③ 트림 스냅 플레이헤드+VAD (KPD-138), ⑩ delete-unused
  seam 완전검증 461/461+XCUI 1/1 (KPD-136/DEX-144), ⑪ iPhone 첫 슬라이스
  130/130+홈 런치 (KPD-139/DEX-147, Release 플립 HOLD 존중).
- **오너 기능 출하**: 클립 간 `<<`/`>>` 이동+노란 테두리 (KPD-131/DEX-139),
  노란 하이라이트 단일화 (KPD-142/DEX-149), 빈 세션 룰러 숨김
  (KPD-135/DEX-142), 플레이헤드 컷 경계 화살표 (KPD-143/DEX-150 27/27).
- 도움말 16토픽 23/23 (KPD-112/DEX-125), 나이틀리 풀 시리얼 러너
  (KPD-128/DEX-136).

### 지금 최우선 (Development Order 1~4)

1. `owner-feature-queue-20260711` — **오너 큐 진행 중**: (a) 화살표 고스트
   드래그는 랜딩 완료 (KPD-147, `1cadcb4`) — Dex 검증 대기; (b) 플레이헤드 핸들
   50% 디텐트, (c) 초록콩 재설계(선택 세그먼트/클립 50% 중앙 + 강자석 +
   밀면 삭제), (d) 편집모드 세그먼트↔에디터 동기화, (e) 재생 중 하이라이트
   즉시 전환 — 에이전트 작업 중(진단 로그 포함). 전부 랜딩 후 통합 빌드(138+).
2. **KPD-148 3단 동기화** (Validation-Only 큐 최상단): Dex 전체 확인(풀 시리얼
   + KPD-145 실기기 7종 + KPD-147 + KPD-149 스크립트 스위트) → 최종 green tip을
   **main fast-forward**(Dex 몫) → 같은 tip 아이패드 통합 설치(+00.00.01).
3. `manual-vad-cut-boundary-...` — 잔여는 **ground-truth 손 주석 1회**로 게이트
   arm (KPD-134 ③).
4. iPhone Lane **iP-B/C/D** (폰 세로 에디터 File 버튼 부재 / 커서 좌측 키보드
   hide / landscape 예산) — Release 플립은 오너+실기기 증명까지 HOLD.

### 대기 목록

- **Dex 검증 대기**: KPD-145 종합 실기기 7종, KPD-147 고스트 드래그(focused
  23+기기 제스처), KPD-149 픽셀 게이트 스위트 편입 + Static Transform 재판정
  런(PAIRED_ARTIFACT_DIRS vs OFF 레인).
- **오너 결정 대기 5건**: Medium 모델 라이선스 / STT2 다운로드 UI 승인 /
  RNNoise 아티팩트 출처 / TransNetV2 legal / 동일파일 중복추가 교차배치 설계.
- **오너 물리 게이트(⚑)**: 최신 빌드 체감 배치(화살표+고스트 드래그, 단일
  하이라이트, 클립 이동, 빈 룰러), 터치 p95 두 손가락 슬라이스 1회, 프로젝트
  열기(대형+Photos) 1회, 맥 Codex 나이틀리 승인, VAD 빨강 디밍 체감, 기존
  ⚑ 1~6 — 전체 목록은 ACTION_ITEMS Validation-Only 큐 + `KPD_handoff.md` ⚑ 블록.

## 현재 제품 목표 (오너 확정 — 불변)

- **FCPXML 저장 및 출력**이 목표.
- 앱 범위는 **"클립 길이조정(트림) + 컷 편집 + 자막"**으로 한정.

## 클립 트림 + 자막 계약 (구현 완료 — 계약 참조용)

> 아래 결정은 전부 구현·검증 완료되어 항목은 2026-07-11 아카이브됨
> (`complete_action_item.md`). 계약 자체는 계속 유효 — 관련 코드를 만질 때
> 이 의미론을 깨지 마세요.

- 자막은 **(소스 프레임 + 소속 클립)** 기준. 타임라인 위치는
  `clip.offset + (자막.sourceFrame − clip.start)`로 파생.
- FCPXML export: 각 자막 `<title>`을 소속 `<asset-clip>` **안에**
  `offset = 자막.sourceFrame − clip.start`(부모-로컬)로 중첩.
- (a) 트림으로 경계 걸친 자막 = **경계까지 자르기**(완전 벗어나면 미출력),
  (b) **1클립 소유 + 컷 경계 걸친 자막은 컷에서 분할**,
  (c) **v1 트림 = 리플 트림만**.
- 프레임 정확도는 **소스 fps** 기준 rational `N/Ds`.
- move/merge-delete도 트림과 동일 recompute + undo 1회 복원 (KPD-133 계약).

## 시작 방식

`owner-feature-queue-20260711`의 (b)~(e) 마무리 상태를 확인하고, KPD-148 확인
단계에 걸리는 블로커가 있으면 먼저 정리하세요. 질문은 모아서 한 번에.
