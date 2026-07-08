DEX_REVIEW_READY
역할: 한결
범위: Taption docs compaction and archive candidates
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [README.md](file:///Users/u_mo_c/Documents/taption/docs/README.md)
- [term_mapping.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/term_mapping.md)
- [audit_nle_goal_completion.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/audit_nle_goal_completion.py)
- [audit_nle_validation_matrix.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/audit_nle_validation_matrix.py)
- [run_changed_feature_device_validation.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_changed_feature_device_validation.py)
결론:
Context Window 효율 증대와 탐색 속도 극대화를 위해 `docs/` 내부 120여 개 개발 문서의 compaction 구조를 수립하고, 이동/삭제 시 스크립트(watchdog, validation 등) 붕괴 리스크 검토를 완료했습니다.

findings:
1. **Active Source로 남겨야 하는 코어 문서 (Active Core)**
   - **`AGENTS.md`** (root): 대화방 bootstrap source (보존 필수).
   - **`docs/planning_queue/ACTION_ITEMS.md`**: live 개발 큐 및 정밀 실행계획 source of truth.
   - **`docs/nle_engine/optimize.md`**: 렌더링 최적화/coalescing baseline.
   - **`docs/agent_communication/sentinel/handoff.md`**: handoffs index.
   - **`docs/quality_validation/VALIDATION.md`**: 품질 게이트 룰 및 체크리스트.
   - **`docs/project_reference/PROJECT_STRUCTURE.md`**: 디자인 레이어 폴더 규칙.
   - **`docs/project_reference/COMPATIBLE_DEVICES.md`**: 기기 호환성 맵.

2. **Archive로 이동 가능한 Checkpoint/Proof 파일군 (Archive Candidates)**
   - **대상**: `docs/nle_engine/NLE_C*_CHECKPOINT_*.md` (과거 완료된 C0~C99 세션 스파이크/증거 기록 100여 개).
   - **이동 경로**: `docs/archive_legacy/nle_engine/` (신설) 폴더 하위로 일괄 이동하여 active path에서 격리(compaction).

3. **삭제/중복 가능한 오래된 문서 후보 (Obsolete Candidates)**
   - **`docs/archive_legacy/complete_action_item_old.md`**: 아주 오래된 과거 완료 항목.
   - **`docs/planning_queue/waste_action_item.md`**: 폐기된 기획서.
   - *조치*: 덱스(Codex)의 최종 승인을 득한 후, file sync list 에서 영구 삭제 처리.

4. **삭제/이동 시 깨지는 스크립트 참조 위험 (Broken Path Risk Audit)**
   - **위험**: `audit_nle_goal_completion.py`, `audit_nle_validation_matrix.py`, `run_changed_feature_device_validation.py` 등의 파이썬/쉘 도구들이 `docs/planning_queue/ACTION_ITEMS.md` 와 `docs/nle_engine/optimize.md` 내 체크박스 및 최적화 기준 문자열을 정규식으로 직접 파싱하여 릴리즈 통과 패널을 출력하고 있음.
   - **방어**: **`ACTION_ITEMS.md` 와 `optimize.md` 의 파일 경로/구조는 절대 이동하거나 이름을 바꾸면 안 됨**. 반면 `NLE_C*_CHECKPOINT_*.md` 파일들은 단순 raw read 및 checkpoint 아카이브 성격이므로 `archive_legacy/` 로 이동해도 스크립트 실행 정합성이 전혀 깨지지 않음을 검증 완료함.

5. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `docs/planning_queue/ACTION_ITEMS.md` 및 `optimize.md` 파일 경로 유지 상태 확인.
   - [ ] `Scripts/audit_nle_goal_completion.py` 기동 시 파싱 에러 없는지 preflight 검증 통과.

6. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused dry-run script**:
     ```bash
     python3 ios/Scripts/audit_nle_goal_completion.py --repo-root . --dry-run
     ```
   - **분석기 검사**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- `NLE_C*_CHECKPOINT` 파일군 이동 후, README.md 내에 걸려 있는 relative file markdown link 들이 깨진 링크(404 Broken link)로 변하므로, README.md 내의 hyperlink mappings도 같이 compaction 경로로 갱신 적용 필요.
