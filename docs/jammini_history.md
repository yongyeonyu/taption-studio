# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

> [!NOTE]
> 2026-06-03 이전의 오래된 잼민이 히스토리 내역은 [jammini_history_old.md](old/jammini_history_old.md) 아카이브 파일로 분리 보관하고 있습니다.

---

## 🔍 1. 잼민이 통신 ACK 재확인 및 review 산출물 기반 개발문서 보강 (2026-06-12)
- **내용**: 잼민이 통신 경로와 최근 review/audit 산출물을 다시 확인하고, 그 결과를 협업 운영 문서와 히스토리에 반영했습니다.
- **통신 확인 결과**:
  - 처음에는 helper가 root project conversation에 `DEX_TASK_PACKET`만 남기고 실제 worker를 깨우지 못하고 있음을 확인했습니다.
  - 이후 실제 Jammini 대상이 root의 child인 `Teamwork Multi-Agent Team` conversation이라는 점을 재확인했고, 그 대상에 직접 probe를 보내 root에 `ACK | 잼민이 | team route probe`가 올라오는 것을 확인했습니다.
  - 이 결과를 바탕으로 helper 기본 목적지를 팀 conversation 우선으로 수정하고, 새 채팅에서 통신 이상이 의심될 때는 `--status` 확인 후 실제 ACK probe까지 봐야 한다는 점을 [AGENTS.md](../AGENTS.md)와 [cooperation.md](cooperation.md)에 반영했습니다.
- **이번에 확인한 잼민이 산출물 핵심**:
  - `.agents/orchestrator_review/handoff.md`, `.agents/auditor_review/handoff.md`, `.agents/victory_auditor/handoff.md`, `.agents/sentinel/handoff.md` 기준으로, 이전 review batch에서 다음 다섯 축의 개선과 검증 완료 기록을 재확인했습니다.
  - `CADisplayLink` retain cycle 정리
  - `StoreKit` 비동기 task의 `[weak self]` capture 보강
  - `TimelineViewportState.followPlayheadCentered()`의 redundant update early return
  - `TimelineTrackpadUIView` 해제 시 pending `DispatchWorkItem` cancel
  - double-tap threshold 상수의 `TimelineTrackpadGesturePolicy` 중앙화
- **검증 이력 메모**:
  - 잼민이 handoff에는 generic iOS build 성공, focused simulator tests 성공, 그리고 별도 victory audit의 `TaptionTests` 전체 green 기록이 남아 있습니다.
  - 이 문서는 잼민이 산출물의 원문을 대체하지 않고, 어떤 결과를 개발 운영 규칙에 채택했는지 추적하기 위한 인수인계 레이어로 유지합니다.

## 🔍 2. 한-영 용어 매핑 사전(term_mapping.md) 보강 및 자동 업데이트 규칙 정비 (2026-06-12)
- **내용**: 사용자와 에이전트 간의 용어 소통 혼선을 방지하기 위해 용어 사전 파일([term_mapping.md](term_mapping.md))을 상세 보강하고 에이전트의 개발 지침([AGENTS.md](../AGENTS.md))을 수정했습니다.
- **주요 용어 정의 추가**:
  - **ㄴ 핸들 / 레이아웃 조절 핸들 / 코너 핸들**: `LShapeHandle` / `EditorLayoutSplitHandleLayer` (비디오 플레이어 좌하단 모서리에 그려지는 `ㄴ` 자 모양 드래그 핸들).
  - **덮치기 / 덮치기 동작**: `resolvedSingleEdgeOverwriteAdjustment` (좌우 화살표 핸들을 끌어서 인접 자막/무음을 침범해 덮어쓰고 늘리는 양방향 동작).
  - **덮치기 팝업**: `SubtitleMergeProposalPopupView` / `SubtitleSelectionActionPopupView` (덮치기 발생 시 터치 위젯 위에 뜨는 Overwrite 버튼 포함 2x2 팝업).
  - **자막 경계 / 세그먼트 경계**: `SubtitleBoundaryEdge` (`.start`/`.end`) / `SubtitleBoundaryFrameRange` (세그먼트의 시간적 범위선).
  - **자르기 / 슬라이스**: 플레이헤드 아래 빨콩(`redKnobCenterY`)을 하향 스와이프하여 자막을 쪼개는 제스처.
  - **밀기 / 밀기 동작**: 자막 경계 조절 시 뒤의 인접 자막들이 삭제되거나 덮어쓰이지 않고 뒤로 밀려나는 동작(Ripple Edit 형태).
  - **자동인식 / 자동음성인식 vs 받아쓰기 / 음성인식**: 비디오 음성 분석을 통한 자동 자막 생성(`autocaption`)과 마이크를 통한 사용자 목소리 텍스트 입력(`VoiceSegmentSpeechInput`)의 차이를 명확히 구분.
  - **세모 / 네모 (줌 Preset 버튼)**: 세모는 8초 구간 줌, 네모는 화면 맞춤 줌으로 용어 사전에 정식 등록.
- **에이전트 행동 규칙 추가**:
  - 개발 진행 중 정의나 보강이 필요한 용어(모호한 명칭, 기능 명칭 등)가 발견되면 에이전트가 사전에 자동으로 추가 기재하고, 이를 사용자에게 보고 및 피드백 요청하도록 `AGENTS.md` 유지 규칙에 명문화함.
