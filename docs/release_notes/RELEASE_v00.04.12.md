# Taption 00.04.12 (421)

- Release app version: `00.04.12`
- Document version: `00.04.12-ios`
- App build number: `421`
- Candidate source: `main` (committed `ARWNAV1225`–`ENDGAP1226`; sibling `finalier-kit` local `main` commit included).

## FINALiER 변경 사항

- **타임라인 끝 무음 자막 포커스 점프 수정 (`ENDGAP1226`)**:
  - `ContentViewModel+Playback.swift` `syncTimelineNavigationSelection(targetFrame:allowEdgeFallback:)`: 삭제/숨김 클립이 포함된 압축 타임라인에서 스크럽 해제 시 비압축 `timelineSubtitleFrameIndex` 대신 표시 기준 `timelineSubtitleFrameIndexOnDrawnTimeline`을 조회하도록 수정했습니다. (`BMW 740.finalier` 실기기 로그에서 끝 무음 자막 `EB0EAAE6-...` 대신 약 2,117프레임 / 6개 세그먼트 앞 `D5387AD4-...`가 선택되던 원인 해소.)
  - `ContentViewModel+Playback.swift` `syncEditorSelectionAfterBoundaryJump()`: 압축 타임라인 및 무음 경계 이동 시 비압축/비-갭 `displayedSubtitleFrameIndex` 대신 갭 포함 표시 기준 `timelineSubtitleFrameIndexOnDrawnTimeline`(비압축 시 `timelineSubtitleFrameIndex`)을 조회하도록 통일했습니다.
  - `ContentViewModel.swift` `activeSubtitleID(using:)`: 끝부분 무음 구간(마지막 실제 자막 이후)에서 `displayedSubtitleFrameIndex`가 마지막 일반 자막으로 클램프되어 무음 선택/포커스를 가로채던 문제를 수정해, 일시정지 상태의 선택된 세그먼트와 활성 무음 구간(`isGap`)을 먼저 반환하도록 보정했습니다.
- 이전 후보(`00.04.11 / 420`)의 `HWSFX1226`, `CHPBLK1226`, `TRNSRT1226`, `EMOHW1226`, `HWDOCK1226`, `MKRLST1226`, `STTSYN1226`, `EDTDWN1226`, `EXTSUB1226`, `DEVBUG1226`, `PERF20X1226`, `CLPDEL1226`, `RIPTRM1226`, `ARWNAV1225`, `EXPCRS1225`/`EXPDISK1226`/`EXPBGC1226` 변경 사항 포함.

## Evidence status

- Red proof (`ENDGAP1226`, 수정 전): `ios/Reports/ENDGAP1226/red-proof.xcresult` → 신규 회귀 테스트 2건 모두 의도대로 실패 확인 (`2 total / 0 passed / 2 failed / 0 skipped`).
- Green proof (`ENDGAP1226`, 수정 후, `GRZTest-iPad` `57B35A72-9CCA-46AF-8673-7F21F07C45B9`): `ios/Reports/ENDGAP1226/green-proof.xcresult` → **40 total / 40 passed / 0 failed / 0 skipped** (verifying all requested selectors).
- Static checks (`00.04.12 / 421`): `ios/Scripts/validate_version.sh` (`Version OK: 00.04.12`, `Build OK: 421`, `Release checkpoint OK: 4 literals match`, `Engine contract OK: 01.32.00`), `python3 ios/Scripts/build_localization.py check`, `python3 ios/Scripts/inventory_app_brand.py --check` (`user_visible_total: 0`), `PYTHONDONTWRITEBYTECODE=1 python3 ios/Scripts/validate_documentation.py` (`210 repository Markdown files, 126 local links, 9 repository skills, 3 agent wrappers`), and `git diff --check` all passed.
- Physical iPad Pro (`00008112-000964980E45401E`, `소설가유모씨의 iPad Pro`) build, over-install, and readback (`ENDGAP1226`):
  - Build: arm64 Debug `-O` succeeded (`8m36s`, `ios/Reports/ENDGAP1226/device-build.log`, `com.taption.studio 00.04.12 / 421`).
  - Install & readback: `00.04.11 (420)` → `00.04.12 (421)` (`app-before.json`, `app-after.json`, `install.txt`).
  - Data preservation: `DOCS_DIFF: before=968 after=968 missing=0 added=0` (`docs-before.txt`, `docs-after.txt`).
  - Launch & screenshot: `LAUNCH_STATUS=OK` (`launch.txt`), `launch-screen.png` (`2732x2048`, `280K`, `screenshot.txt`).
  - Cleanup: `/tmp/ENDGAP1226-work` removed (`WORK_DIR_CLEAN=1`).
- Remaining unverified gates: physical iPad Pro observation by 대표님 (`ENDGAP1226` 끝 무음 자막 플레이헤드/에디터 포커스 유지 확인) plus carried gates (`HWSFX1226`, `CHPBLK1226`, `TRNSRT1226`, `EMOHW1226`, `HWDOCK1226`, `MKRLST1226`, `STTSYN1226`, `EDTDWN1226`, `EXTSUB1226`, `DEVBUG1226`, `PERF20X1226`, `CLPDEL1226`, `RIPTRM1226`, `EXPCRS1225`/`EXPDISK1226`/`EXPBGC1226`, `ARWNAV1225`); commit, push, TestFlight upload, App Store attach, and review submission have not been performed.
