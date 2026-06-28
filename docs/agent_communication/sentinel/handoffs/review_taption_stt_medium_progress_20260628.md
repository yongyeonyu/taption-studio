DEX_REVIEW_READY
역할: 서린
범위: Taption STT Medium force-delete and immediate Recognition progress
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [SharedEditorBottomMenuViews.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift)
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
Whisper Kit의 특수한 hugginface.co 서브폴더 구조로 인한 Medium 모델 삭제 실패 경로 규명 및 ASR 기동 시 prewarm의 동기 실행으로 인한 progress bar 렌더 지연 병목 진단을 완료했습니다.

findings:
1. **Whisper Medium 모델 삭제 실패 원인 (Exact Paths & Missed Aliases)**
   - **소유자 파일/함수**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift) 내 `performWhisperMenuModelDelete(modelID:)` 및 `whisperMenuModelDeleteCandidateURLs(for:recordedURL:fileManager:)`.
   - **경로 변형 원인**: WhisperKit SDK는 모델 가중치를 base URL 직하가 아닌, `huggingface.co/ArgmaxInc/whisper-kit-medium` 와 같은 서브디렉토리 깊이에 보관함.
   - **누락 요인**: 현재 `whisperMenuModelDeleteCandidateURLs` 가 base URL 하단의 direct children 만 스캔하고 있어, hugginface 서브디렉토리 내부에 잠겨 있는 `openai_whisper-medium` 폴더까지 재귀적으로 탐색해 removeItem 처리를 태우지 못하고 누락됨.

2. **Start Recognition 클릭 시 Progress Bar 지연 원인**
   - **소유자 파일/함수**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift) 내 `startWhisperRecognitionMenuAction()` 및 prewarm 호출부.
   - **지연 요인**: 시작 탭 이벤트 시 메인 액터(MainActor)에서 CoreML 모델 로딩 및 예열(prewarm) 처리를 동기 틱으로 대기하는 찰나, SwiftUI 렌더 루프가 블로킹(Hitch)되어 progress bar 변경 사항이 노출되지 못함.
   - **해결 Seam**: 탭 발생 즉시 `isASRRunning = true` 와 `progressFraction = 0.01` UI 상태를 갱신한 후, `await Task.yield()` 또는 `DispatchQueue.main.async` 로 1프레임 렌더 틱을 양보하고, 무거운 모델 로딩/예열 처리는 비동기 `Task.detached` 백그라운드 블록에서 개시하도록 설계.

3. **이 최적화/수정의 False-Confidence Risk (거짓 신뢰 리스크)**
   - **가짜 삭제 성공 오진**: API 리턴 코드만 보고 "모델 삭제 완료"로 판정하여 테스트를 무사 패스했으나, 실제 Sandbox storage 상의 `Medium/` 폴더 용량이 그대로 잔존하여 디스크 점유가 유지되는 리스크.
   - **방어**: force-delete 직후 `FileManager.default.fileExists(atPath: mediumModelDirectoryURL.path)` 가 엄격히 `false` 임을 XCTAssert 가드로 직접 대조 검사 강제.

4. **롤백 및 복원력 방안 (Rollback Safety)**
   - **디스크 Full 복원**: Medium 모델 force-delete 가 실패해 disk full 경고가 뜰 시, 즉각 로컬 Temp directory clean 훅을 구동하고 이전 경량 Tiny/Base 모델을 백업으로 즉시 자동 스왑 활성화하여 ASR 기동 실패를 차단하는 롤백 밸브 연동.

5. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `whisperMenuModelDeleteCandidateURLs` 내 huggingface 서브디렉토리 재귀 삭제 Seam 확인.
   - [ ] ASR 탭 즉시 `Task.yield()` 렌더 스레드 양보 Seam 확인.
   - [ ] `testWhisperMediumModelSubdirectoryDeletionParity` 통과.
   - [ ] 실기기 connected-iPad Medium model delete & progress bar 즉각 노출 검증.

6. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 모델 강제 삭제 중, 사용자가 앱을 강제 종료할 경우에 대비하여 App LifeCycle `applicationWillTerminate` 내에 partial/broken model file cleanup 훅 준비 확인.
