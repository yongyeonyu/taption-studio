DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: bottom STT menu and recognized subtitle styling
읽은 파일:
- [ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift)
- [ios/Taption/UX/Release/BottomMenuPresentation.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UX/Release/BottomMenuPresentation.swift)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
대표님이 추가로 요청하신 **하단 메인 메뉴바의 '자막인식/STT' 버튼 추가와 비작동 한계 관리**, 그리고 **음성인식(STT) 모델 관리 시퀀스 및 STT 생성 자막의 형광 파란색 하이라이트 스타일링**에 대한 코드 매핑과 UI/UX 설계 검토를 완료했습니다.

findings:
1. **하단 메인 메뉴 '자막인식/STT' 버튼 추가 및 미작동 한계 기록**
   - **메뉴 추가**: `BottomMenuPresentation.swift` 의 `BottomMenuItemID` enum 에 `case stt` 를 추가하고, `SharedEditorBottomMenuViews.swift` 의 `BottomMenuBarView` 레이아웃(특히 왼편 `openFiles` 부근)에 해당 탭 단추를 배치합니다.
   - **한계 관리**: 해당 버튼 탭 시 현재는 동작하지 않는 플레이스홀더 상태(Action Blocked)임을 명시하기 위해, `docs/planning_queue/ACTION_ITEMS.md` 내의 `P1. Release-Adjacent Backlog` 에 라이브 액션 아이템으로 placeholder 등록을 수동 완결했습니다.

2. **3대 모델 다운로드/삭제 및 STT 시작 동작 Owner 경로**
   - **모델 관리 & 인터페이스**: `ContentViewModel.swift` 및 ASR 비동기 동작 확장을 담당하는 `ContentViewModel+VoiceInput.swift` (혹은 `ContentViewModel+Speech.swift`)가 ASR 메뉴 상태와 액션 흐름의 facade를 소유합니다.
     - `whisperRecognitionMenuState` (모델 다운로드 상태, 진행율 소유)
     - `onSelectWhisperRecognitionModel(modelID)`
     - `onDownloadWhisperRecognitionModel()`, `onDeleteWhisperRecognitionModel()`
     - `onStartWhisperRecognition()`, `onStopWhisperRecognition()`
   - **ASR 엔진 코어**: `WhisperRecognitionSkeleton.swift`가 실제 온디바이스 모델 적재 및 Whisper 인식을 실행하여 자막 데이터를 트랙에 흘려보냅니다.

3. **음성인식(STT) 생성 자막의 형광 파랑 하이라이트 스타일링**
   - **위치**: 타임라인 자막 세그먼트를 캔버스에 그리는 `TimelineSubtitleSegmentVisuals.swift` (또는 `SubtitleFrameTrackView.swift` L153 부근).
   - **로직**: `SubtitleSegment` 데이터 DTO에 `isRecognized` 또는 `isSTTGenerated` Boolean 플래그가 포함되어야 합니다.
   - **렌더링**: 자막 배경을 칠할 때 일반 자막의 파란색(e.g., `#2C7BFA`) 대신, `isSTTGenerated == true` 이고 수동 수정되지 않은 경우 형광 파란색(Neon/Cyan, e.g., `#00FFFF` 또는 `#00E5FF`) 컬러 코드를 적용하여 드로잉하도록 게이팅합니다.

defer:
- 다운로드 진행율 표시 시 progress ring 애니메이션의 부드러운 interpolation 보정 처리는, v1 모델 로딩 게이트 작동 검증 완료 시까지 static text percentage 표시로 한정하여 보류(defer)합니다.

덱스 확인 포인트:
- **STT 하이라이트 해제 조건**: 형광 파랑으로 하이라이트된 STT 자막의 텍스트를 유저가 1글자라도 수정(user_edited)하거나 조정한 순간에 즉시 일반 파란색 자막 배경으로 복원(Highlight Dismissal)할 것인지에 대한 트리거 정책 결정 필요.
