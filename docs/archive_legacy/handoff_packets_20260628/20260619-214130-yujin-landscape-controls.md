DEX_REVIEW_READY
역할: 유진
범위: Landscape Controls Audit
읽은 파일:
- ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift
- ios/Taption/UI/Release/TimelineLandscapeEditingFrameControls.swift
- ios/Taption/UI/Release/VideoPlayerPanelView.swift
- ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift

결론:
가로 편집 모드에서 사용하는 L-shape 리사이즈 핸들이 SwiftUI 오프셋/클리핑 특징 때문에 거의 완전히 터치 불능 상태인 P0 심각 결함을 확인했습니다. 또한, 세로 볼륨 슬라이더가 콤팩트 가로 모드 시 하단 파일 정보 뷰와 겹치고 키보드 보존 터치 오버레이에 의해 터치가 막히는 P1 결함, 타임라인 줌 제어 버튼들이 HIG 권장 최소 기준(44pt)에 훨씬 못 미치는 14~24pt의 초소형 터치 영역을 가져 탭 실패율이 높은 P1 결함, 그리고 미사용 데드코드 레이아웃 핸들을 발견하여 수정 계획을 도출했습니다.

findings:
1. **[P0] L-shape 비디오 리사이즈 핸들 터치 영역 클리핑 & 비활성화**
   - **위치**: `EditorCanvasView+LandscapeEditingFrames.swift` (Lines 291-326, 155-175)
   - **상세**: `LShapeHandle`이 96x96 컨테이너 내에서 `.topTrailing` 배치 후 `(24, -24)` 오프셋 처리되면서, 실제 터치 타겟(96x96 프레임) 밖으로 거의 완전히 벗어났습니다. SwiftUI 구조상 부모 프레임을 벗어난 자식 뷰는 hit-test가 차단되므로 6x6 영역 외에는 터치가 전혀 불가능하고, 실제 동작하는 96x96 터치 타겟은 visual 비주얼 핸들 기준 왼쪽 아래 빈 공간에 치우쳐 있습니다.

2. **[P1] 볼륨 슬라이더와 비디오 정보 배너 겹침 및 터치 오버레이 간섭**
   - **위치**: `VideoPlayerPanelView.swift` (Lines 202-215, 240-252, 253-270)
   - **상세**: 세로 볼륨 슬라이더(높이 224pt, 우측 정렬)와 비디오 파일 정보 뷰가 동일 우측 라인에 배치되어 있어, 키보드가 뜬 압축 가로 모드에서 서로 겹칩니다. 또한, `VideoWidgetKeyboardPreservingTouchOverlay`가 최상단 overlay로 덮이면서 볼륨 슬라이더 영역의 터치를 차단하여 조작을 방해합니다.

3. **[P1] 타임라인 줌 제어 버튼들의 극소 터치 영역 (HIG 미달)**
   - **위치**: `TimelineLandscapeEditingFrameControls.swift` (Lines 104-134)
   - **상세**: 줌 버튼들의 크기가 컨테이너 크기에 따라 `14pt` ~ `24pt`로 계산되어 렌더링되는데, `SegmentToolButton` 내부 스타일이 이 tiny 크기 그대로 터치 영역을 지정하고 있어 탭 성공률이 매우 낮습니다.

4. **[P1] 미사용 데드코드 레이아웃 핸들**
   - **위치**: `EditorWidgetLayoutHandleView.swift` (Lines 92-147)
   - **상세**: `EditorLayoutEditingBottomLeftHandleView`가 파일 내에 정의되어 있으나 프로젝트 전체에서 참조/사용되지 않는 상태로 남아 있습니다.

defer:
- 없음.

덱스 확인 포인트:
- `LandscapeEditingVideoCornerHandleView`에서 오프셋 제거 또는 앵커 수정을 통해 비주얼 핸들과 96x96 터치 타겟이 완전히 일치하는지 확인하십시오.
- `VideoPlayerPanelView.swift`에서 `VideoWidgetKeyboardPreservingTouchOverlay`가 볼륨 슬라이더 터치를 가로채지 않도록 dismiss overlay처럼 제외 영역을 지정해 주시기 바랍니다.
