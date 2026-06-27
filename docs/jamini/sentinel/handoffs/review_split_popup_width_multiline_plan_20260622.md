DEX_REVIEW_READY
역할: 유진
범위: split subtitle popup width + multiline preview review
읽은 파일:
- [TouchWidgetPopupViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TouchWidgetPopupViews.swift)
- [SubtitleTextSliceControlView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleTextSliceControlView.swift)
- [TimelineSubtitleSegmentVisuals.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/TimelineSubtitleSegmentVisuals.swift)

결론:
Split Subtitle 팝업에서 자막이 작고 잘리는 문제를 해결하기 위한 최소 패치 Seam을 도출했습니다. 팝업 배치 정책의 최대 너비를 가용 폭의 최대 80%로 유연하게 늘리고, 분할 컨트롤에 multiline(최대 3줄)을 지원할 수 있도록 컴포넌트를 매개변수화하는 방안을 제시합니다.

findings:
1. **Width Source (가로폭 확장 방안)**:
   - `TouchWidgetPopupPlacementPolicy`의 static 상수인 `maximumContentWidth`가 `420`으로 고정되어 자막이 좁게 잘렸습니다.
   - `TouchWidgetPopupPlacementPolicy`에 팝업 종류(`kind == "split"`) 등을 체크하는 분기나 플래그(`treatAsWide` 등)를 도입하여, `contentMaxSize`를 계산할 때 최대 가로폭을 `min(available.width * 0.8, 840)`과 같이 동적으로 계산하도록 변경하는 것이 가장 명확한 Seam입니다.
2. **줄 수 정책 (Multiline 텍스트 래핑)**:
   - `TimelineSubtitleSegmentTextContentView` 내부에서 `displayLines`를 `ForEach`로 돌며 개별 `Text`에 `.lineLimit(1)`을 강제하고 있어 multiline 렌더링이 막혔습니다.
   - `TimelineSubtitleSegmentTextContentView`에 `lineLimit: Int? = 1`을 외부에서 바인딩/주입받을 수 있도록 수정하고, `TimelineSubtitleSegmentStaticTileView`와 `SubtitleTextSliceControlView`를 통해 이 파라미터가 `3`(혹은 `nil`)으로 전파되도록 구성해야 합니다.
3. **레이아웃 리스크**:
   - **타일 높이 오버플로우 리스크**: 자막 텍스트가 2~3줄로 워드랩되면, 기존의 고정된 타일 세로 높이(`tileHeight = max(52, height - 12)`) 및 `SubtitleTextSliceControlView`의 `controlHeight = 104` 내에서 글자가 세로로 잘릴 수 있습니다. multiline 활성화 시 `controlHeight`를 `128`~`140` 수준으로 유동적으로 넓히거나 텍스트 폰트 사이즈를 동적으로 스케일 다운해야 합니다.
   - **1차원 드래그 매핑 불일치**: `SubtitleTextSliceControlView`는 좌우 드래그의 X 좌표 비례(`locationX / contentWidth`)를 글자 수 비율에 그대로 대입하여 분할 지점(cursor)을 찾습니다. 텍스트가 두 줄/세 줄로 래핑될 경우 사용자는 2차원 공간을 누르지만 실제 계산은 1차원 비율로 매핑되므로, 인덱스 오프셋 터치 매칭에 정밀도가 일치하지 않는 UX 혼선이 생길 수 있습니다. 따라서 드래그 슬라이더와 제스처는 가로 1차원으로 직관적이게 유지하되, 내부 텍스트는 보조적인 프리뷰 형태로 랩되도록 처리해야 안전합니다.

defer:
- 팝업 배치 변경으로 인한 iPad landscape/portrait 화면 전환 시의 프레임 재계산 정합성 검증.
- 텍스트 개행이 3줄 이상일 때, 하단 자막 분할 버튼(Confirm) 영역과의 레이아웃 중첩 가능성 확인.

덱스 확인 포인트:
- `TouchWidgetPopupPlacementPolicy`가 `Equatable`이므로 이 구조체의 속성 변경이 다른 팝업(merge, selection_action 등)의 레이아웃 동작 및 로깅 시스템(`layoutSignature`, `logLayout`)에 미칠 영향성 검증.
- 드래그 제스처 바의 cyan 라인과 multiline 텍스트의 분할 경계선 싱크 정밀도 확보 방안 검토.
