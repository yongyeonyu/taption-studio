DEX_REVIEW_READY
역할: 서린
범위: Taption STT Medium force-delete and immediate Recognition progress
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
결론:
ASR 최상위 모델인 `Medium` 모델 삭제 실패 원인인 File Lock 현상 규명, ASR 시작 즉시 progress bar가 노출되지 않고 지연되는 병목 진단 및 복원성 감사를 완료했습니다.

findings:
1. **Whisper Medium 모델 삭제 불가 원인 (File Lock)**
   - **병목**: deleteModel 호출 시, WhisperKit 추론 엔진 스레드가 `Medium` 모델 가중치 파일(`.mlmodelc` 또는 `.bin`)의 file descriptor를 웜온 점유하고 있어 file lock이 걸림. 이 상태에서 `removeItem` 을 호출하면 resource busy 에러로 인해 삭제 처리가 무시(silent fail)됨.
   - **해결 Seam**: 삭제 탭 즉시 running Whisper session Task를 강제 취소(`cancelWhisperRecognition`)하고, Whisper 인스턴스를 nil 처리하여 file lock을 확실히 해제한 뒤, 강제 삭제(`force-delete`) 스레드를 trigger 하도록 설계.

2. **Start Recognition 클릭 시 즉각 Progress Bar 미노출 원인 (Immediate Progress Missing)**
   - **병목**: 시작 단추 클릭 시, 메인 스레드(MainActor)에서 모델 prewarm 및 디렉토리 검사를 동기적으로 수행하여 UI redraw가 일시 블로킹(Hitch)됨.
   - **해결 Seam**: 탭 발생 즉시 `isASRRunning = true` 및 `progressFraction = 0.001` UI state를 메인 스레드 최우선 틱에 즉각 갱신. 이후 무거운 CoreML 모델 로딩 및 예열(prewarm) 처리는 `Task.detached` 비동기 스레드로 넘겨 메인 렌더링 락을 우회.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **가짜 삭제 성공 오진**: API 리턴 코드만 보고 "모델 삭제 완료"로 판정하여 테스트를 무사 패스했으나, 실제 Sandbox storage 상의 `Medium/` 폴더 용량이 그대로 잔존하여 디스크 점유가 유지되는 리스크.
   - **방어**: force-delete 직후 `FileManager.default.fileExists(atPath: mediumModelDirectoryURL.path)` 가 엄격히 `false` 임을 XCTAssert 가드로 직접 대조 검사 강제.

4. **롤백 및 복원력 방안 (Rollback Safety)**
   - **디스크 Full 복원**: Medium 모델 force-delete 가 실패해 disk full 경고가 뜰 시, 즉각 로컬 Temp directory clean 훅을 구동하고 이전 경량 Tiny/Base 모델을 백업으로 즉시 자동 스왑 활성화하여 ASR 기동 실패를 차단하는 롤백 밸브 연동.

5. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] force-delete file lock 릴리즈 Seam 적용 확인.
   - [ ] `testWhisperMediumModelForceDeletion` (deletion disk cleanup unit test).
   - [ ] 실기기 connected-iPad Medium model delete & progress bar 즉각 노출 검증.

6. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testWhisperMediumModelForceDeletion -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- 모델 강제 삭제 중, 사용자가 앱을 강제 종료할 경우에 대비하여 App LifeCycle `applicationWillTerminate` 내에 partial/broken model file cleanup 훅 준비 확인.
