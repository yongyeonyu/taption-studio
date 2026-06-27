DEX_REVIEW_READY
역할: 유진 (Editor Workflow / Interaction Clarity)
범위: Whisper subtitle-side menu UI
읽은 파일:
- [SubtitleEditorRowView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowView.swift)
- [SubtitleEditorRowComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowComponents.swift)
- [SubtitleEditorPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorPanelView.swift)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)

결론:
자막 편집 패널(`SubtitleEditorPanelView`) 내에 Whisper 음성인식 엔진 제어부(모델 선택/다운로드/삭제/인식 시작 및 중지)를 배치하기 위한 컴포넌트 구조적 소유권(Owner) 파일 후보와 사용자 경험(UX) 측면의 충돌/간섭 리스크를 정밀 분석했습니다.

findings:
### 1. UI 메뉴 배치 및 소유권 파일 후보 (Owner Candidates)
* **패널 헤더 영역 (Global Control Toolbar)**:
  - **대상 파일**: [SubtitleEditorPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorPanelView.swift)
  - **설계안**: 자막 스크롤 뷰(`ScrollView`)의 상단 `VStack` 내부 헤더 섹션에 콤팩트한 가로 툴바(`WhisperControlHeaderView`)를 신설.
  - **컴포넌트 구성**:
    - **Model Picker**: 3개 모델(`small`, `medium`, `large` Multilingual)을 선택할 수 있는 팝오버 메뉴.
    - **Action Button**: 모델 상태에 따라 유동적으로 표시 (`Download` / `Delete` / `Cancel Download`).
    - **Progress Bar**: 다운로드 중이거나 음성인식 진행 중일 때 트랜스코딩 바와 동일한 HSL tailored 컬러의 슬림형 프로그레스바 노출.
    - **STT Button**: 모델이 준비되면 `Start STT` 노출, 동작 시에는 `Stop STT`와 스피너 노출.
* **개별 자막 로우 영역 (Inline Trigger - Optional)**:
  - **대상 파일**: [SubtitleEditorRowView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowView.swift) 및 [SubtitleEditorRowComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowComponents.swift)
  - **설계안**: 개별 자막 셀 우측의 휴지통 아이콘(Delete) 인근 또는 Context Menu 형태로, 특정 자막 세그먼트 구간만 부분 STT를 재실행할 수 있는 `Re-run Whisper` 액션 도입.
* **뷰모델 상태 통합**:
  - **대상 파일**: [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift) 및 `ContentViewModel+WhisperProgressiveRecognition.swift`
  - **역할**: `WhisperRecognitionModelStore`와 연동하여 `@Published` 상태(`whisperDownloadProgress`, `isWhisperRunning`, `selectedWhisperModel`)를 뷰에 배포하고 비동기 액션을 수신.

### 2. 주요 사용자 경험(UX) 리스크 및 대응 전략 (UX Risks)
* **실시간 타이핑 입력을 방해하는 자막 갱신 충돌 (Text Focus Contention)**:
  - **리스크**: 사용자가 기존 자막을 수정(Text Editing)하는 도중에 백그라운드 Whisper STT가 프로그레시브하게 자막 리스트(`subtitles`)를 덮어쓰면 포커스가 풀리거나 텍스트 입력 유실이 발생할 수 있음.
  - **대응책**: 사용자가 텍스트 수정을 시작하면(`isTextFocused == true`인 행), 해당 세그먼트와 전후 3초 범위를 `whisperProgressiveProtectedRanges`에 즉시 추가하여 STT 엔진의 덮어쓰기 로직으로부터 격리 보호해야 함.
* **다운로드 크기 및 리소스 경고 부재 (Download Footprint & Cost)**:
  - **리스크**: Whisper 모델 파일(Small ~150MB, Medium ~500MB, Large ~1.5GB)은 용량이 매우 크며, 셀룰러 환경에서 무단 다운로드 시 요금폭탄 혹은 대기 지연 불만이 생김.
  - **대응책**: 다운로드 버튼 터치 시, 모델 용량 설명 및 셀룰러 네트워크 경고 팝업을 띄우고 사용자의 2차 명시적 확인 단계를 강제함.
* **화면 협소화 및 레이아웃 붕괴 (Vertical Real Estate on iPad/iPhone)**:
  - **리스크**: 자막 리스트 패널은 가로 폭이 제한적(특히 세로 모드 및 아이폰 레이아웃)이므로 메뉴 아이콘들이 많아질 경우 자막 입력 창 크기가 좁아져 시각적 가독성이 하락함.
  - **대응책**: STT가 구동되지 않을 때는 단순 아이콘 버튼 하나로 툴바를 숨기고(Collapsible), STT 시작 시에만 슬라이딩 애니메이션으로 제어반이 확장되는 콤팩트 UI 흐름 적용.
* **인식 중단 시의 부분 데이터 손실 불안감 (Cancel/Stop Feedback)**:
  - **리스크**: 대용량 파일 인식 도중 `Stop STT`를 누를 때, 지금까지 임시로 분석해 모은 자막 데이터를 유지할 것인지 전부 날릴 것인지에 대한 안내가 없으면 불안감이 생김.
  - **대응책**: 중지 팝업에서 `Keep Drafts`와 `Discard All` 버튼을 명확히 대치하여 사용자가 선택적으로 취소 복구를 할 수 있도록 제어권 부여.

defer:
### Defer / 보류 및 이관 제안
* **모델 개별 파일 오프라인 가져오기(Import Custom Model) 기능**:
  - 사용자 편의를 위해 임의의 Whisper CoreML 모델(.mlmodelc)을 외부 파일 앱을 통해 가져오는 것은 첫 릴리즈에서 제외하고, 아그맥스(`argmaxinc/whisperkit-coreml`) 사전 정의 프리셋 모델 다운로드로만 한정하여 관리 복잡도를 연기(Defer)함.

덱스 확인 포인트:
- [SubtitleEditorRowComponents.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SubtitleEditorRowComponents.swift#L157)의 `OutlineButton` 배치 규칙 상, 우측 버튼들이 늘어날 때 텍스트 뷰(`SubtitleMultilineTextInputView`)의 압착 현상이 생기지 않도록 고정 넓이 제한 조건을 명시적으로 잡아야 하는 점.
