DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: C58 read-only proof-scope freshness audit
읽은 파일:
- [audit_nle_goal_completion.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/audit_nle_goal_completion.py)
- [test_audit_nle_goal_completion.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/test_audit_nle_goal_completion.py)
- [NLE_GOAL_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_GOAL_PROTOCOL.md)
- [NLE_EXECUTION_PROTOCOL.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/NLE_EXECUTION_PROTOCOL.md)

결론:
`audit_nle_goal_completion.py`는 `git_sha_matches_head`와 `proof_scope_matches_head`를 구분하여 문서 변경 등 비실행(non-runtime) 변경에 대해서는 기존 증명(proof)의 유효성을 유지하는 합리적인 메커니즘을 제공하고 있습니다. 하지만 **미커밋 변경사항(Dirty Worktree) 누락** 및 **일부 핵심 의존성/스크립트 경로 누락**으로 인해 실제 코드 변경이 있음에도 검증이 통과하는 **False-Proof 위험(False Confidence)**이 존재합니다.

findings:
1. **False-Proof Risks (거짓 증명 위험)**:
   - **미커밋(Dirty) 상태 누락**: `changed_files_since` 함수는 오직 `git diff base_sha..HEAD` (커밋된 파일 목록)만 수집합니다. 만약 개발자가 로컬 워크트리에서 `TimelineViewportCanvas.swift` 같은 핵심 파일을 편집했으나 커밋하지 않은 상태(`dirty state`)라면, 이 미커밋 변경사항들이 변경 목록에 집계되지 않아 `proof_scope_matches_head == True`로 판정되는 중대한 거짓 증명 위험이 있습니다.
   - **코코아팟 및 스크립트 경로 누락**: `NON_DEVICE_PROOF_RELEVANT_PREFIXES` 목록에 라이브러리 의존성을 명시하는 `ios/Podfile` / `ios/Podfile.lock`과 일부 릴리즈 관련/도구 스크립트(예: `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh` 등)가 누락되어 있습니다. 이 파일들이 변경되어 빌드 환경이나 테스트 방식이 바뀌더라도 증명이 stale해지지 않습니다.

2. **Proof-Relevant Path-Prefix Recommendations (추천 프리픽스 경로)**:
   - `ios/Podfile`, `ios/Podfile.lock` 추가 (의존성 변경 대응)
   - `ios/Scripts/` 내의 모든 쉘 스크립트(`.sh`) 및 파이썬 스크립트(`.py`)를 포괄적으로 검사하거나, `ios/Scripts/` 전체 디렉토리를 프리픽스에 포함하여 툴체인 변경 시 무효화되도록 개선.

3. **Exceptions (예외 케이스)**:
   - 현재 `docs/` 및 `implementation_plan.md` 등은 프리픽스 목록에 없으므로 자연스럽게 예외(non-relevant) 처리되고 있습니다. 이는 설계 의도와 일치합니다.
   - 만약 `ios/Taption/` 내부에 번들링된 static 리소스나 다국어 파일(`*.strings`) 등 실행 로직과 무관한 변경만 발생했을 경우, 빌드/동작에 직접 영향이 없음에도 `proof_scope`가 깨지게 되므로, 향후 필요 시 `ios/Taption/` 내 특정 확장자(예: `*.strings`, `*.png`)에 대한 예외 처리를 검토할 수 있습니다.

4. **Focused Tests for Distinguishing git_sha_matches_head from proof_scope_matches_head**:
   - 현재 `test_audit_nle_goal_completion.py`에는 두 판정을 구분하는 테스트(`test_non_device_manifest_can_remain_scope_compatible_after_docs_only_commits`, `test_non_device_manifest_is_stale_after_runtime_or_proof_relevant_commits`)가 작성되어 있습니다.
   - **추가 제안 테스트**:
     - *미커밋 상태 테스트 (Worktree Dirty Test)*: `git_sha_matches_head`가 True이더라도 워크트리에 미커밋 변경이 있는 경우 `proof_scope_matches_head`가 False가 됨을 단언하는 테스트.
     - *의존성 파일 테스트 (Podfile Test)*: `Podfile`이 수정되었을 때 `proof_scope_matches_head`가 False가 됨을 검증하는 테스트.

defer:
- 실제 스크립트 수정(`caffeinate` 가드 및 audit Python 코드/테스트 수정)은 덱스(DEX)의 직접 수정을 위해 이양(defer)합니다. (Support audit only, no patch 제약 적용)

덱스 확인 포인트:
1. `changed_files_since` 실행 시 `git diff HEAD` 및 `git status --porcelain`을 결합하여 미커밋 워크트리 변경을 포함하도록 스크립트를 개선할 것인지 여부.
2. `NON_DEVICE_PROOF_RELEVANT_PREFIXES` 목록에 코코아팟(`Podfile`) 및 툴체인 스크립트 전체를 반영할 것인지 여부.
