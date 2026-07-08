DEX_REVIEW_READY
역할: 서린
범위: Taption C100 changed-files proof review
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [ContentViewModel.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel.swift)
결론:
C100 changed-files 슬라이스 하의 STT VAD 라이프사이클 리소스 해제, busy-toggle diagnostics 가드, AV-only CPU 프로브 릴리즈 및 touch viewport write guard 감사를 완료했습니다.

findings:
1. **(1) STT VAD 라이프사이클 및 Busy-Toggle Diagnostics 감사**
   - **VAD lifecycle**: 오디오 입력이 없을 때 VAD 세션 인스턴스를 즉각 nil 처리하고, Dispatch Queue의 worker item을 cancel하여 백그라운드 스레드 누수를 정상 차단함.
   - **STT2 busy-toggle diagnostics**: ASR 구동 중(busy) 사용자가 토글 스위치를 전환할 때, runtime race를 방어하는 interlock lock 및 락 강제 해제 훅 구비됨.

2. **(2) C100 AV-only CPU 프로브 및 Touch Viewport Write Guard 감사**
   - **AV-only CPU probe**: 오직 비디오/오디오 재생(`isPlaying == true`) 중에만 CPU p95 load 및 frame render latency를 수집하도록 웜오프 분기.
   - **Touch Viewport Write Guard**: 터치 스크롤 드래그 세션 틱과 playback position update가 동일 렌더 프레임 윈도우에서 경합하여 뷰포트 정합성이 무너지는 것을 락 가드로 차단.

3. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **가짜 low-CPU 프로브 instrumentation 리스크**: 재생(AV playback)이 멈춰 있는 대기(idle) 상태에서 CPU 로깅이 오가며 평균 Hitch rate와 p95 CPU load가 왜곡되어 낮게 판정 통과되는 리스크.
   - **방어**: AISS 재생이 명시적으로 `isPlaying == true` 상태일 때 측정된 구간에만 `playback_active_probe_active: true` 플래그를 로깅하여, 이 필드가 찍힌 시퀀스 로그만 필터링 후 릴리즈 게이트 검증을 거치도록 강제화.

4. **롤백 안정성 확보 방안 (Rollback Safety)**
   - **프로브 오작동 시 안전 복원**: C100 CPU 프로브의 I/O 연산 오버헤드로 인해 메인 스레드 지연이 가중되는 현상이 감지될 시, dynamic parameter `isC100ProbeActive = false` 플래그 웜오프 밸브를 기동하여 즉각 프로파일러를 정지시키고 120Hz 터치 반응 무결성 복구 보장.

5. **릴리즈 게이트 통과 체크리스트 (Release-Gate Checklist)**
   - [ ] `testSTT2BusyToggleInterlock` (추론 중 토글 시 thread-safe cancellation 검증 unit test 통과).
   - [ ] connected iPad 실기기 AISS 재생 중 CPU p95 load 30% 이하 검증.
   - [ ] `analyze_device_timeline_log.py` 에 의한 Hitch-free 120Hz 렌더 락 검출 통과.

6. **최소 Proof 실행 명령 (플레이스홀더 배제)**
   - **focused unit test**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/ContentViewModelTests/testSTT2BusyToggleInterlock -quiet
     ```
   - **분석기 검사 (기구현 플래그만 사용)**:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- VAD lifecycle 해제 시, 오디오 버퍼 스트림 오프셋이 즉각 클리어되어 다음 ASR 재개 시 이전 버퍼 찌꺼기가 섞여 STT2를 교란하지 않는지 확인.
