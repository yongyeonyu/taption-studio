DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: bottom menu popup/style review
읽은 파일:
- [ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift)
- [ios/Taption/UX/Release/BottomMenuPresentation.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/BottomMenuPresentation.swift)

결론:
하단 메뉴바의 **STT 네이티브 드롭다운 메뉴(Menu)를 자막/설정과 동일한 커스텀 팝업 오버레이 시트 스타일로 변환**하고, **STT 버튼 특유의 프로그레스바/배지 스타일을 기존 푸터 텍스트 단추들에 재사용(unify)하기 위한 디자인 설계 및 채택/보류(Adopt/Hold) 의견**을 수립했습니다.

findings:
1. **STT Native Menu -> 팝업 오버레이 시트 스타일 변환 설계**
   - **현황**: 현재 `STTRecognitionMenuButton` 은 SwiftUI의 컨텍스트 `Menu`를 사용하여 드롭다운 휠을 노출합니다. 이는 다른 하단 메뉴(스타일, 내보내기 등)가 클릭 시 에디터 상단에 커스텀 팝업 창을 띄우는 것과 비주얼적 일관성이 맞지 않고 이질감이 듭니다.
   - **대책**: `Menu` 구문을 걷어내고 일반 `Button`으로 교체하여, 클릭 시 뷰 모델의 `selectedMenuID == .stt` 토글 상태에 따라 에디터 중앙 또는 측면에 `STTRecognitionPopupView` 커스텀 오버레이를 노출시킵니다.
   - **Draft UI Mapping**:
     ```swift
     // SharedEditorBottomMenuViews.swift L288
     Button {
         selectedMenuID = (selectedMenuID == .stt) ? nil : .stt
     } label: {
         // 기존 STT label UI (VStack, ProgressView, Circle badge 등 유지)
     }
     ```

2. **STT 버튼 비주얼 스타일(Progress & Badge)의 기존 푸터 메뉴 재사용**
   - **현황**: STT 버튼은 다운로드/인식 진행율(`ProgressView`) 및 동작 배지(`Circle`)를 콤팩트하게 포함하고 있어 가독성이 우수합니다.
   - **재사용**: 이 설계를 일반화(Generalize)하여 `BottomMenuTextButton` 내부에 `progressFraction: Double?` 및 `showBadge: Bool` 프로퍼티를 추가 적용합니다.
     - **SRT/Luma 내보내기**: 내보내기 동작 중 해당 탭 하단에 진행바 노출.
     - **Voice 녹음 모드**: 스크립트 녹음 활성화 시 `Voice` 버튼 우측 상단에 빨간색 녹음 중 표시 배지 노출.

adopt_hold_suggestions:
- **Adopt (즉시 채택)**:
  - STT 버튼 클릭 시 native context menu 대신, 팝업 상태 바인딩을 토글하여 에디터 팝업 계층과 통일시키는 overlay sheet 렌더링 방식 도입.
  - `BottomMenuTextButton` 에 progress 및 status 배지 레이아웃을 삽입하여 기존 푸터 단추들의 상태 표시기(Status Indicator) 스타일 통합.
- **Hold (보류)**:
  - 팝업 오버레이 시트가 뜰 때 뒤편의 타임라인을 뿌얗게 처리하는 가우스 블러(Gaussian Blur) 모달 백드롭 연동은 렌더러 연산 부하 증가 방지를 위해 post-v1으로 보류합니다.

덱스 확인 포인트:
- **STT 팝업 레이아웃 형태**: 자막 인식 팝업이 뜰 때, 전체 화면의 3분의 1을 차지하는 슬라이드 시트(Bottom Sheet) 형태가 적합할지, 또는 중앙 플로팅 카드(Floating Card) 형태가 적합할지 레이아웃 정책 결정 필요.
