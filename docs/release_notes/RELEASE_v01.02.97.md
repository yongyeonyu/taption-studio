# RELEASE v01.02.97

Release app version: `01.02.97`
Document version: `01.02.97-ios`
App build number: `329`

Status: `KEYBOARD_HIDE_FIX_CANDIDATE` / `NOT_UPLOADED`

## 변경

편집 모드에서 키보드 숨김 프레스가 삼켜지던 잔여 케이스 수정 (오너 리포트:
"편집 모드에서 터치를 한번 해야 키보드 숨김이 되는 경우도 있네"). `5f9d2332e`가
같은 계열의 boundary-jump 창을 고쳤지만, 시계 없는 블로커 하나가 남아 있었다.

### 1. 근본 원인 — 짝 없는 래치 (`b63011fbd`)

`syncNavigationTargetForEditingEntry`가 편집 진입마다
`keyboardNavigationInteractionSourceID`를 걸고 있었다. 이건 *인터랙션* 선언이고,
인터랙션은 `beginKeyboardNavigationInteraction` / `beginFastVerticalNavigation`가
소유하며 각각 release와 짝이 맞는다. sync에서 걸린 래치엔 짝이 없었다: 같은
세그먼트 재진입은 `prepareTextEditingTransferIfNeeded`의 `skipped_same_target`
분기로 빠져 실드를 안 걸고, `completeSubtitleEditorTransferIfNeeded`는
`pending==focused || shield==focused`를 요구하므로 영영 early-return한다. 래치가
`shouldBlockKeyboardResignDuringNavigation`을 true로 만들어
`resignFirstResponder()`가 false를 반환 → 키보드가 안 내려간다. 타임라인/비디오
위젯을 아무거나 터치하면 `endKeyboardNavigationInteraction`이 첫 줄에서 래치를
nil로 만들어 두 번째 프레스가 먹힌다. 그래서 "터치 한 번". 교차 세그먼트 진입은
실드가 걸리고 정상 해제되므로 "경우도"였다.

래치는 **이중 역할**이라 그냥 지울 수 없었다 — 같은 세그먼트 재진입 중 SwiftUI가
행의 UITextView를 교체할 때 키보드를 보존하는 토큰이기도 했다. 그 절반은
`markRecentKeyboardPreservingTarget`가 이어받는다(unregister 보존 사다리엔
먹이지만 resign 블록엔 안 먹이고, 자기 시계로 만료).

### 2. 래치 시한 (`keyboardNavigationInteractionLatchMaximumAge = 1.2s`)

덤이 아니라 필수. `handleEditingPlaybackBoundaryJump`는 편집 중 래치를 무조건 걸고
throttle 분기에서 전송·포커스 요청·end 호출 없이 return한다 — 연타의 마지막
프레스가 정확히 throttle이 버리는 그 프레스다. `SubtitleEditModeCoordinator`의
deferred-focus abort들도 같은 방식으로 좌초시킨다. 모든 래치 쓰기를 setter 하나로
모아 `beginFastVerticalNavigation`(필드 직접 대입이었음)이 born-expired 되지 않게
했다. 시한은 **키보드를 붙잡는 4개 read**에만 걸리고 resign-shield 항엔 안 걸린다.

### 3. 드래그 상수 명명 (`preservingTouchUserHideShieldMaximumAge = 0.4`)

이름 없던 `maximumAge: 0.8` 리터럴 3곳을 `boundaryJumpUserHideShieldMaximumAge`의
쌍둥이로 명명. **살아있는 창을 절반으로 줄인다** — 이 실드의 유일한 일은 OS의
후행 transient will-hide를 흡수하는 것이므로 0.4s면 충분하고, 경계 드래그 후
0.65s 안에 누른 hide가 삼켜지던 창이 좁아진다.

### 4. 갭 해치 (`shouldDismissGapEditingOnKeyboardHide`)

갭 행의 입력 표면은 숨은 리텐션 필드라 `keyboardRetentionInputSegmentID`가 편집
내내 걸려 있고, `isUserInitiatedKeyboardHide`가 이를 "키보드는 살아야 한다"로 읽어
유저 hide를 거부하는데 hide 경로에서 이를 지울 수 있는 게 없다. 기존
empty-timeline 해치는 `count == 0`만 커버 → **자막이 있는 타임라인의 갭**은 해치가
없었다. identity 체크 2개가 이걸 해치로 유지한다(구멍이 아니라):
- 리텐션이 **다른** 세그먼트에 걸렸으면 진짜 전송 → 계속 차단
- focus 실드가 nil이거나 **갭 자신**일 것. 갭 진입은 실드를 갭에 걸고 그 실드의
  유일한 해제는 포커스 도착인데 갭엔 오지 않는다 → `isBlockingFocusAcquisitionForKeyboardHide`가
  갭 편집 내내 영구 true. 여기 게이트를 걸면 **해치가 죽은 코드가 된다**(리뷰에서 발견).

### 5. 죽은 팔레트 토큰 제거 (`4ae18cc85`)

`EditorChromePalette`의 `keyboardOverlay*` 10개 — 전 트리 평문 grep 소비처 0.
실제 터치위젯 채움색은 `TrackpadSpecialTouchAreaView`에 있다. (`kpd-main`의 테마
스윕 반영 후 재검증 — 여전히 0.)

## 검증 상태

- **build-unverified** — 빌드/기기 검증은 Dex.
- KPD 정적 검증: brace 균형(7파일), 갭 해치 시그니처=호출부=테스트 3자 일치,
  해치 호출 개수가 empty-timeline 쌍둥이와 파일별 일치(2:2, 4:4),
  래치 raw write 잔존 0(setter 본체 제외), `maximumAge: 0.8` 잔존 0.
- 신규/수정 테스트: `editingEntrySyncClearsStaleTransferStateWithoutArmingInteractionLatch`(개명·계약 변경),
  `editingEntrySyncPreservesKeyboardAcrossSameSegmentTextViewReplacement`,
  `strandedKeyboardNavigationInteractionLatchExpiresOnItsOwn`,
  `fastVerticalNavigationLatchIsStampedAndNotBornExpired`,
  `preservingTouchShieldIsShortLikeItsBoundaryJumpTwin`,
  `strandedNavigationInteractionLatchCannotOutliveAHandoff`,
  `gapEditingInPopulatedTimelineStillDismissesOnUserHide`.
