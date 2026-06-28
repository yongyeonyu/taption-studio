# DEX_REVIEW_READY

- **역할**: 유진 (editor workflow / interaction clarity)
- **범위**: portrait startup layout bug review only
- **읽은 파일**:
  - [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)
  - [EditorWidgetLayout.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Common/EditorWidgetLayout.swift)

---

## 결론 및 Findings
iPad portrait startup 시 가로 캔버스가 짓눌려 렌더링되는 레이아웃 버그에 대한 원인 및 테스트/수정 제안 분석 리포트입니다. (구현 없음)

1. **원인 후보 1 (잘못된 모드 판정)**: `EditorWidgetLayout.swift` 274라인 `mode(for:)`에서 width 700 미만만 `phonePortrait`로 판단하므로, 768x1024 규격의 iPad portrait 화면을 가로 모드(`.padLandscape`)로 강제 판정함.
2. **원인 후보 2 (세로 전용 레이아웃 로직 부재)**: iPad portrait에 대응하는 스택형 세로 레이아웃(예: `.padPortrait` 모드 및 `makePadPortraitLayout`)과 widget spec 계산식이 누락되어 가로 모드 쪼개기 레이아웃이 적용됨.
3. **가장 작은 Fix 포인트**: `EditorWidgetLayoutMode`에 `.padPortrait`를 추가하고, `mode(for:)`에서 `size.height > size.width`인 세로 화면 비율일 때 iPadOS(또는 크기)에 맞는 세로 레이아웃 스펙(`specs`)을 제공하도록 수정.
4. **가장 작은 Test 포인트**: `EditorWidgetLayoutTests.swift`에 `CGSize(width: 768, height: 1024)` 입력을 통한 유닛 테스트를 추가하고, 리턴 모드가 `.padLandscape`가 아닌 세로 스택 모드로 결정되는지 단언문으로 검증.
