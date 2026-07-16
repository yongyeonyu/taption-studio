# Phase 1 — 버그·수정 (S / V2 / O2) — 2026-07-16

Branch `phase1` off `main c056cc8de` (푸시 시점 origin/main과 동일 기준, rebase
불필요 확인). Build-unverified; Dex build-gates, device-verifies, and lands on
`main`. 물리 기기 / XCUI 실행 없음, `xcrun swiftc -parse` 구문 검증만 수행.

## S — 종료 시 Encoder 창 잔존 (Darwin.exit 제거) — commit `00340a24c`

**Owner:** `ios/Taption/Core/Common/App/AppExitController.swift`
- 기존: `requestHomeExit()`이 foreground 씬 1개만 destruction 요청 후 0.25s
  타이머로 `Darwin.exit(EXIT_SUCCESS)` 강제 종료 → 멀티씬
  (`UIApplicationSupportsMultipleScenes=true`)에서 두 번째 씬(인코더 창)이
  teardown 도중 프로세스가 죽어 화면 옆에 잔존. HIG/심사 리스크.
- 변경: 종료 = 홈으로. **모든** connectedScenes의 세션을
  `requestSceneSessionDestruction`(options/errorHandler nil)으로 순회 요청하고
  프로세스 수명은 iOS suspend에 위임. `import Darwin`·타이머·exit 경로 완전
  제거.
- 구조: 파괴 fan-out을 `AppExitSceneSessionSurface` 프로토콜(associatedtype
  SceneSession, `AppExitController.swift:18`)로 추상화 —
  `UIApplication` conformance(`:24`), 제네릭
  `requestHomeExit(via:) -> Int`(`:47`, 요청 수 반환). 기존 공개 API
  `requestHomeExit()`(`:41`)·`AppExitRequesting`/`SystemAppExitRequester`는
  시그니처 불변(ContentViewModel+Ads.swift 호출부 무변경).

**Test:** `ios/TaptionTests/Core/AppExitControllerTests.swift` (신규, Swift
Testing) — fake surface로 ①세션 3개 전부 destruction 요청+요청 수 3 ②멀티씬
2개(포그라운드+인코더 형태) 모두 요청 ③세션 0개면 요청 0.

## V2 — 프로젝트 열기 팝업 공통 스타일 통일 — commit `1c834ebf1`

**Owner:** `ios/Taption/UI/Common/SharedEditorHomeViews.swift`
(`ProjectBrowserView`, body `:113`)
- 기존: 시스템 NavigationStack + List + toolbar(시스템 크롬) — 앱 공통 팝업
  스타일과 유일하게 불일치하던 표면.
- 변경: 공통 팝업 아키타입(SubtitleImportRepairPopupView/ExportAdGate 계열)으로
  재구성 — near-black 패널(`Color(0.035, 0.038, 0.042)`), 시안 아이콘+18pt bold
  white 타이틀 헤더(`:130`), Cancel=시안 아웃라인/Import=시안 채움 버튼,
  행 리스트는 square-stroke 콘텐츠 박스 스타일(`:180`). swipe-delete 유지를
  위해 List 유지(`.listStyle(.plain)` + `scrollContentBackground(.hidden)`).
- 호환 보존: `sheet.project_browser`, `button.project_browser.N` 식별자,
  Cancel 라벨(AppStoreScreenshotCaptureUITests가 `buttons["Cancel"]`로 탭),
  행 터치다운 타이밍 훅(`projectOpenRowTouchDownHandler`) 전부 유지. 신규
  식별자 `button.project_browser.cancel` / `.import` 추가.

## O2 — canvas 설정이 재생헤드 위젯에 가려짐 — commit `7f67edad4`

**원인:** canvas 설정 팝오버는 videoPlayer 위젯 내부(zIndex 10_000은 패널
로컬 스태킹)인데, 시간/자막 미리보기 위젯은 위젯 호스트 전체 위
`.overlay`(editorWidgetOverlay → TimelinePlayheadOverlayView zIndex 80)에서
그려져 **어떤 패널 내부 zIndex로도 역전 불가** — 팝오버가 항상 밑에 깔림.

**변경(4파일):** 팝오버 표시 상태를 PreferenceKey로 캔버스까지 올리고, 표시
중에는 재생헤드 위젯 행(시간/프레임 + 자막 미리보기)을 숨겨 canvas 설정이
완전히 보이고 탭도 가능하게 함(위젯 행의 터치 가로채기도 함께 해소).
- `EditorCanvasView+Widgets.swift:9` —
  `VideoCanvasSettingsPresentationPreferenceKey`(Bool, OR reduce) 신설;
  `:344` TimelinePlayheadOverlayView에 `hidesPlayheadWidgets:` 전달.
- `VideoPlayerPanelOverlays.swift:282` — VideoCanvasControlsMenuView가
  `.preference(...)`로 `isPresented` 방출.
- `EditorCanvasView.swift:315` — `@State isVideoCanvasSettingsPopoverPresented`;
  `:813` `.onPreferenceChange`로 미러링.
- `TimelinePlayheadOverlayComponents.swift:332` — `hidesPlayheadWidgets`
  파라미터(default false, 유일 호출부는 위 한 곳); `:398` 위젯 행 구조 게이트.
- 스코프 노트: 팝오버가 열리면 위젯 행이 (겹침 여부와 무관하게) 잠시
  사라지는 동작 — 겹칠 때만 숨기려면 anchor-geometry 교차 판정이 추가로
  필요해 단순 suppress를 택함. 재생헤드 라인/슬라이스 그립은 유지됨(스펙
  범위 밖). 기기에서 그립-팝오버 겹침이 관찰되면 후속 조정.

## 기기 검증 체크리스트 (Dex)

1. **S 멀티씬 종료**: 인코딩/익스포트 등으로 두 번째 씬을 띄운 상태에서 종료
   → 앱 스위처/Slide Over/Split 위치에 잔존 창 **0**; 단일 씬에서도 종료 후
   홈 복귀(체감 동일) 확인. 종료 직후 앱 재실행 시 스냅샷 복원 재실행 없음.
   단위테스트: `swift testing` AppExitControllerTests 3건 실행 수 xcresult로
   확인(셀렉터 괄호 주의).
2. **V2 팝업 육안**: 홈 → 프로젝트 열기 → 다크 패널+시안 액센트가 다른
   팝업들과 일치하는지; 행 탭 오픈, 스와이프 삭제, Cancel/Import 동작;
   iPhone 컴팩트에서 헤더 버튼 잘림 없는지. 기존 UITests
   (ProjectOpenVideoLoad / AppStoreScreenshotCapture) 그린 확인.
3. **O2 z-order**: 비디오 로드 → 재생(미리보기 위젯 표시) → Canvas 버튼 →
   설정 팝오버가 위젯에 가려지지 않고 전 항목 탭 가능; 닫으면 위젯 복귀.
   포트레이트/랜드스케이프·iPhone/iPad 각 1회.
