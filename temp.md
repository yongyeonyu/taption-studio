# temp.md — 미완료 구현 큐

`temp.md`에는 소스 구현이 남은 항목만 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

## THM907A001 — 커스텀 테마 가로 화면 미리보기 확대

- 요청: 커스텀 테마 색상 미리보기를 실제 iPad 가로 편집 화면과 동일하게 축소 표시하고, 미리보기 폭을 넓히며 왼쪽 표면·색상 조절 영역은 내용에 맞게 좁힌다. 대표님 `ㄱㄱ` 승인. 임시 브랜치는 생성하지 않는다.
- 원인: `EditorThemePreviewScene.swift`는 768×1024 세로 캔버스와 별도 예제 패널 조합을 사용한다. `EditorSettingsPopupView+Release.swift`는 미리보기 폭을 280으로 고정하고 색상 조절 영역에 남은 폭을 모두 할당한다. 비율만 변경해도 실제 화면과의 동일성은 확보되지 않는다.
- P1 통합 실행 계획: 표시 데이터 선택 확인 → 실제 가로 편집 화면의 읽기 전용 재사용 경계 확인 → 가로 화면 축소 렌더링 및 좌우 폭 조정 → 관련 테마/레이아웃 검증. 다른 미완료 요청은 이 실행 범위에 포함하지 않는다.
- 인터뷰: 1 현재 작업 화면(영상·자막·배치) 그대로 / 2 고정 예제 데이터로 실제 편집 화면 표시. 사용자 답변 대기.
- 초기 변경 허용 범위: `temp.md`, `ios/Taption/UI/Release/SettingsRelease/EditorThemePreviewScene.swift`, `ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView+Release.swift`, `ios/TaptionTests/UX/EditorAccentThemePaletteTests.swift`. 실제 편집 화면 재사용을 위해 다른 소유자 변경이 필요하면 경로와 이유를 먼저 확정한다.
