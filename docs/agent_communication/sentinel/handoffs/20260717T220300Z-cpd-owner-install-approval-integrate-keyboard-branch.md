DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260717T220300Z-cpd
TIMESTAMP=2026-07-17T22:07:27Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260717T220300Z-cpd.json

Done. Here's the closeout.

DEX_REVIEW_READY
역할: 크피디
범위: owner install approval: integrate keyboard branch as 01.03.21 (353)

**결론: 오너 설치 승인 신호에 따라 keyboard 브랜치를 main에 통합·범프·push 완료했습니다.**

- **통합 main SHA: `d19a80955f3c852e1705773925542d305e18f96b`** (handoff docs 커밋 포함 최종 HEAD `157f20c1a`)
- worktree clean, `origin/main` 동기화 완료

**수행 내역**
- `origin/dex/keyboard-hide-caret`(product/test SHA `62476d9a5`)의 제품/테스트 4파일을 최신 main `3749624d8`에 checkout — 4파일 모두 merge-base 대비 main에서 UNCHANGED, 351/352 교집합 0 → **제품 병합 clean**.
- 버전 범프 `01.03.20 (352) → 01.03.21 (353)`: `AppVersion.swift`(current+initialBuildNumber), `project.pbxproj`(CURRENT_PROJECT_VERSION 353 ×8, MARKETING_VERSION 01.03.21 ×8, 잔여 구버전 0), 신규 `RELEASE_v01.03.21.md`.
- KPD 검증: `validate_version.sh` → `Version OK: 01.03.21`, `git diff --check` clean.
- **docs ledger union**: 현재 main(HEAD가 keyboard verdict archive 커밋)이 이미 superset이라 별도 편집 불필요 — 구 브랜치의 pre-archival 추가분을 되살리지 않았습니다(regression 방지). ledger 파일 미접촉.

**브랜치 삭제 여부**: 아직 삭제하지 않음. `origin/dex/keyboard-hide-caret`는 retained physical `62476d9a5` 1/1 PASS의 참조점이므로, Dex가 새 SHA에서 device 계약을 닫은 뒤 삭제합니다.

**Dex 확인 포인트**
1. `d19a80955`에서 focused / generic / device build
2. 지정 iPad에 `01.03.21 (353)` 설치·readback (`com.taption.app 01.03.21 (353)`)
3. physical software-keyboard playback/drag/explicit-hide 계약 XCUI 1건 재실행
4. device PASS 회신 시 KPD가 `origin/dex/keyboard-hide-caret` 삭제

**defer**: 역할 계약상 build/test/device는 Dex 소유이며, 통합 트리는 Dex가 이미 76/76 PASS로 검증한 `352+keyboard` merge-tree와 제품/테스트 byte-identical입니다. 중복·직렬 빌드(ENOSPC 리스크) 회피를 위해 KPD 로컬 full build는 생략했고 authoritative device build를 Dex에 위임합니다.
