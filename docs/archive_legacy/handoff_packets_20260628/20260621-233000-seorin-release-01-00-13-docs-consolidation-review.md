DEX_REVIEW_READY
역할: 서린
범위: docs consolidation after 01.00.13 debugging
읽은 파일: docs/README.md, docs/workflow_operations/HANDOFF.md, docs/quality_validation/test_result.md, docs/planning_queue/lesson_n_learned.md, docs/planning_queue/ACTION_ITEMS.md, docs/agent_communication/jammini_history.md, docs/workflow_operations/AUTOMATION_LOGGING.md, docs/project_reference/TAPTION_BRANDING.md, docs/planning_queue/complete_action_item.md, docs/planning_queue/waste_action_item.md
결론: 01.00.13 (48) TestFlight 배포 및 6월 하순 에디터/키보드 디버깅 완료에 따른 개발 문서 통합/정리 계획 제안을 완료했습니다.
findings:
- **ACTION_ITEMS.md / complete_action_item.md**: 완료된 01.00.13 stabilization 작업 이력을 `complete_action_item.md`로 온전히 이관하고, `ACTION_ITEMS.md`를 다음 우선순위 중심으로 경량화합니다.
- **lesson_n_learned.md**: 이중 차감 높이 붕괴 방지, 재생 정지 지연 복원, 키보드 보존 타겟 선정 등 이번 디버깅 과정에서의 핵심 교훈을 추가합니다.
- **HANDOFF.md / jammini_history.md**: 토큰 최소화 정책에 맞추어 6월 초중순의 과도한 Dated Notes와 예전 히스토리를 `old/` 디렉토리 하위 아카이브로 밀어냅니다.
- **test_result.md**: 01.00.11 스냅샷을 01.00.13 (48) 기준의 검증 증적으로 갱신하고 불필요한 과거 실행 기록을 정리합니다.
- **AUTOMATION_LOGGING.md / TAPTION_BRANDING.md**: 신규 추가된 로그 필드 반영 및 앱 아이콘 리프레시 결정 완료 상태를 갱신합니다.
defer: Review-only 계약에 따라, 문서 내용의 실제 반영 및 물리적 파일 이관은 덱스(Codex)가 직접 하거나 다음 구현 턴으로 위임합니다.
덱스 확인 포인트: 본 제안 사항을 검토하여 채택 여부를 판정해주시기 바랍니다.

---

# Taption Developer Docs Consolidation Plan (Proposal)

본 문서는 `release 01.00.13 build 48` 배포와 6월 하순의 고난도 에디터/키보드 디버깅을 마친 시점에서, 개발용 Reference 문서들을 깔끔하게 정리(Consolidate)하고 토큰 소모를 최소화하기 위한 구체적인 제안을 담고 있습니다.

## 1. 문서별 정리 제안 (Add, Delete, Integrate, Archive)

### [README.md](file:///Users/u_mo_c/Documents/taption/docs/README.md) [INTEGRATE]
- **현황**: 전체 개발 문서의 허브 역할을 정상 수행 중이나, 신규 추가된 `releases/RELEASE_v01.00.13.md` 링크가 누락되어 있습니다.
- **제안**: `1. Documentation Index`의 `8. Release Checkpoints` 항목에 `v01.00.13` 링크 및 타임라인 설명을 갱신하여 인덱스 무결성을 맞춥니다.

### [HANDOFF.md](file:///Users/u_mo_c/Documents/taption/docs/workflow_operations/HANDOFF.md) [ARCHIVE]
- **현황**: `2026-06-19` 이전의 과도하게 긴 일자별 Dated Notes(예: 2026-06-06, 2026-06-05, 2026-06-04, 2026-05-28 등)가 본문에 누적되어 토큰 소모가 매우 큽니다.
- **제안**:
  - `2026-06-19` 및 최신 `2026-06-21 (01.00.13 Build 48)` 이력을 최상단 baseline으로 유지합니다.
  - 6월 중순 이전의 이력(2026-06-06 이하 분량)은 모두 잘라내어 별도의 아카이브 문서 `docs/archive_legacy/HANDOFF_old.md`를 생성하여 분리 보관(Archive)합니다.

### [test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md) [INTEGRATE]
- **현황**: 현재 01.00.11 버전 기준의 Snapshot 및 테스트 실행 내역이 노출되어 있어, 01.00.13 (48) 배포 완료 시점과 미스매치됩니다.
- **제안**:
  - `Current Verification Snapshot`을 `01.00.13 (48) - 2026-06-21` 버전으로 갱신합니다.
  - 이번 01.00.13 빌드 48 배포 시 수행한 `TaptionTests.swift` 및 `SubtitleMergeProposalActionMenuStateTests.swift`를 포함한 Focused Proof 증적으로 갱신하고, 아주 오래된 01.00.08 이전 검증 세부 내용은 제거하여 파일 용량을 컴팩트하게 압축합니다.

### [lesson_n_learned.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/lesson_n_learned.md) [ADD]
- **현황**: 6월 하순(late-June)의 키보드/포커스 관련 핵심 디버깅 교훈이 아직 기록되지 않았습니다.
- **제안**: 다음 3가지 핵심 Lessons를 **2026-06-21** 날짜로 추가합니다.
  1. **이중 차감 높이 붕괴 방지**: 소프트웨어 키보드가 가용 화면의 72% 이상을 점유할 때 container size가 이미 감축된 상태임을 보장하여, sanitized height를 0으로 취급함으로써 팝업 가용 높이 중복 차감 버그를 막는다.
  2. **재생 정지 지연 포커스 복원**: 플레이헤드 재생 중에는 텍스트 입력을 억제하며, 재생이 정지되는 시점(`isPlaying == false`)에 지연 예약을 통해 안전하게 포커스를 복구하여 비동기 Jitter를 방지한다.
  3. **Reconciliation 기반 포커스 보존**: 키보드가 사라질 때 텍스트 편집 모드가 무너지지 않도록, `timelineKeyboardPreservationTarget`을 경유하여 현재 pending transfer, selected, active, boundary-drag state의 우선순위에 따라 보존 세그먼트를 엄격히 갱신한다.

### [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md) [ARCHIVE]
- **현황**: P0 live queue 중 `release-critical code review / refactor / md sync` 항목의 완료된 stabilization 내역(빌드 48 반영 완료)이 아직 남은 작업인 것처럼 잔존해 있어 구분이 모호합니다.
- **제안**:
  - 01.00.13 빌드 48 릴리즈 닫기 관련 완료 내역을 `complete_action_item.md`로 온전히 이동합니다.
  - 현재 남은 Live Queue(P0 광고, monetization, P1/P2 로드맵)를 최상단에 명확하게 배치하여 큐 가독성을 높입니다.

### [jammini_history.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/jammini_history.md) [ADD / ARCHIVE]
- **현황**: 01.00.13 릴리즈 stabilization 검증 작업 내역이 추가되지 않았으며, 6월 초중순의 자막 이동 등 오래된 내역들이 많이 쌓여 있습니다.
- **제안**:
  - `🔍 11. 01.00.13 Build 48 changed-files 무결성 검증 (2026-06-21)` 항목을 최상단에 추가합니다.
  - 6월 중순(1~4번 조치 결과) 이전의 오래된 잼민이 이력들은 하단 `docs/agent_communication/jammini_history_old.md` 아카이브 문서로 밀어내어 본문을 간소화합니다.

### [AUTOMATION_LOGGING.md](file:///Users/u_mo_c/Documents/taption/docs/workflow_operations/AUTOMATION_LOGGING.md) [INTEGRATE]
- **현황**: 최근 디버깅 과정에서 `TouchWidgetPopupViews` 및 `EditorCanvasView`에 추가 적용된 telemetry 로깅 필드가 스펙 문서에 누락되어 있습니다.
- **제안**: `TouchWidgetPopupContainer` 로깅 시 사용되는 `effective_keyboard_height`, `container_already_keyboard_reduced` 및 `timeline_navigation_editing_target_synced` 등 신규 telemetry 필드들의 정의를 추가하고 갱신합니다.

### [TAPTION_BRANDING.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/TAPTION_BRANDING.md) [INTEGRATE]
- **현황**: 이미 주황/보라/초록 테마의 Wordmark 3D 앱 아이콘이 실기기와 카탈로그에 최종 반영 완료되었으나, 후보군(Candidate 01~05) 탐색 단계의 기록이 과도한 비중을 차지하고 있습니다.
- **제안**: `Current asset-catalog decision` 섹션의 최종 리프레시 반영 완료 사실을 명확히 업데이트하고, 후보군 비교 데이터는 아카이브 보존용 최소 요약본으로 축소/정리합니다.

### [complete_action_item.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/complete_action_item.md) [ADD]
- **현황**: 01.00.13 stabilization 완료 이력이 아직 등록되지 않았습니다.
- **제안**: `ACTION_ITEMS.md`로부터 01.00.13 (Build 48) 에디터/키보드 붕괴 차단 및 stabilization 완료 내역을 `QUEUE-2026-06-21-48` 항목으로 정식 이관하고 누적합니다.

### [waste_action_item.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/waste_action_item.md) [INTEGRATE]
- **현황**: 이번 디버깅 과정에서 시도했으나 기각된 아이디어나 비효율적이었던 검증법의 기록 누락.
- **제안**:
  - 재생 정지 즉시 동기식으로 포커스를 복구하여 키보드를 강제 re-activate하려 했던 시도(비동기 resign과 타이밍이 충돌하여 플리커 및 텍스트 뷰 유실 리스크 발생)를 폐기 항목으로 추가하고, 지연 예약(deferred task) 방식이 적합함을 기록에 보충합니다.

## 2. 결론 및 기대 효과
- **토큰 절약**: 불필요한 6월 초중순의 Dated Notes와 잼민이 히스토리 300여 라인 이상을 `old/` 디렉토리 하위 파일들로 이관(Archive)함으로써 LLM 컨텍스트 크기를 최적화하고 추론 비용을 대폭 절감합니다.
- **정보 최신화**: 배포 완료된 01.00.13 (48) 버전에 맞게 전체 문서의 소스오브트루스 데이터를 100% 동기화하여 개발 일관성을 유지합니다.
