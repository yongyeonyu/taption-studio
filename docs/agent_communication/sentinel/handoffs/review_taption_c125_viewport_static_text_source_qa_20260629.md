# DEX_REVIEW_READY
역할: 서린 (QA Specialist)
범위: C125 viewport static text source pruning QA
읽은 파일:
  - `/Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleFrameTrackView.swift`
  - `/Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
  - `/Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py`

## 결론
C125 viewport static text source pruning 최적화를 런타임 결함이나 사용자 UX 퇴행 없이 안전하게 안착시키기 위한 검증 게이트 및 QA 체크리스트 설계 완료. 01.00.15 playhead/widget width-desync 계약 준수 여부, 특수 상태 자막 보존 규칙, high-zoom text-visible proof 필수 검증 메트릭, 그리고 false confidence 위험 요인을 체계적으로 분석하여 기술하였습니다.

---

## 1. 01.00.15 Playhead/Widget Width-Desync 계약 준수 여부

C125 최적화(source pruning)로 인해 뷰포트 내 자막 블록 수 및 텍스트 레이아웃 정보(`c116StaticTextPrimitives`)가 동적으로 변화할 때, 상위 `TimelineViewportCanvas` 및 타임라인 오버레이에 얹혀 있는 위젯들의 너비 및 정렬이 어긋나지 않도록 엄격히 통제해야 합니다.

### [QA 검증 항목]
- **시간 위젯 최소 너비 보존**: `time widget applied width`가 최소 `108.0pt` 이상 유지되며, 측정된 텍스트 너비가 이를 초과하더라도 layoutPass desync가 없어야 합니다.
- **자막 프리뷰 위젯 최소 너비 보존**: `subtitle preview applied width`가 최소 `240.0pt` 이상 유지되는지 검증합니다.
- **Applied-below-Measured Violation = 0**: 위젯에 할당된 너비(applied width)가 실제 측정 너비(measured width)보다 작아져 텍스트가 잘리는 위반 사항이 발생하지 않아야 합니다.
- **Handle/Grip Line 동기화**: 재생 및 스크롤 중 playhead grip line과 handle line의 미세 desync(이격)가 `0.0px`로 완벽히 일치해야 합니다.
- **Scroll/Playback Transition Test**: 자막 세그먼트가 뷰포트 경계를 출입하면서 `c116StaticTextPrimitives` 개수가 변동될 때, playhead line의 X 위치가 튀거나 흔들리는 현상(hitch)이 없는지 확인해야 합니다.

---

## 2. 특수 상태 자막 데이터 및 뷰 상태의 보존 여부 (Exclusion Rules)

단순히 뷰포트 X 범위(`viewportLayerOriginX` ~ `viewportLayerOriginX + viewportLayerWidth`)에 닿지 않는다고 해서 무조건 source primitive 생성을 누락하면, 아래의 중요 자막 및 인터랙션 상태가 실시간으로 소실되는 Regression이 발생합니다.

### [QA 보존 대상 및 체크리스트]
- **Active Subtitle (현재 재생 자막)**: 재생헤드 하위에 있는 자막은 뷰포트 스크롤에 의해 경계에 걸치거나 일시적으로 벗어나더라도 텍스트 상태 및 active 하이라이트 처리가 보존되어야 합니다.
- **Selected Subtitle (선택된 자막)**: 사용자가 탭하여 활성화한 자막은 뷰포트 바깥으로 밀려나더라도 선택 상태(Selected State)를 잃어서는 안 됩니다.
- **Editing Subtitle (현재 편집 중인 자막)**: inline 편집(`context.editingSubtitleID`) 중인 자막은 뷰포트 바깥으로 스크롤되어 밀려나더라도 키보드 입력 포커스가 강제 해제되거나, 편집 중이던 임시 텍스트(unsaved changes)가 날아가지 않도록 source pruning 대상에서 명시적으로 제외되어야 합니다.
- **Dragged Subtitle (경계 드래그 및 이동 자막)**: boundary handle(Arrow, Diamond) 드래그 동작이 활성화된 자막은 뷰포트 바깥 영역까지 드래그 범위가 확장되더라도 드래그 인터랙션 및 프레임 프리뷰 상태가 정상 렌더링되어야 합니다.
- **Pinned Subtitle / Interaction Participant**: `pinnedSegmentIDs`에 할당된 드래그 보정 참여 자막, selection move 자막, long-press merge proposal 자막 등은 viewport 밖에 존재하더라도 visual transaction에 포함되므로 pruning에서 제외해야 합니다.

---

## 3. High-Zoom Text-Visible Proof 필수 검증 규칙

C125 최적화의 유효성을 실기기 테스트 및 자동화 분석 스크립트(`analyze_device_timeline_log.py`)에서 입증하기 위해, `timeline_render_packet_sample` 로그에 기록되어야 할 필수 측정 필드는 다음과 같습니다.

### [필수 메트릭 필드 정의]
1. `is_c125_viewport_static_text_source_pruning_active`: 최적화 기능의 활성화 여부 (Boolean)
2. `c125_static_text_resolved_source_count`: 최적화 필터링이 적용되기 전 원본 static block의 총 개수
3. `c125_static_text_drawn_source_count`: 뷰포트 및 예외 처리 필터링을 거친 후 실제 rasterize 및 surface 생성 대상이 된 source primitive의 개수
4. `c125_static_text_pruned_source_count`: 뷰포트 바깥 영역에 존재하여 필터링(Pruning) 처리된 source primitive의 개수
5. `c125_static_text_source_pruned_ratio`: `pruned_source_count` / `resolved_source_count` 비율 (0.0 ~ 1.0)
6. `c125_static_text_viewport_min_x` / `c125_static_text_viewport_max_x`: 소스 프루닝에 적용된 좌우 뷰포트 좌표 바운더리

### [검증 합격 조건 (Pass Gates)]
- **High-Zoom Text-Visible Scenario**: 줌 인 상태에서 재생 시, `c125_static_text_source_pruned_ratio`가 `0.50` 이상(자막 밀도에 따라 상이하나 뷰포트 바깥 자막이 절반 이상일 때) 정상 작동하며 렌더링 에러(`failures` = `[]`)여야 합니다.
- **CPU p95 Performance Gate**: 고배율 줌 상태에서 텍스트 노출 시, 기존 CPU p95 70ms 이상 나오던 지표가 **CPU p95 <= 65ms** 목표치 이내로 진입해야 합격으로 판정합니다.

---

## 4. False Confidence 위험 및 Regression 위험 요인 분석

자동화 툴의 무조건적인 빌드 성공이나 단순 static snapshot 통과에 의존할 때(False Confidence), 실제 사용자가 겪을 수 있는 잠재적 런타임 버그들은 다음과 같습니다.

### [Regression 위험 요인 및 QA 방어 전략]

1. **텍스트 경계면 잘림 현상 (Edge Clipping)**:
   - *위험*: 자막 블록의 좌측 또는 우측 끝이 뷰포트 경계에 정밀하게 일치할 때, 마진(Tolerance Margin) 없이 pruning을 가하면 글자의 일부분(예: 첫 글자나 마지막 글자)이 렌더링되지 못하고 시각적으로 뚝 끊겨 보일 수 있습니다.
   - *QA 방어*: static fill surface에서 사용하는 픽셀 스케일 보정 마진(`viewportSurfaceTolerance` 및 dx inset)이 source pruning 경계 검사식에도 동일하게 누적 적용되어 작동하는지 검증합니다.
2. **스크롤/재생 시 매 프레임 캐시 요동 (Cache Churn)**:
   - *위험*: 뷰포트가 실시간 스크롤될 때 경계 근처의 세그먼트들이 빈번하게 pruning과 복구를 반복하면서 `c116StaticTextPrimitives`의 해시 시그니처가 매 프레임마다 재생성될 수 있습니다. 이는 rasterCache/surfaceCache의 Miss 및 Rebuild 횟수를 폭발적으로 늘려 오히려 CPU/GPU 병목을 초래합니다.
   - *QA 방어*: 재생 중 스크롤 시 단순 실시간 뷰포트 대신, 이미 캐싱 윈도우로 잡혀 있는 **`retainedRenderWindow.frameRange`** 범위 내의 프레임 세그먼트들을 source pruning 기준선으로 사용해 캐시 리빌드를 예방하는지 검증합니다.
3. **제스처 레이어 누락 위험 (Gesture Hit-Test Missing)**:
   - *위험*: source stage에서 자막 세그먼트를 날려버리면, SwiftUI의 `c114HitTestOnlyBlockLayouts` (제스처용 투명 overlay)까지 함께 제거되어 뷰포트 가장자리에 걸쳐 있는 자막 블록의 드래그나 더블 탭 제스처가 무시되는 현상이 생깁니다.
   - *QA 방어*: 최적화의 범위는 오직 **`static text representation` (텍스트 rasterization 및 draw 레이어)**에 한정되어야 하며, 제스처 입력을 받아내는 인터랙션 및 hit-test logic은 source pruning의 영향을 받지 않고 100% 온전하게 유지되는지 교차 테스트합니다.
4. **Device Idiom 호환성 결함**:
   - *위험*: iPad portrait/landscape 레이아웃 전환 및 iPhone의 `usesAggressivePhoneSegmentSimplification` (88pt 이하 자막 텍스트 생략) 정책이 상호 작용할 때, 폰트 스케일 및 뷰포트 계산 불일치로 자막이 비정상적으로 숨겨진 채 나타나지 않을 수 있습니다.
   - *QA 방어*: iPad 가로/세로 전환 시, 그리고 iPhone 환경에서 동일한 줌/스크롤을 진행하며 자막이 강제 숨김 처리되지 않는지 기기별 UI 회귀 테스트를 병행해야 합니다.

---

## 덱스 확인 포인트 (Dex Review Points)

- [ ] **캐시 윈도우 정렬**: `c116StaticTextPrimitives` 생성 루프에서 `retainedRenderWindow.frameRange`를 기준으로 뷰포트 외곽 자막을 걸러내고 있는가?
- [ ] **인터랙션 자막 예외 필터**: `context.editingSubtitleID`, `renderedSelectedSubtitleID`, `c114InteractionCriticalSegmentIDs` 세트에 속한 자막들은 뷰포트 밖이라도 source pruning 과정에서 철저히 제외(보존)되고 있는가?
- [ ] **Hit-Test 분리**: `c114HitTestOnlyBlockLayouts`가 생성될 때 source pruning 필터가 오적용되지 않아, 경계면 자막 제스처 인식이 정상 작동하는가?
- [ ] **위젯 Desync 검증**: 고배율 줌 스크롤 중 playhead widget width desync violations 값이 `0`을 유지하는가?
- [ ] **성능 타겟 달성**: high-zoom text-visible 시나리오의 log analysis에서 CPU p95 지표가 `65ms` 이하로 내려오는가?
