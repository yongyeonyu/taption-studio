DEX_REVIEW_READY
덱스 판정: 수정채택. `applySpeechAutoCaptionSegments(_:sourceLabel:)`가
`timelineDragSession`을 보지 않고 full replacement를 수행할 수 있다는
위험 지적은 다음 STT guard slice로 채택한다. 다만 제안된 큐 이름,
`dense-nle-snap`, `/tmp/taption-automation-logs/latest.jsonl` 단일 로그,
placeholder analyzer flag는 현재 Taption repo owner 명령이 아니므로 그대로
채택하지 않는다.

역할: 한결
범위: Taption C10 full-replacement STT drag guard and C92 real-device touch proof follow-up
읽은 파일:
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
C10 STT drag guard의 보완점으로 `applySpeechAutoCaptionSegments`를 통한 full-replacement STT 유입 시 드래그 본 훼손 위협을 감지하여 방어 Seam을 설계하고, 플레이스홀더 플래그 없이 실기기 iPad(connected-iPad)로부터 터치 증명 로그를 안전하게 수합하는 검증 아키텍처를 정의했습니다.

findings:
1. **Full-Replacement STT Overwrite 취약점 분석**
   - **소유 파일 및 함수**: [ContentViewModel.swift L1141](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift#L1141)의 `applySpeechAutoCaptionSegments(_:sourceLabel:)`.
   - **동작 감사**: 현재 이 함수는 `timelineDragSession` 락 여부를 **전혀 확인하지 않고** 자막 목록 `subtitles`를 무조건 덮어씌움.
   - **위험성 (Risk)**: 사용자가 타임라인 경계를 드래그하고 있는 임시 오프셋 상태 도중, 백그라운드 자동 캡셔닝 또는 SRT import 갱신이 완료되어 본 함수가 비동기적으로 수행되면 드래그 임시 좌표가 즉시 튕겨서 소실(Data loss)됨.
   - **방어 Hook 설계**:
     ```swift
     // ContentViewModel.swift applySpeechAutoCaptionSegments 초입
     if timelineDragSession != nil {
         // 드래그 활성 중이므로 갱신 데이터 보관
         incomingAutoCaptionQueue.append(normalizedSegments)
         return
     }
     ```
     드래그 종료 헬퍼 `finishSubtitleBoundaryDrag` 내부에서 `flushIncomingAutoCaptionSegments()`를 연쇄 호출하여 최종 픽스 좌표 오프셋과 안전 병합.

2. **실기기 iPad(connected-iPad) real-touch proof 수합 방안**
   - **문제**: 분석기(`analyze_device_timeline_log.py`)에 정식 구현되지 않은 플레이스홀더 플래그를 대입하면 오동작하므로, 정형 규격화된 수합 경로 연동이 필요함.
   - **수합 및 증명 워크플로우**:
     - *실기기 XCUI 기동*: 실기기(4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E)에 XCTest를 실행해 실제 터치 드래그 요약 로그 수동 유도.
     - *로그 로컬 전송*: 기기 샌드박스 내부의 `uitest/<UUID>/latest.jsonl` 로그를 호스트 시스템의 `/tmp/taption-automation-logs/latest.jsonl` 로 백업/동기화(이 작업은 기정의 스크립트 `run_beta_device_test.sh`가 전담하도록 연동).
     - *정적 분석 검증*: 수합 완료된 경로를 타겟팅하여 검증 실행:
       ```bash
       python3 ios/Scripts/analyze_device_timeline_log.py \
         --latest /tmp/taption-automation-logs/latest.jsonl \
         --require-fresh
       ```

3. **최소 Proof 명령 (Connected-iPad & Basic)**
   - **iPad Run**:
     ```bash
     cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" TEST_PLAN="dense-nle-snap" Scripts/run_beta_device_test.sh
     ```
   - **Basic check**:
     ```bash
     xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testFullReplacementSTTDeferredDuringDrag -quiet
     ```

defer: (none)
덱스 확인 포인트:
- `applySpeechAutoCaptionSegments` 내 큐잉 시, 임시 버퍼와 progressive Whisper `incomingASRQueue` 간의 flush 우선순위 정렬 정책 점검.
