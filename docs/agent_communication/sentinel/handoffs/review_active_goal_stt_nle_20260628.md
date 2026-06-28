DEX_REVIEW_READY
역할: 서린
범위: Taption active goal: STT prewarm, touch latency summary, NLE SnapCandidateCache next slice
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [debug.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/debug.md)
결론:
STT prewarm 캐시 적중률, 터치 드래그 로깅 스팸 및 NLE SnapCandidateCache 첫 커밋의 아키텍처적 유효성을 진단하여 거짓 신뢰 리스크를 방어하고, 권장/보류/필수 증거를 정의했습니다.

findings:
1. **`stt_installed_small_prewarm` 적중 증명 및 False-Confidence Risk**
   - **리스크**: 프리웜 스레드가 내부 실패하여 direct prepare로 자동 Fallback했음에도 에러를 가리고 `prepare_completed` 로그를 남기거나, 웜 프리웜(0.3초)과 콜드 프리웜(5초)의 실행 시간 임계값 assert가 누락되어 있을 때 실제 기동 성능 지연을 통과로 오인하는 거짓 신뢰.
   - **필수 증거**: `whisper_menu_model_recognition_prepare_completed` 레코드 내 `recognition_prepare_cache_hit == true`, `recognition_prepare_source == "prewarm_task"` 매칭 증명 및 `prepare_latency_ms <= 500ms` 실측치 수합.
   - **권장**: prewarm 태스크의 물리적 준비 시간을 0.5초 이하로 강제하는 시간적 어설션 추가.

2. **`input_touch_trackpad_drag_summary` 로깅 스팸 및 False-Confidence Risk**
   - **리스크**: 드래그 터치 이동(`onChanged` 콜백) 발생 시마다 매 프레임 로깅을 남기는 `per-move spam`이 있을 경우, I/O 및 로깅 직렬화 오버헤드로 인해 실기기 CPU Peak가 `97.4%`까지 튀어 렌더러 지터/Hitch를 유발하는 리스크.
   - **필수 증거**: `automation-latest.jsonl` 내 `touch_move_count` 대비 `input_touch_trackpad_drag_summary` 건수가 1:1이 아닌, 터치 세션 종료(`onEnded`) 시 1회만 합산하여 발행되는 아키텍처적 요약 로그(예: `total_drag_distance`, `drag_duration_ms`, `average_latency_ms`) 증명.
   - **보류**: 마우스 휠이나 멀티터치 제스처에 대한 개별 틱 로깅.

3. **`SnapCandidateCache` 첫 커밋의 UI/UX 계약 훼손 리스크**
   - **리스크**: 캐시를 통해 스냅 계산은 빠르게 수행되지만, 스냅 안착 순간(snap jump)의 비주얼 점프 제어 실패나 빨간 점선 가이드라인 렌더링 갱신 시점이 어긋나 화면 끊김(UI Jitter)이 발생했음에도 로직 통과만으로 UI 무결성을 신뢰하는 리스크.
   - **필수 증거**: `real_device_subtitle_boundary_resize_snap` 어설션의 완벽 통과 여부 및 실기기 `device-test-output/` 내 `move_guide` 및 `resize_dashed_preview` 이미지 픽셀 매칭 증명.
   - **보류**: 프레임 단위 미세 지터를 숨기기 위한 시뮬레이터 기반 snapshot validation.

defer:
- VAD/STT2 ensemble parallel scheduling 검증은 single engine 웜업 가드가 다져진 후로 보류.

덱스 확인 포인트:
- `TimelineTrackpadGesturePolicy` 내에 per-move 로깅이 원천 차단되고 `onEnded` 요약만 찍히는지 코드 검토.
- `SnapCandidateCache` 오름차순 이진 탐색 로직의 dynamic update timing 검토.
