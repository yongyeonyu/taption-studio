DEX_REVIEW_READY
역할: 서린
범위: full-scheme simulator harness blocker
읽은 파일: [docs/quality_validation/test_result.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_result.md), [implementation_plan.md](file:///Users/u_mo_c/Documents/taption/implementation_plan.md), [docs/quality_validation/test_case.md](file:///Users/u_mo_c/Documents/taption/docs/quality_validation/test_case.md)
결론: ADOPT

findings:
- **시뮬레이터 설치/실행 워커 데드락**:
  - `simulator-11-inch-full-scheme-post-live-drag-p0-visual-20260624.log` 분석 결과, `xcodebuild`가 `_IDETestingFinalizeLogsOperation` 단계에서 무한 대기 상태로 진입하여 stuck이 발생했습니다.
  - 구체적으로 `_IDEInstalliPhoneSimulatorWorker` (앱 시뮬레이터 설치 워커) 및 `IDELaunchiPhoneSimulatorLauncher` (시뮬레이터 실행 워커)가 완료되지 못하고 unfinished 상태로 지연되며 데드락이 발생했음을 파악했습니다.
- **IDELaunchParametersSnapshot 경고 로그 폭주 원인**:
  - Scheme의 Test Action에서 Debugger가 꺼져 있을 때(No-Debugger 모드) `IDELaunchParametersSnapshot: no debugger version` 문구가 출력되는 것은 정상적인 Xcode 내부 작동입니다.
  - 그러나 시뮬레이터 설치/실행 워커가 데드락에 빠져 무한 재시도를 수행함에 따라, 15~25분 동안 매 10~20초 주기로 해당 경고 메시지가 끊임없이 로깅되는 현상이 동반되었습니다.
  - 이는 디바이스 디스크 잔여 용량 부족 및 DerivedData 누적으로 인해 CoreSimulator 서비스 데몬이 응답 불능에 빠졌을 때 복합적으로 가속화됩니다.

defer:
- **Concise Split-Validation Recommendations (분할 검증 추천안)**:
  1. **타겟 분할 검증 (Target-Level Split)**:
     - 단일 monolithic full-scheme xcodebuild 호출을 지양하고 Unit Tests와 UI Tests 타겟을 분리하여 순차적으로 수행합니다.
     - **Unit Tests (`TaptionTests`)**: 시뮬레이터 앱 설치 및 타겟 러너 실행 단계가 생략되므로 데드락 위협 없이 즉시 완료됩니다.
       `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests -quiet`
     - **UI Tests (`TaptionUITests`)**: 별도의 타겟 스모크 테스트로 분할 구동합니다.
       `xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionUITests -quiet`
  2. **Decoupled Build & Run (build-for-testing / test-without-building)**:
     - 컴파일 리소스 부하와 시뮬레이터 구동 간섭을 방지하기 위해 빌드와 테스트 실행 단계를 명확히 분리합니다.
       `xcodebuild build-for-testing -project taption.xcodeproj -scheme Taption -destination ...`
       `xcodebuild test-without-building -project taption.xcodeproj -scheme Taption -destination ... -only-testing:...`
  3. **코드 커버리지 비활성화 및 병렬성 제어**:
     - 결과물 저장 및 리포트 파싱 병목을 방지하기 위해 커버리지 수집을 명시적으로 비활성화합니다: `-enableCodeCoverage NO`
     - 시뮬레이터 인스턴스 중복 부팅에 의한 락을 예방하기 위해 병렬 처리를 강제 제안합니다: `-parallel-testing-enabled NO` 및 `-parallel-testing-worker-count 1` (또는 `-disable-concurrent-testing`)
  4. **시뮬레이터 서비스 환경 위생**:
     - 테스트 구동 전에 `xcrun simctl shutdown all && xcrun simctl erase all` 및 `rm -rf ~/Library/Developer/Xcode/DerivedData/*` 스크립트를 선행하여 CoreSimulator 캐시 및 stale process를 완전히 정리합니다.

덱스 확인 포인트:
- `xcodebuild -list` 결과 확인 후 `TaptionTests`와 `TaptionUITests` 타겟을 명시적으로 분리 구동하여 각각 정상 컴파일 및 통과(Pass)가 완료되는지 확인해야 합니다.
