# test_case.md

이 문서는 최신 QA 실행 규칙만 짧게 유지한다. 자세한 과거 증거는 `Reports/Logs/`와 git history를 본다.

## 공통 규칙
- 사용자 표시 문구는 영어
- 기능 변화가 있으면 Help와 테스트를 함께 본다
- 스냅샷이 있으면 경로만 남기지 말고 채팅에 바로 보여준다
- gesture / timeline / touch 문제는 스냅샷만으로 끝내지 않는다
- 관련 없는 큰 테스트를 먼저 돌리지 말고, 가장 좁은 proving test부터 시작한다
- 기본 `xcodebuild`는 `-quiet` 또는 `Scripts/lib/xcode_logging.sh` wrapper를 사용하고, 자세한 로그는 `Reports/Logs/` 파일로 남긴다

## Quick Test
사용처:
- 단일 owner 파일 수정
- 문서 외의 작은 UI / UX / Core 수정

기본 절차:
1. 변경 파일 확인
2. 가장 가까운 unit test 실행
3. Swift 변경이면 build 또는 test로 컴파일 확인
4. UI 변경이면 snapshot 또는 UI smoke 추가
5. 의미 있는 배치면 `Reports/Morning/latest.md` 갱신

예시:
```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -quiet
Scripts/capture_simulator_snapshot.sh
```

## Major Test
사용처:
- timeline
- touch widget
- import/open file
- voice input
- split/merge
- undo/redo focus

기본 절차:
1. 관련 unit / UX tests 묶음 실행
2. 필요 시 UI smoke 1개 이상
3. snapshot 또는 simulator manual proof
4. 연결된 iPad가 있으면 install 여부 판단

예시:
```bash
xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/UX/TimelineTrackpadGesturePolicyTests -only-testing:TaptionTests/UX/TimelineViewportStateTests -quiet
Scripts/list_test_devices.sh
Scripts/install_connected_device.sh
```

## Real Device Test
사용처:
- 연결된 iPad에서 기본 재생/프레임/시간/playhead/timeline 상태를 직접 증명해야 할 때
- Debug/Beta 전용 자동검증 로그와 스냅샷이 필요한 때
- 자막 세그먼트 편집까지 한 번에 확인해야 할 때

기본동작:
```bash
cd ios
DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh basic
```

STT / Auto Caption 검증:
- video+SRT 세트로 시작한 경우 먼저 자막 에디터 `[x]`를 눌러 `No subtitles loaded.` 상태와
  영상 유지 상태를 확인한 뒤 Auto Caption Start를 눌러야 한다.

풀 검증:
```bash
cd ios
DEVICE_ID=<device-id> Scripts/run_real_device_validation.sh full
```

증거 위치:
- `ios/Reports/BetaDeviceTest/<run-id>/real-device-*-validation.jsonl`
- `ios/Reports/BetaDeviceTest/<run-id>/automation-latest.jsonl`
- `ios/Reports/BetaDeviceTest/<run-id>/device-test-output/`

상세 체크리스트와 Help 반영용 내부 문구는 `docs/real_device_testing/README.md`를 본다.

## Full Test
사용처:
- 체크포인트 커밋 전
- release / TestFlight 직전
- 여러 hotfix를 한 번에 묶을 때

기본 절차:
1. local fixture 점검
2. 관련 focused tests
3. wider regression
4. snapshot
5. connected iPad install
6. morning report 정리

예시:
```bash
Scripts/check_local_fixtures.sh
Scripts/run_progress_checkpoint.sh
Scripts/install_connected_device.sh
```

## 현재 자주 쓰는 proving suites
- import: `PairedFileResolverTests`, `ContentViewModelTests`
- touch-widget: `TimelineTrackpadGesturePolicyTests`, `TimelineTrackpadCompletionPolicyTests`, `TimelineViewportStateTests`
- split / boundary: `SubtitleTimelineRowsTests`
- undo / redo focus: `SubtitleEditHistoryFocusResolverTests`, `ContentViewModelTests`
- UI smoke: `TaptionUITests`

## 실패 처리
- 앱 회귀면 좁게 고치고 같은 proving test를 다시 돌린다
- simulator runner 문제면 앱 회귀와 분리해서 기록한다
- 데스크탑 parity가 애매하면 데스크탑 코드를 다시 확인하고 추측하지 않는다
