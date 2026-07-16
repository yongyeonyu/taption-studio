# RELEASE v01.02.96

Release app version: `01.02.96`
Document version: `01.02.96-ios`
App build number: `328`

Status: `ACCENT_CYAN_SWEEP_CANDIDATE` / `NOT_UPLOADED`

## 변경

C1 후속 — 하드코딩 시안 액센트 스윕 (오너 확정: `accentPrimary` 계열로 통일).

### 1. `Color.cyan` 126곳 → 팔레트 (19파일)
액센트가 사용자 선택 항목이 된 뒤에도 팝업·패널 126곳이 시안을 하드코딩해
orange/green/yellow 테마에서 충돌했다. 전부 `EditorChromePalette`로 배선.

| 역할 | 토큰 |
|---|---|
| CTA 버튼 배경 / 선택 채움 (0.95·0.92) | `accentPrimaryStrongFill` |
| 팝업 테두리 (0.74) | `accentPrimaryBorder` |
| 그 외 (0.07~0.96, 동적 삼항 포함) | `accentPrimary.opacity(원본값)` |
| 액센트 위 텍스트 | `accentOnPrimary` |

- 팔레트가 없던 뷰 15곳에 `@Environment(\.editorInterfaceSettings)` 추가.
- 환경을 읽을 수 없는 5곳(`ButtonStyle`, 저장 프로퍼티/기본 인자)은
  `EditorAccentThemeRuntime.currentTheme.darkAccent` 미러 경유.
- 의미론적 색은 보존: 덮어쓰기 노랑, 삭제 빨강, `Color.blue.opacity(0.86)`.

### 2. 숫자 리터럴로 숨어 있던 시안 4곳 (`Color.cyan` grep을 빠져나감)
전부 `#00C8FF` = v326이 `infoAccent`로 정한 계열이라 `infoAccentColor`로 배선.
- **줌 배지 퍼센트** (`VideoTimelinePanels`): v326이 같은 파일의 형제 줌 배지만
  고치고 놓친 두 번째 인스턴스.
- **자막 편집 패널 스크롤바 썸** (`SubtitleEditorPanelView`): UIKit `UIColor`.
  `updateUIView`에서 팔레트를 주입해 테마 전환 시 즉시 다시 칠해진다.
- 트랙패드 기본 액센트, 레이아웃 핸들 활성 상태.
- 죽은 상수 `SubtitleEditorPanelLayoutMetrics.scrollbarThumbHex`(+핀) 제거 —
  소비처가 없는데 썸 색을 잘못 기술하고 있었다.

### 3. 회귀 가드
`EditorAccentCyanSweepSourceTests` 신규: 앱 소스 전수 walk로 `Color.cyan`과
레거시 `#00C8FF` 숫자 형태의 재유입을 차단.

## 검증

- KPD 정적: `Color.cyan` 0건 · `swiftc -parse` 26/26 PASS · brace/paren 균형 ·
  소스핀 전수 대조(양성 4/4 HIT, 부정핀 오탐 판별 완료) · `validate_version.sh` PASS.
- **build-unverified** — 빌드/기기 검증은 Dex.

## Dex 검증 게이트

1. **기본(blue) 테마**: 팝업 CTA·선택박스·팝업 테두리가 시안 → 페리윙클
   `#7AA2F7`로 바뀌었는지. 이건 의도된 변경(오너 확정, C1 스와치 승인분).
2. 4테마 순환: 병합/분할/시간편집 팝업, 자막 스타일 패널(화자·프리셋·내보내기),
   프로젝트 브라우저, 도움말, 음성입력 패널이 테마를 따라가는지.
3. **화이트모드 대비**: 액센트 채움 위 텍스트가 `accentOnPrimary`로 바뀌어
   가독성이 유지되는지 (기존엔 검정 고정이라 틸 배경에서 깨질 수 있었음).
4. 스크롤바 썸: 자막 편집 패널에서 테마 전환 시 **즉시** 색이 바뀌는지
   (패널 재생성 없이).
5. 줌 배지 퍼센트 텍스트가 테마 정보색을 따르는지.
