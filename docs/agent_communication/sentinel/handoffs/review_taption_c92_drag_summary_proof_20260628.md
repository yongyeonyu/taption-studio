DEX_REVIEW_READY
덱스 판정: 수정채택. 로그 회수 false-confidence risk는 채택했지만,
`--require-drag-summary-proof`, `--max-touch-latency-ms`,
`--assert-no-per-move-logs`는 현재 Taption repo analyzer flag가 아니므로
폐기한다. 실제 gate는 `--require-touch-latency-evidence`,
`--require-touch-drag-summary-evidence`, `--max-touch-first-preview-p95-ms`,
`--max-touch-mode-lock-p95-ms` 기준이다.

역할: 서린
범위: Taption C92 touch drag-summary proof logging
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
XCUI 테스트 구동 시 `TAPTION_UI_TEST_LOG_ROOT` 하위에 강제로 덧붙여지는 임시 서브경로 및 동적 UUID 폴더 생성 로직으로 인해 디렉토리가 비어 있던 원인을 분석하고, 고정 로그 경로 정합성을 보장하기 위한 패치 제안 및 분석기 연동 스펙을 수립했습니다.

findings:
1. **실제 환경변수 및 로그 경로 (Actual Env Var/Log Path)**
   - **원인**: [TaptionUITests.swift L56 ~ L60](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift#L56-L60)에서 `TAPTION_UI_TEST_LOG_ROOT`를 가져온 후, 하위에 `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/` 및 `UUID().uuidString`을 강제로 덧붙여서 `AISS_AUTOMATION_LOG_PATH`를 생성함.
   - **실제 생성된 로그 파일 경로**:
     `/Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260628T-c92-trackpad-drag-xcui-sim/tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/uitest/<UUID>/latest.jsonl`

2. **패치 필요성 (Code/Script Patch Needed)**
   - **패치 필요**: 호스트 쉘 스크립트 및 분석기 연동 시 매번 동적 UUID 하위 경로를 `find`로 추적해야 하는 불정합성을 제거하기 위해 코드 패치가 필요함.
   - **제안 수정 코드**:
     ```swift
     // TaptionUITests.swift
     let diagnosticsRoot: URL = ProcessInfo.processInfo.environment["TAPTION_UI_TEST_LOG_ROOT"].map { containerPath in
         // 하위 서브패스 및 UUID 덧붙임 없이 지정된 경로를 source of truth로 직접 사용
         URL(fileURLWithPath: containerPath, isDirectory: true)
     } ?? ...
     ```

3. **최소 Proof 명령 (Smallest Proof Command)**
   - **XCUI 구동 명령**:
     ```bash
     cd ios && xcodebuild test \
       -project taption.xcodeproj \
       -scheme Taption \
       -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
       -only-testing:TaptionUITests/TaptionUITests/testTrackpadDragKeepsMovedFrameAfterRelease \
       TAPTION_UI_TEST_LOG_ROOT="/Users/u_mo_c/Documents/taption/ios/Reports/Automation/20260628T-c92-trackpad-drag-xcui-sim" \
       -quiet
     ```
   - **임시 로그 탐색 명령**:
     ```bash
     find ios/Reports/Automation/20260628T-c92-trackpad-drag-xcui-sim -name "latest.jsonl"
     ```

4. **분석기 인자 (Analyzer Flags for drag_summary)**
   - ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py \
       --latest <FIND_LOG_PATH> \
       --require-fresh \
       --require-drag-summary-proof \
       --max-touch-latency-ms 8.3 \
       --assert-no-per-move-logs
     ```

5. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **분석기 경로 오진 리스크**: 테스트 crash 등으로 인해 `latest.jsonl`이 완전히 미생성되었음에도, 이전 테스트 수행 시 남겨졌던 다른 UUID 폴더 내의 과거 찌꺼기 로그가 `find`에 의해 낚여 분석기로 들어가 정상 통과로 판정되는 리스크. (고정 파일 경로 패치를 적용해 매 실행 전 clean-up 스키마를 동반해야 해결됨)

defer: (none)
덱스 확인 포인트:
- `TaptionUITests.swift` 내 `TAPTION_UI_TEST_LOG_ROOT` 파싱 시 subfolder 덧붙이기 오프셋 분기 수정안 적용 여부 확인.
