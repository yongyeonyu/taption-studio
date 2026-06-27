# DEX_REVIEW_READY

## 역할
서린 (QA / False confidence / Fixture truth)

## 범위
iPhone compatibility / compact UI regression audit

## 읽은 파일
- [docs/project_reference/COMPATIBLE_DEVICES.md](file:///Users/u_mo_c/Documents/taption/docs/project_reference/COMPATIBLE_DEVICES.md)
- [TaptionOrientationPolicy.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift)
- [SegmentTimelineBlockView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SegmentTimelineBlockView.swift)
- [SubtitleSegmentRenderWindow.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleSegmentRenderWindow.swift)
- [EditorCanvasView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/EditorCanvasView.swift)

## 결론
iPhone 지원(`iPhone support`) 및 Compact UI 대응 로드맵과 관련하여, iPad 전용(Universal 빌드 미승인 상태)으로 최적화된 현행 Taption 에디터 구조가 작은 화면(특히 iPhone Portrait)으로 전환될 때 유발할 수 있는 **UI 레이아웃 붕괴, 제스처 충돌 및 조작 불능, 메모리 압박에 따른 OOM(Jetsam) 크래시** 등의 회귀 위험을 Skeptical(회의적)인 관점에서 진단하고 분석했습니다.

---

## findings

### 1. Compact UI Layout Regression Risk (화면 오버플로우 및 레이아웃 깨짐)
* **키보드 업 시 가로/세로 높이 잠식 (Height Overflow)**:
  * `EditorCanvasView+Keyboard.swift`를 보면 자막 편집 진입 시 가상 소프트웨어 키보드가 구동됩니다. iPad에서는 화면 면적 대비 키보드 점유율이 낮아 타임라인과 비디오 플레이어가 노출되지만, iPhone Portrait 환경에서는 키보드가 화면 하단 50% 이상을 차지합니다.
  * 결과적으로, 상단의 비디오 플레이어 영역과 중앙의 타임라인 뷰가 키보드에 가려져 playhead 위치나 자막의 맥락을 전혀 볼 수 없는 화면 붕괴 상태(Viewport starvation)가 유발됩니다.
* **터치 영역 및 가이드 핸들 겹침**:
  * 타임라인 내부의 자막 블록(`SegmentTimelineBlockView`) 및 다이아몬드/에로우 드래그 핸들 크기는 고정 픽셀(dp) 위주로 조립되어 있습니다.
  * 화면 폭이 극도로 좁은 iPhone에서 여러 자막 블록들이 밀집할 경우, 좌우 리사이즈 에로우 핸들이 서로 겹쳐 원치 않는 블록이 터치되거나 아예 제스처가 씹히는 조작 감도 퇴행이 불가피합니다.

### 2. Interaction & Gesture Collision Risk (인터랙션 및 제스처 충돌)
* **손가락 가림 및 시각 가이드 유실**:
  * iPad에서는 화면이 넓어 자막 블록을 드래그하여 이동할 때 마그네틱 스냅 가이드선(빨간 점선)과 델타 값을 손가락 주변 여백으로 인지할 수 있습니다.
  * 하지만 iPhone 뷰포트에서는 손가락 하나가 자막 트랙 전체의 세로 폭과 자막 블록 자체를 거의 완전히 가려버리기 때문에, 사용자가 마그네틱 스냅이 걸리는 순간의 빨간 점선 피드백을 육안으로 확인하기 어렵습니다. (시각 피드백 기능이 실질적으로 무용지물화됨)
* **트랙패드 감도 제어 실패**:
  * `TimelineTrackpadView.swift` 및 `TimelineTrackpadGesturePolicy`의 드래그 감도가 iPad 가로 해상도 픽셀 단위의 이동량(offset)을 기준으로 조정되어 있어, 좁은 가로 폭을 지닌 iPhone 화면에서는 스크롤 한 번에 타임라인이 과도하게 스키밍되는 등 미세 단위 조작(Purple detail-drag sensitivity) 스펙 유지가 불가능합니다.

### 3. Memory & Performance Regression Risk (OOM / Jetsam)
* **메모리 한계와 pre-scan의 충돌**:
  * iPhone 일반 라인업(RAM 3~4GB 모델)은 iPad Pro(8~16GB)에 비해 가용 메모리가 매우 협소합니다.
  * 비디오 로딩 시 오디오 파형 Peaks 추출, NLE 렌더러의 컴포지션 버퍼 캐시, 그리고 컷 탐지 백그라운드 프리 스캔(`CutBoundaryDetectionService`)이 한꺼번에 스레드를 점유해 메모리를 올릴 경우 iOS 시스템 임계치를 초과하여 앱이 즉각 강제 종료(OOM)될 위험이 대단히 높습니다.
  * **DeviceResourceManager 예외 가드 누락**: 현재 `DeviceResourceManager`는 기기의 스레드와 버퍼 개수 등을 제한하고 있으나, iPhone 환경 전용의 초경량 메모리 절약 프로필(예: 파형 샘플링 강제 다운사이징, AVPlayer 비디오 캐시 메모리 릴리즈) 세그먼트가 물리적으로 준비되지 않은 상태입니다.

---

## 회귀 예방 및 QA 검증 체크리스트

### [ ] Compact UI 뷰포트 높이 마진 검증 (iPad Portrait vs iPhone)
* **검증 내용**: 키보드 노출 상태에서 편집 영역(`EditorCanvasView`)의 가용 높이가 최소 180dp 이상 확보되는지 확인.
* ** Skeptical Point**: `EditorCanvasView`에 가상 높이를 억지로 적용하면 Timeline Trackpad가 하단 세이프 에어리어 밖으로 튕겨나가 터치가 불가능해지는 사이드 이펙트 유무 추적.

### [ ] 자막 핸들 최소 터치 마진 보장
* **검증 내용**: Compact 화면에서 자막 블록 폭이 극소화(예: 0.1초 미만 갭 자막)될 때, 터치 좌표가 인접 다이아몬드 핸들과 겹침 없이 정확히 매핑되는지 검증.
* **Skeptical Point**: 블록 너비가 너무 작아 핸들 터치 핫스팟이 오버랩될 때 제스처가 무시되는 예외 처리 유무 확인.

### [ ] 저사양 기기 메모리 프로필 격리 검증 (RAM <= 4GB)
* **검증 내용**: RAM 4GB 이하 기기에서 UHD 비디오 로딩 후 고빈도 리사이즈 드래그 및 파형 줌인/아웃 반복 수행 시 Resident Memory(Dirty memory)가 180MB 이하로 유지되는지 확인.
* **Skeptical Point**: 백그라운드 컷 스캔과 파형 peak 처리가 중첩될 때 메모리 릭 증가 추이 추적.
