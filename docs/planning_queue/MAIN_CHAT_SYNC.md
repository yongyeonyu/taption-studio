# MAIN_CHAT_SYNC — 크PD 메인 개발 채팅 시작 프롬프트

> 이 파일은 오너의 ACTION_ITEMS(계획) 세션이 유일하게 씁니다. 크PD 메인 개발
> 채팅은 **읽기 전용**으로 참고하세요. 우선순위/결정이 바뀌면 이 파일과
> `ACTION_ITEMS.md`의 `## Change History`가 함께 갱신됩니다.
>
> 최종 갱신: 2026-07-09 · 기준 브랜치 `claude/editor-bugs-timeline-perf-ifkqbf`

## 지금 이걸 하세요 (작업 시작 전 동기화)

1. 최신 반영:
   ```
   git checkout claude/editor-bugs-timeline-perf-ifkqbf
   git pull
   ```
   그다음 `docs/planning_queue/ACTION_ITEMS.md` 하단 `## Change History`를 읽으세요.

2. 앞으로 매 작업 사이클 시작 = **git pull → Change History 확인 → 개발**.
   싱크 규칙 상세는 ACTION_ITEMS 상단 Operating Rules의 "Ownership & sync protocol".
   `ACTION_ITEMS.md`와 이 파일은 오너 계획 세션이 유일 writer이므로 **편집/커밋하지 말고 읽고 개발만** 하세요.

## 현재 제품 목표 (오너 확정)

- **FCPXML 저장 및 출력**이 목표.
- 앱 범위는 **"클립 길이조정(트림) + 컷 편집 + 자막"**으로 한정.

## 최우선 순서 (Development Order 1~4)

1. `nle-project-compatibility-and-multiclip-editing` — FCPXML Phase 1/2 export/import 토대 (다음 둘의 기반)
2. `native-project-format-migrate-to-fcpxml` — FCPXML을 네이티브 프로젝트 포맷으로 (컷=spine, edit status=별도 환경파일, 기존 `.aissproj` 호환 불필요)
3. `clip-trim-editing-and-subtitle-clip-relative-sync` — 클립 트림 + 자막 재싱크
4. `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment` — 컷 경계 검출/스냅 (R6 실기기 로그 근거 추가됨)

(5번 이하: 성능 스파인/터치/프로젝트열기 = 병렬 Dex/device 레인, 키보드/포커스, 인식/제품확장. 전체는 ACTION_ITEMS의 Development Order 참조.)

## 3번(클립 트림 + 자막) 핵심 확정사항 — 구현 시 이대로

- 자막은 **(소스 프레임 + 소속 클립)**으로 저장. 타임라인 위치는 `clip.offset + (자막.sourceFrame − clip.start)`로 파생.
- FCPXML export: 각 자막 `<title>`을 소속 `<asset-clip>` **안에** `offset = 자막.sourceFrame − clip.start`(부모-로컬)로 중첩. (현재 `FinalCutProjectExport`는 offset을 시퀀스 절대프레임으로 계산 → 클립 0s일 때만 맞음. 멀티클립/트림용 클립-로컬로 변경 필요.)
- 오너 결정:
  - (a) 트림으로 경계 걸친 자막 = **경계까지 자르기** (완전 벗어나면 미출력).
  - (b) **1클립 소유 + 컷 경계 걸친 자막은 컷에서 분할**.
  - (c) **v1 트림 = 리플 트림만** (롤/슬립/슬라이드는 추후).
- 프레임 정확도는 **소스 fps** 기준 rational `N/Ds`.

## 검색 근거 (FCPXML 구조 확인)

- 대표님 "클립별 상대좌표" 아이디어 = FCPXML connected/anchored-clip 모델과 1:1. `<title>`을 `<asset-clip>` 안에 lane으로 넣으면 offset이 부모-로컬(클립 상대).
- 트림 함정: FCPXML은 부모-로컬 offset으로 앵커할 뿐 소스 프레임으로 고정하지 않음 → 앱이 트림마다 클립-로컬 offset 재계산 필요.
- 출처: Apple FCPXML Reference/DTD, fcp.cafe "Demystifying FCPXML", allenday fcpxml-structure gist.

## 시작 방식

1번 항목의 현재 소스 상태(`FinalCutProjectExport` / `*nle_project_compatibility*` 스크립트)부터 확인하고, 착수 계획을 짧게 정리해 알려주세요. 질문은 모아서 한 번에.
