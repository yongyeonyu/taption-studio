DEX_REVIEW_READY
역할: 서린
범위: current-run real-device quick basic inspection 01.00.19
읽은 파일: 
- [real-device-basic-validation.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/real-device-basic-validation.jsonl)
- [beta-device-test-analysis.json](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/beta-device-test-analysis.json)
- [nle-device-timeline-analysis.txt](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/nle-device-timeline-analysis.txt)
- [device-test-output-files.txt](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/device-test-output-files.txt)
결론: 
실기기 자동화 검사 `quick-ipad-basic-unlocked` 실행 분석 결과, 14개 어설션 중 2개 어설션 실패(Playback Progress Stall, Subtitle Editor Focus) 및 1개 워크플로우 실패를 확인했습니다.

findings:
1. **Playback Progress Stall (Step 06 Failure)**
   - 이벤트: `real_device_playback_progress_widgets`
   - 상태: `status: "failed"`
   - 현상: 재생 중(`ui_is_playing: true`)에도 현재 프레임과 재생 시간이 고정되어 전혀 갱신되지 않았습니다.
     - `sample_frames`: `"540@18.000,540@18.000,540@18.000,540@18.000,540@18.000,540@18.000"`
     - `subtitle_boundary_stall_probe`: `"frame_time_monotonic"`

2. **Subtitle Editor Focus Failure (Step 09 Failure)**
   - 이벤트: `real_device_edit_mode_subtitle_editor_focus`
   - 상태: `status: "failed"`
   - 현상: 자막 편집 모드 진입 시 기대 표면(`expected_surface: "subtitleEditor"`)을 포커싱하지 못하고 계속 타임라인 표면(`probe_surface: "timeline"`)에 머무르고 있었습니다.
     - `ui_edit_mode_probe_status`: `"failed"`
     - `ui_edit_mode_probe_surface`: `"timeline"`

3. **Codec Route Warning (Unsupported)**
   - 현상: H.264/AVC 소스 비디오에서 H.265/HEVC 출력(MP4)으로의 트랜스코딩 경로가 1차 릴리즈용 코덱 라우트로 등록되어 있지 않아 지원 불가 상태로 보고되었습니다.
     - `codec_route_reason`: `"No first-release codec route is registered for H.264 / AVC to H.265 / HEVC."`
     - 하드웨어 및 소프트웨어 HEVC/AV1 디코딩/인코딩 능력(capabilities)은 참(`true`)이지만 변환 라우트 자체가 누락되었습니다.

4. **성능 메트릭스 및 스냅샷**
   - **CPU Peak**: CPU p95 백분위는 `97.4%`로 높은 자원 점유 상태를 보였습니다. (평균 p50은 38.9%)
   - **FPS**: 디스플레이 렌더링 프레임 레이트는 `120.0 FPS`를 꾸준히 유지하였으며, 드롭된 비디오 프레임은 `0건`입니다.
   - **스냅샷 생성**: 6개의 스냅샷 PNG가 정상 생성되었습니다.
     - `beta-device-test-real_device_06_playback_progress.png`
     - `beta-device-test-real_device_09_edit_mode_subtitle_editor.png`

defer: (none)
덱스 확인 포인트:
- 재생 중 타임라인/플레이헤드 갱신 동기화 블록 검사
- `ContentViewModel` 및 자막 편집 텍스트 포커스(`expected_surface` 전환) 정책 디버깅
- `VideoCutBoundaryBackgroundDetector` 또는 AVC to HEVC 트랜스코딩 경로 지원을 위한 `SoftwareCodecReleaseGate` 구성 확인
