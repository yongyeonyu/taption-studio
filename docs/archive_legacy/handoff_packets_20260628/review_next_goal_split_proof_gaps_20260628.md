DEX_REVIEW_READY
역할: 서린
범위: Taption next goal split: STT/NLE/touch proof gaps
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
결론:
STT 모델 다운로드, NLE 스냅 캐시, 터치 드래그 지연 검증에서 발견된 핵심 검증 격차(Proof Gaps)를 진단하고, 낡은 상태 전이로 인한 거짓 신뢰를 격파하기 위한 validation action item을 정의했습니다.

findings:
1. **STT (Speech-to-Text) 검증 격차 (Proof Gaps)**
   - **동적 URL 해제 누락**: 다운로드 정착 경로(`modelFolder`)와 러너의 하드코딩 예상 경로(`openai_whisper-small`) 간의 비동기성으로 인해 설치 완료 대기 루프가 10분간 stall(정체)에 빠지던 격차.
   - **프리웜 실패 격차**: 프리웜 실패 후 direct prepare Fallback이 실행되어도 `recognition_prepare_completed`가 `status=ok`로 로깅되므로, 순수 prewarm 성공 흐름을 가려내지 못하는 검증 우회 격차.
   - **영어(EN) 픽스처 격차**: EN 전용 픽스처와 Taption 코덱 인코더 검증이 지원되지 않아, 다국어 이외의 특정 언어 환경 가속 가이드를 온전히 실기기에서 assert하지 못하는 한계.

2. **NLE 타임라인 검증 격차 (Proof Gaps)**
   - **스냅 과도기 격차**: 비디오 프레스캔(`VideoCutBoundaryBackgroundDetector`) 완료 전 스냅 캐시가 비어 있는 cold state 상태에서 resizing 조작 시, grid snapping으로의 fallback 동작 및 1프레임 겹침 경계 처리에 대한 visual snap jump 검증 누락.
   - **SwiftUI Invalidations 격차**: 재생 스크러빙 중에 발생하는 SwiftUI publish 횟수가 real-device playback analyzer(`audit_nle_goal_completion.py`) 상으로 0에 수렴하는지 확인하는 것 외에, 120HzCadence와 스크러빙 동작 간의 분리도(Decoupling)에 대한 real-device latency 실측 부재.

3. **Touch 제스처 검증 격차 (Proof Gaps)**
   - **per-move 로깅 격차**: onChanged 터치 제스처 이동 발생 시마다 스팸성 로깅을 남기면서 I/O 병목 및 FPS 드롭(Hitch)이 유발되는 상황을 검출하는 룰이 analyzer에 정의되지 않은 격차.
   - **비정상 취소 누수 격차**: 터치 도중 cancel/passthrough 등으로 세션이 유실될 때, 이전 통계가 초기화되지 않고 다음 세션 요약 로그로 유입되는 Stale-log 오염에 대한 assert 누락.

defer: (none)
덱스 확인 포인트:
- `stt_installed_small_prewarm` stall 해결을 위해 `BetaDeviceTestRunner`가 `ContentViewModel.installedWhisperMenuModelURL`을 동적으로 가져오는 수정 패치의 즉각 적용.
- 드래그 감도 3배 제어 오버레이 구조와 `SnapCandidateCache` 사전 필터링 Seam 설계의 연동성 확인.
