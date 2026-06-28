DEX_REVIEW_READY
역할: 한결
범위: Taption connected-iPad same-launch STT touch proof feasibility
읽은 파일:
- [TaptionUITests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionUITests/TaptionUITests.swift)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
결론:
실기기 connected-iPad 환경에서 ASR 모델 예열(Prewarm)과 XCUI real-touch timeline 드래그를 병렬 실행(same-launch)하여 overlap gate를 완결 짓기 위한 feasibility 및 기기 편차/샌드박스 로그 수합 전략을 수립했습니다.

findings:
1. **실기기 Automation Run Report 수집 경로 제약 (Feasibility of Report Copy)**
   - **현상**: 실기기 connected-iPad 구동 시, host의 `/tmp` 에 직접 automation 로그 작성이 불가하여 앱 내부 sandbox `Documents/` 또는 `tmp/` 에 저장됨.
   - **대안**: 테스트가 종료되면 host Runner 측에서 `Scripts/pull_device_diagnostics.sh` 툴 등을 가동하여 sandbox 내부 `latest.jsonl` 수집 결과물을 host 측 `/tmp/taption-automation-logs/latest.jsonl` 에 강제 복사-대입시키는 sync Seam이 완결되어야 analyzer 가 작동할 수 있음.

2. **XCUI Driver Execution Speed (실기기 편차 리스크)**
   - **리스크**: 실기기에서는 launch latency 가 simulator 대비 길게는 5초 이상 길어질 수 있고, XCUI 드라이버의 UI tree search 연산 속도로 인해 `press` 시작 시점과 prewarm 모델 로드 시작 구간이 서로 빗나가는 리스크.
   - **대응 사양**:
     - 드래그 지속시간을 3.0초(`press(forDuration: 3.0)`)로 대폭 연장하여 시간 오버랩 마진(Margin)을 두껍게 형성.
     - `sleep` 과 같은 정적 대기 대신 `waitForExistence(timeout:)` 를 통해 UI 렌더링 검출 즉시 제스처 기동.

3. **최종 릴리즈 게이트 검증 방안 (Connected-iPad proof commands)**
   - **focused XCUI test 기동**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS,id=4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E' -only-testing:TaptionUITests/TaptionUITests/testSTTInstalledSmallPrewarmOverlapsRealTrackpadDrag -quiet
     ```
   - **디바이스 샌드박스 로그 강제 pull**:
     ```bash
     cd ios && Scripts/pull_device_diagnostics.sh --device-id "4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" --target /tmp/taption-automation-logs/latest.jsonl
     ```
   - **릴리즈 게이트 analyzer 통과**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh --require-stt-prewarm-touch-overlap
     ```

defer: (none)
덱스 확인 포인트:
- 실기기 prewarm 기동 시 백그라운드 스레드의 ASR 모델 로드 시간이 5초를 초과하여 기기 CPU 쓰로틀링을 일으킬 경우, 메인 GUI 반응 지연(max_latency_ms)의 역치 한도를 동적으로 상향 조정하는 adaptive gate 기능 점검.
