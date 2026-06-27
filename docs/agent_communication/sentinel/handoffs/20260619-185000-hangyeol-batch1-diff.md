DEX_REVIEW_READY
역할: 한결 (Systems Architect)
범위: Batch 1 implementation diff review (state ownership drift and rollback risks)
읽은 파일:
- ios/Taption/UX/Common/EditorUIMode.swift
- ios/Taption/UX/Common/EditorFrameLayout.swift
- ios/Taption/UX/Common/EditorFrameLayout+LandscapeEditing.swift
- ios/Taption/UI/Release/EditorCanvasView.swift
- ios/Taption/UI/Release/EditorCanvasView+LandscapeEditingFrames.swift
- ios/Taption/UI/Release/EditorCanvasView+Mode.swift
- ios/Taption/UI/Release/EditorCanvasView+Widgets.swift
- ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift
- ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift
- ios/Taption/UI/Release/VideoPlayerPanelView.swift
- ios/TaptionTests/UX/EditorFrameLayoutTests.swift

결론:
- 키보드 활성화 여부에 따른 이중 레이아웃 상태인 `activeEditorLayoutPreference`와 `activeLandscapeEditingVideoStartX` 간의 동기화 부재로 상태 드리프트(State Drift) 및 키보드 전환 시 레이아웃 snap/jump 현상이 존재합니다.
- 편집 모드 리사이즈 핀치 핸들(`LandscapeEditingVideoCornerHandleView`)의 터치 타겟이 96pt로 너무 커 터치패드 미세조정 제스처와 충돌하며, 절대 좌표 포지셔닝 및 부모의 clipped() 처리로 인해 팝업 경계 잘림 위험이 보고됩니다.
- 두 상태 간의 양방향 매핑 수식을 도입하여 즉시 동기화하고, 핸들의 터치 타겟을 44~64pt 수준으로 조정하는 완화책이 적극 필요합니다.

findings:
- **상태 동기화 부재 (State Drift)**: 일반 모드(`activeEditorLayoutPreference`)와 키보드 편집 모드(`activeLandscapeEditingVideoStartX`)가 서로 연동되지 않고 기본값(22) 또는 이전 캐시값으로 고정되어, 키보드 노출/Dismiss 시 화면 레이아웃이 급격히 Snap/Jump하는 UX 비일관성이 발생합니다.
- **제스처 간섭 (Gesture Interference)**: 비디오 플레이어 하단 왼쪽 모서리에 자리 잡은 96x96pt의 핸들 터치 영역이 타임라인 터치패드의 스크롤/미세조정 기능 및 비디오 플레이어 컨트롤 터치 범위와 오버랩되어 터치 불통 구간이 생길 가능성이 높습니다.
- **클리핑 위험 (View Clipping)**: 절대 좌표로 정렬된 슬롯들(`EditorFrameHostView`)에 일괄 적용된 `.clipped()` 속성으로 인해, 터치패드 영역의 자막 쪼개기/병합 팝업 레이어가 잘리는 오동작 리스크가 존재합니다.

defer:
- phonePortrait 및 phone editing 레이아웃에 대한 동적 스케일 확장성은 2단계 iPhone 마일스톤으로 이관합니다.

덱스 확인 포인트:
- [ ] 일반 모드 비율(`fraction`)과 편집 모드 좌표(`videoStartX`) 간의 bidirectional mapping 수식을 반영하여 상태 동기화를 단일화할 것인지 검토.
- [ ] `LandscapeEditingVideoCornerHandleView`의 터치 영역 크기(`96pt`)를 44pt ~ 64pt 수준으로 축소하여 터치 불통 영역을 줄일 것인지 확인.
- [ ] 슬롯 호스트의 `.clipped()` 속성에 대응하여 `TouchWidgetEditPopupLayer` 등의 팝업 렌더링 레이어를 루트 캔버스 레벨로 승격(ZStack 분리)할 것인지 결정.
