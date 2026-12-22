# Taption 00.03.93 (402)

- Release app version: `00.03.93`
- Document version: `00.03.93-ios`
- App build number: `402`
- Candidate source: `main` (`ff28fd478`) plus verified `BUG-015` subtitle selection sweep fix and iPhone 18 Pro Max (`Taption Tests`) physical install cut.

## FINALiER 변경 사항

- 설정 로컬라이징 누락 키(`previewSelectedClip`)를 보완하고 카탈로그를 동기화했습니다.
- 자막 트랙 선택 스윕(`BUG-015`) 시 콘텐츠/뷰포트 좌표 오프셋 충돌과 무효 팬 제스처 선점을 수정해 분할 후 이웃 덮어쓰기와 다중 선택 액션 팝업이 정상 동작하도록 했습니다.
- `EditorInterfaceUserSettingsStore` 기본 Application Support 경로 저장/재로드 검증 테스트를 추가했습니다.
- `FINALiER` (`com.taption.studio`) 배포 대상 기기 패밀리(`2,6`, iPad)와 기존 사용자 승인·선택 클립 미리보기 기본 비활성 정책은 그대로 유지합니다.

## Evidence status

- Source/build (`IPH18D1222`): `validate_version.sh` (`00.03.93 / 402`), `validate_documentation.py`, and `git diff --check` passed. `xcodebuild build` for scheme `"Taption Tests"` (`Debug`, arm64, `SWIFT_OPTIMIZATION_LEVEL=-O`, destination `00008160-000E195A1140000A`) succeeded in 10m45s (`ios/Reports/IPH18D1222/build.log`); built `Info.plist` reported `com.taption.studio.tests`, `00.03.93`, `402`, `UIDeviceFamily = [1, 2]`.
- Install/readback (`IPH18D1222`): `xcrun devicectl device install app` succeeded on physical `소설가유모씨의 iPhone 18 Pro Max` (`00008160-000E195A1140000A`, `ios/Reports/IPH18D1222/install.log`). `xcrun devicectl device info apps` read back `Taption Tests` (`com.taption.studio.tests`) at `00.03.93 (402)` and confirmed `FINALiER` (`com.taption.studio`) remained untouched at `00.03.62 (368)` (`ios/Reports/IPH18D1222/apps-readback.txt`).
- Prior named tests on included source: `BUG-015` fix passed targeted Swift Testing (209/209 across 7 suites, after proving failure with the fix disabled) and physical iPad Pro XCUITest `testPhysicalSubtitleSplitThenCoverOverwritesNeighbor` (1/1 PASS, `ios/Reports/EVNG221222/ipad-bug015-pass.xcresult`).
- Remaining unverified gates: full unit suite on `00.03.93 (402)`, 896 KB Release stack gate, live physical iPhone UI/playback/export observation, TestFlight archive/upload, and App Review submission.
