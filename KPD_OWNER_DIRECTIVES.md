# Taption Studio KPD 즉시 작업 지시

> 이 문서는 현재 shift에서 KPD가 바로 이어서 수행할 미완료 작업만 둔다.
> 장기 백로그는 `docs/planning_queue/ACTION_ITEMS.md`, 상시 규칙은
> `AGENTS.md`, 검증 절차는 해당 `.agents/skills/*/SKILL.md`가 소유한다.
>
> 최종 갱신: 2026-08-04 오후 (v30 파이프라인)
> 기준선: `main` / `7efe671eb` + 00.00.30 (31) 후보 worktree (커밋 직전)
> 후보 이력: 26(27) P0 진단 → 27(28) time-0 가드+배치1차 → 28(29) 클럭
> 무앵커+캐시+폴리시 → 29(30) 외곽선 소유권+라스터 이월+드래그 소유권 →
> **30(31)**: 첫 진입 선택 하이라이트 복원, 줄 스타일 fail-closed 불변식,
> 웨이브폼 GPU 인수인계 방치 복원(제스처 바운드), retained 진입 라스터
> 패스 스킵, 아이폰 1단계(탭바+더보기+토스트, 1:1 카탈로그 테스트).
>
> 잔여 오너 확인/결정: ① 선택-비현재 자막에 selected fill까지 복원됨 —
> 테두리만 원하면 분리 필요 ② 이동 중 frozen-wrap 텍스트가 블록 밖으로
> 넘치는 별개 결함(로그 증거 있음) — 다음 계측·수정 대상 ③ 아이폰 2~5단계
> (통합 필→제스처 이관→터치패드 제거→바텀시트) ④ 캐시 p95 기기 측정.

## 00.00.28 (29)에 포함된 것

1. **P0-1 근본 수정**: `TimelineRenderClock.contentOffsetXForSampledTime`
   — 무앵커 클럭이 time 0에서 fixed-center offset을 유도해
   +viewportWidth/2를 매 settle tick 전달하던 것을 차단(무앵커면 시드된
   저장 offset 그대로). 제스처 중 마운트는 앵커 없이 geometry만 갱신하는
   경로라 조작 중 진입 시 오염이 지속됐음 — 26/27/28 전 빌드 관찰과 일치.
   근거: build 28 세션 C506C1A1(12:22 업로드 로그), off=+683/479 감사가
   정상 재조정과 교차, cw=103398(비-fit) 확인.
2. **P0-2 수정**: 정적 라스터가 long-press 선택 밴드를 구워 넣던 입력에
   whole-move hidden 집합 차감 적용(`SubtitleFrameTrackView` 정적
   signature/factory) — 원위치 파란 잔상 제거, 첫 move input에 재라스터.
3. 무음 행 "+" 상시 활성 + "x" 밀착, 챕터 목록 하단 왼쪽 "추가" 버튼.
4. 배치 8(캐시): `AdaptiveRetainedPageCapacityPolicy` 신설, 4-viewport
   3중복 통합, 티어×예산 4~10(표는 정책 테스트에 고정), shedding 시 즉시
   4, 디코드 버퍼 재사용. waveform 방향성 refill은 파라미터만 준비(방향
   신호 배관은 후속).
5. 배치 9(UI 폴리시): 모노 타임코드 공용 메트릭, 하단 메뉴 정리 + 활성
   언더라인, 트랜스포트 필, 파형 채도 절감·헤어라인 완화.
6. 배치 2 테마 15종(이전 후보) 유지.

## 즉시 남은 절차

1. TestFlight 업로드 결과 확인 및 delivery 기록.
2. 전체 커밋 + `https://github.com/yongyeonyu/taption.git main` 푸시
   (오너 기지시 유효).
3. 오너 물리 확인: 편집 진입 인트로 겹침 소멸, 이동 파란 잔상 소멸,
   무음 "+" 즉시 동작·간격, 챕터 추가, UI 폴리시 인상, 캐시 반응성,
   테마 15종.

## 다음 작업 — 배치 10 (승인됨)

- 아이폰 세로 레이아웃 재구성: `docs/planning_queue/ACTION_ITEMS.md` #10
  스펙(터치패드 제거·타임라인 직접 조작, 통합 필, 자막 바텀시트, 하단
  탭바, 인라인 줌, 토스트). iPad 공용 동작 계약 유지, 단계적 구현.
- waveform 방향성 refill 배관(방향 신호를 WaveformPanelView resolve로
  전달) — 배치 8 후속.
- 캐시 기기 p95 수용 측정(입력 ≤4.167ms, 표시 ≤8.333ms) — iPad 재연결 시.

## stale 스캔 테스트 — 정리 완료 (오너 승인, 2026-08-04)

- 9건 전부 현재 계약으로 재고정(삭제·약화 없음): SoftVisualSystem 2,
  NLEClipStrip 3, ArrowVisibility 1, RenderSpine 1,
  SubtitleLaneBasePresentationOwnerPolicy 2. 유일한 제품측 수정은
  compact-preview 10pt 리터럴의 공용 메트릭 승격.

## 이번 P0 밖의 미해결 물리 게이트

- marker/memo double tap과 shuttle 전환의 소유권.
- iPhone burn-in export의 HEVC, 방향, FPS, 오디오와 첫/중간/마지막 자막
  픽셀.

## 오너 결정 대기

1. `mediaSession` 홈 이탈: 현행 임시저장 유지 또는 자동 프로젝트 생성.
2. 초록콩 형태 유지/원형 복귀.
3. 홈 미디어세션 썸네일 기준.
