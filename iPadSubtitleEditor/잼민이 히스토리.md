# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

---

## 🔑 1. Premium 및 크로스 디바이스 게이팅 아키텍처 검증
- **검증 내용**: 
  - `ProductManager`, `MonetizationManager`, `FeatureAccessResolver`를 통합한 기능 가시성 제어 로직을 정밀 분석했습니다.
  - 상용 릴리즈(`.release`) 채널 모드에서는 1차 출시 제외 기능들(`lumaTools`, `customFontImport`, `voiceTools`, `finalCutProjectExport`, `videoWithSubtitlesExport`, `speakerSettings`)이 UI 및 기능에서 강제 비활성화(`.hidden`)되도록 제한되어 있음을 확인했습니다.
  - 내부 빌드(`.beta`) 채널 모드에서는 StoreKit의 결제 상태(무료/유료) 시뮬레이션에 따라 `.upsell` 및 `.enabled` 상태로 동적 전환됨을 확인했습니다.

---

## 🧪 2. 단위 테스트(Unit Test) 보강 및 통과
- **추가 파일**: [FeatureAccessResolverTests.swift](file:///Users/u_mo_c/Documents/ipad%20Subtitle%20Editor/iPadSubtitleEditor/iPadSubtitleEditorTests/Core/FeatureAccessResolverTests.swift)
- **테스트 시나리오**:
  1. `whenFeatureIsNotVisibleThenAccessStateIsHidden`: 릴리즈 채널에서 기본적으로 베타 피처 가시성이 배제되는지 검증 (통과)
  2. `whenFeatureIsVisibleAndAdsRemovedThenAccessStateIsEnabled`: 광고 제거 상품 결제 시 기능 활성화(`.enabled`) 상태로 전환되는지 검증 (통과)
  3. `whenFeatureIsVisibleAndAdsActiveThenAccessStateIsUpsell`: 결제 전 상태일 때 기능 접근 시 `.upsell` 상태로 전환되는지 검증 (통과)
  4. `snapshotCorrectlyBindsAllFeatures`: 전체 피처에 대한 일괄 스냅샷 매핑 일관성 검증 (통과)
- **수행 명령어**:
  ```bash
  xcodebuild test -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:iPadSubtitleEditorTests/FeatureAccessResolverTests
  ```
  - **결과**: `** TEST SUCCEEDED **` (4/4 테스트 통과)

---

## 🛠️ 3. iOS 앱 컴파일 빌드 검증
- **내용**: 패키지 의존성 결합 및 릴리즈 게이트 인터페이스가 올바르게 연동되는지 타깃 빌드를 검증했습니다.
- **수행 명령어**:
  ```bash
  xcodebuild -project iPadSubtitleEditor.xcodeproj -scheme iPadSubtitleEditor -destination 'generic/platform=iOS' build
  ```
  - **결과**: `** BUILD SUCCEEDED **`

---

## 📦 4. Git 작업 및 원격 브랜치 반영
- **내용**: 검증 완료된 코드 및 추가 테스트 코드를 스테이징한 후 커밋 및 푸시를 완료했습니다.
- **체크섬 (Commit Hash)**: `d834423c70e9f895ccd91ce2c857e1d5c678d984`
- **커밋 메시지**: `feat: verify premium cross-device gating and add FeatureAccessResolverTests`
- **대상 원격 브랜치**: `pr-upstream-upgrade`

---

## 📌 5. 개발 방향성 및 제약사항 추가 (2026-06-03)
- **아이폰(iPhone) 타깃 개발 보류**: 현재 단계에서 iPhone 대상 빌드/테스트 및 디바이스 검증은 임시 제외하고, iPad 타깃 개발 및 검증에 집중합니다.
- **빌드 모드 이원화 운영 방식**:
  - **정식 빌드 (Release Build)**: 베타 기능 및 유료 복합 피처를 감추고, 순수 무료 기능(또는 광고 제거 수준)만 정확히 활성화되도록 무료 컷라인을 엄격하게 제한합니다.
  - **내부 빌드 (Internal Test Build)**: 지금까지 개발된 모든 기능(유료/무료/베타)을 포함하며, 사용자가 직접 테스트할 수 있도록 설정 내부의 '관리자 설정(Internal Settings)' 팝업을 통해 피처 상태(Product Surface: Release / Beta) 및 결제 권한(Access Mode: Free / Paid)을 토글 및 시뮬레이션 가능하게 지원합니다.

---

## 📲 6. 빌드 배포 및 실기기 설치 기록 (2026-06-03)
- **대상 기기**: 소설가유모씨의 iPad (`4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`)
- **수행 작업**: `Scripts/install_connected_device.sh` 스크립트를 활용해 내부 테스트 빌드를 컴파일하고, 실기기 iPad에 설치 및 앱 프로세스 자동 실행을 완료했습니다.
- **결과**: `** BUILD SUCCEEDED **` 및 기기 설치/런칭 확인 완료.

---

## 🔍 7. 유료/무료 플레이헤드 UI 및 동작 분석 (2026-06-03)
- **UI 차이 (광고 배너 노출 여부)**:
  - 무료 모드에서는 상단에 `HomeBannerAdSurfaceView` 배너가 표시되며 `topReservedHeight` 오프셋이 적용됩니다.
  - 이에 따라 타임라인의 `waveformWidgetFrame`과 `subtitleSegmentsWidgetFrame` 높이가 제한되고 전체가 하단으로 이동합니다.
  - 결과적으로 플레이헤드 세로선(`TimelinePlayheadBridgeView`)의 렌더링 길이가 더 짧아지고 하향 배치되는 반면, 유료 모드에서는 광고가 제거되어 더 길고 온전한 레이아웃으로 표시됩니다.
- **동작 차이 (터치 조작 영역 축소)**:
  - `PlayheadInteractiveSliceOverlay`의 터치 영역 높이(`ovalHandleTouchHeight`)와 손잡이 위치(`gripRestingCenterY`)는 `waveformWidgetFrame.height`에 비례하여 계산됩니다.
  - 무료 모드에서는 광고 배너 공간만큼 타임라인 세로 폭이 좁아지므로 **플레이헤드 드래그 핸들의 터치 타깃 영역이 유료 모드보다 축소**됩니다. 이로 인해 플레이헤드 스크러빙 및 아래로 쓸어내리는 자르기(Slice) 제스처의 감도와 동작 반응점이 달라지는 물리적인 사용성 차이가 발생합니다.

---

## 🔍 8. 플레이헤드 빨콩 위치 이탈 원인 및 개선안 분석 (2026-06-03)
- **이탈 발생 원인**:
  - 타원 핸들(`TimelineViewportPlayheadView`)은 렌더링 시 고정 상수 `rulerHeight`(`46`) 및 뷰 높이를 기반으로 비선형 스케일(`waveformHandleVisibleHeightScale`: `0.81`)을 곱해 실제 렌더링 센터 Y를 독자 계산하여 화면에 그립니다.
  - 반면 빨콩(`gripRestingCenterY`)은 오버레이 좌표 계산 시 `TimelineWaveformPlayheadMetrics.resolvedSliceGripCenterY` 공식을 사용하여 `rulerHeight + rulerDividerHeight`(`47`) 기준의 선형 수식 및 고정 오프셋(`-4.0`)으로 좌표를 계산합니다.
  - 무료 모드에서 광고 배너 때문에 타임라인 높이가 축소되면, 타원 핸들은 렌더링 스케일링이 압축되지만 빨콩은 룰러 기준점 오차(46 vs 47)와 비선형 스케일이 배제된 선형 공식이 충돌하며 타원 핸들 영역 아래로 밀려나 삐져나오게 됩니다.
- **해결 및 개선안**:
  - 빨콩의 Y 좌표 계산식을 `TimelineWaveformPlayheadMetrics` 기반의 분리된 공식이 아닌, 실제 타원 핸들이 화면에 그려지는 렌더링 공식인 `rulerHeight + (canvasHeight - rulerHeight) / 2`와 완전히 일치(종속)시켜야 합니다.
  - 이를 통해 광고 유무 및 기기 크기 변화로 높이가 축소/확장되어도 빨콩이 언제나 타원 핸들 정중앙에 완벽하게 일치되도록 수정할 수 있습니다.




