DEX_REVIEW_READY
역할: 한결
범위: Taption C101 AV-only CPU probe proof path
읽은 파일:
- [run_beta_device_test.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_beta_device_test.sh)
- [analyze_device_timeline_log.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_device_timeline_log.py)
- [ContentViewModel+Playback.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+Playback.swift)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
connected-iPad 실기기 상에서 `TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE` 활성화를 증명하기 위한 좁고 안전한 Proof 경로 및 4대 False-Confidence 리스크 감사를 완료했습니다.

findings:
1. **가장 작고 안전한 Proof 경로 (Proposed Smallest Proof Path)**
   - **XCUI Test Env 주입**: 스크립트 수정 범위를 늘리지 않고, `TaptionUITests.swift` 내의 `launchAppWithLocalFixture` 함수 호출 시 `extraEnvironment: ["TAPTION_DEBUG_C100_AV_ONLY_CPU_PROBE": "1"]` 을 직접 전달하여 XCUI session 런타임에 로컬 프로브 활성화를 강제 연동하는 경로가 가장 안전함.

2. **프로브 활성화를 증명하는 현재 로그 필드 (Active Proof Fields)**
   - **`is_c100_av_only_cpu_probe_active: true`** (또는 기기 timeline 상의 `is_av_only_cpu_probe_enabled: true` ) : 프로브 인스트루멘테이션이 웜온 기동되었음을 입증하는 active boolean 필드.
   - 재생 중 틱 단위로 남는 레코드 내부의 **`probe_timestamp`** 및 **`cpu_usage_pct`** : 재생 웜온 시점에만 dynamic 로깅이 누수 없이 방출됨을 증명하는 지표.

3. **False-Confidence Risks (4대 findings)**
   - **Finding 1 (프로브 미기동 오진)**: Env path 누락으로 CPU 프로브가 활성화되지 않았음에도, 빈 0% 로그가 수합되어 "CPU p95 최적화 통과"로 오진하는 리스크. (방어: `is_c100_av_only_cpu_probe_active: true` 확인 가드 검증 필수)
   - **Finding 2 (재생 정지 중 왜곡)**: 재생이 멈춰 있는 대기 상태의 낮은 CPU 수치가 playback 통계에 편입되어 p95 평균치를 낮게 왜곡시키는 리스크. (방어: `isPlaying: true` 인 시퀀스 구간만 필터링하여 p95 통계 산출)
   - **Finding 3 (Device thermal throttling)**: iPad 기기 발열에 따른 백그라운드 iOS 클락 throttling으로 p95 CPU 수치가 편향 왜곡되는 현상.
   - **Finding 4 (Sandbox log sync failure)**: `collect_device_automation_log.sh` 실행 시 log sync 실패로 이전 세션의 오래된 `latest.jsonl`이 그대로 재활용되어 통과 처리되는 리스크 (execution UUID 매칭 검증 가드 연동).

4. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `TaptionUITests.swift` 내 AV-only CPU probe 환경변수 주입 확인.
   - [ ] 실기기 connected-iPad test run을 통해 `is_c100_av_only_cpu_probe_active: true` 확인.
   - [ ] `analyze_device_timeline_log.py` 에 의한 `playback_p95_cpu_usage_pct` (기준 max 94.9% 이하) 통과.

5. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit/XCUI test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- UI Test 기동 시 launch app parameters 중 extraEnvironment 가 system daemon dynamic launch variables에 씹히지 않는지 iOS 17 devicectl compatibility 확인.
