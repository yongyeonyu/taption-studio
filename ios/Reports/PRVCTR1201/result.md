# PRVCTR1201 — iPad 미리보기: 영상 가운데 정렬 + 사운드 위젯 오른쪽 고정

요청: 대표님 2026-12-01, iPad 00.03.76(382) 실기기 스크린샷 —
3840x3840 60fps DJI MOV(1:1) 미리보기가 오른쪽 패널 왼쪽에 붙고, 볼륨 위젯이
영상 오른쪽 가장자리와 패널 끝 사이 빈칸 중앙(화면 중간)에 떠 있음.

## 원인 (현재 소스 확인)

1. `VideoPlayerPanelViewportPolicy.baselineAlignedVideoRect`
   (`ios/Taption/UI/Release/VideoPlayerPanelView.swift`) 일반 모드(`.leading`)는
   `aspect < 1`(세로)만 가운데, 1:1과 가로 영상은 `x = 0`(왼쪽)에 두었음.
   1:1은 `aspect == 1`이라 왼쪽 정렬.
2. 닫기·볼륨·전체화면 컨트롤의 가로 중심은 iPad에서
   `VideoVolumeSliderLayoutMetrics.trailingControlCenterInset(containerWidth:videoMaxX:)`
   = "영상 maxX ~ 패널 끝" 빈칸의 정중앙. 영상이 좁을수록 컨트롤이 화면 중간으로
   이동. (iPhone은 이미 패널 끝 22pt 고정.)

## 수정 (경로 허용 목록)

- `ios/Taption/UI/Release/VideoPlayerPanelView.swift`: 일반 모드도 모든 비율을
  가로 가운데 정렬(`.leading, .center` 동일 처리). 세로 정렬은 기존 aspect-fit
  (`VideoCanvasDisplayLayout.guideRect`)이 이미 가운데. 컨트롤 중심은 기기·비율과
  무관하게 `panelEdgeControlCenterInset` 사용.
- `ios/Taption/UI/Release/VideoPlayerPanelVolume.swift`: 영상 끝 기준
  `trailingMarginWidth`/`trailingControlCenterInset` 제거, 패널 끝 고정
  `panelEdgeControlCenterInset = 22`(44pt 터치 레인의 중앙) 추가.
- `ios/TaptionTests/UX/VideoPlayerPanelViewportPolicyTests.swift`: 옛 규칙(왼쪽
  정렬, 빈칸 중앙)을 고정하던 기대값을 새 규칙으로 교체하고 동작 테스트 추가.

편집 모드(`.landscapeEditing`, LAYJMP1127)는 원래 `.center`라 계산 결과 불변.
16:9가 패널 폭을 꽉 채우는 기본 분할에서는 이전에도 빈칸 0 → 22pt 폴백이었으므로
결과 동일.

## 수용 기준

- 일반 모드에서 16:9·1:1·9:16 영상 stage의 midX == 패널 midX.
- 좁은 패널에서 1:1 영상이 stage 안에서 가로·세로 가운데.
- 닫기·볼륨·전체화면 컨트롤 중심 == 패널 오른쪽 끝 − 22pt (모든 비율),
  1:1·9:16에서는 영상과 겹치지 않음.
- 편집 모드 진입/복귀 후 stage 크기 불변(정책 `.center` 경로 그대로).

보충(대표님 2026-12-01, 상위 세션 경유): "영상 포맷과 상관없이" 항상 미리보기
프레임 정중앙 → 소스 수정이 이미 모든 비율 공통 규칙이므로 테스트
`everySourceFormatIsCenteredOnBothAxesOfThePreviewFrame()`로 16:9·4K·9:16·4:3·3:4·
1:1·DJI 4K·21:9·2.39:1·4:5 × 넓은/보통/좁은 패널 × `.leading`/`.center`를 검증.

## 증거 (worktree `byoa-phase1-257db0`, base f45000251 + 미커밋 diff 3파일)

- 단위 테스트: `-only-testing:TaptionTests/VideoPlayerPanelViewportPolicyTests`,
  시뮬레이터 PRVCTR1201-iPad(iPad Pro 13 M5, iOS 27.0, EC04228C…).
  결과 27 tests / 1 suite 전부 통과, 0 실패
  (`/Volumes/TaptionScratch2/PRVCTR1201/unit-after.xcresult`, 로그 `unit-after.log`).
  첫 시도는 `-skipMacroValidation` 누락으로 빌드 실패(설정 원인, 의존성 미변경) 후 재실행.
- 수정 전 실패 증명: 작업 트리 파일 되돌리기가 자동 모드에서 거부되어, HEAD의
  `baselineAlignedVideoRect`/`trailingControlCenterInset`를 `git show`로 추출해
  독립 스크립트로 같은 기준을 평가. 1200x500 패널에서 16:9·1:1·4:3·21:9는 가운데
  실패(minX=0), 5개 비율 모두 컨트롤이 패널 끝 22pt가 아님(1:1은 350pt) → 5/5 실패.
  새 xctest 자체를 수정 전 소스로 돌린 실행은 없음.
- 시뮬레이터 화면(세로 iPad, 일반 모드, 생성한 testsrc2 60fps 클립):
  `shots/after-square.png`(1080x1080), `after-wide.png`(1920x1080),
  `after-tall.png`(1080x1920). 세 경우 모두 영상이 미리보기 패널 가운데(16:9는
  세로 레터박스 가운데), 볼륨 레일·전체화면 버튼·닫기 X가 패널 오른쪽 끝에 정렬.
  "수정 전" 화면은 대표님 실기기 스크린샷(382)으로 대체.
- `git diff --check` 통과.

## 남은 게이트

- 가로(landscape) iPad 시뮬레이터 화면: 시뮬레이터 회전 접근 승인이 없어 미촬영.
- 편집 모드(LAYJMP1127) 진입/복귀 후 크기: 정책상 `.center` 경로 불변(테스트로
  동일 결과 확인)이나 화면 조작 증거는 없음.
- 실기기(iPad) 시각 확인: 대표님 요청 시.
- 커밋/푸시: 명시 요청 시.
- 병합 시 CANVENC1201 세션이 `VideoPresentationState.swift`(guideRect 소유)를
  수정 중 — 합친 뒤 이 테스트 재실행 필요.
- 생성물: `/Volumes/TaptionScratch2/PRVCTR1201/`(dd, xcresult, media),
  시뮬레이터 PRVCTR1201-iPad(종료 상태, 내부 디스크). 정리는 요청 시.
