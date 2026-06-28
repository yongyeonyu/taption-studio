DEX_REVIEW_READY
역할: 한결
범위: Taption next implementation slice after STT proof
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [optimize.md](file:///Users/u_mo_c/Documents/taption/docs/nle_engine/optimize.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
결론:
STT 검증 성공 커밋 이후, 릴리즈의 안전성과 마이그레이션 전진을 동시에 달성할 수 있는 다음 1커밋 구현 slice 후보 2개(Prewarm Cancellation 스케줄러, SnapCandidateCache)에 대한 아키텍처적 정의 및 상세 검증 사양을 수립했습니다.

findings:
### [후보 1] WhisperKit Prewarm Task Scheduler & Safe Cancellation Handler (STT 부문)
- **설명**: cold start 웜업(약 29.7초) 제어 및 백그라운드 추론 취소 시 OOM 방지를 위한 아키텍처적 상태 격리 및 스케줄러.
- **Owner 파일**:
  - `ios/Taption/UI/Editor/ContentViewModel.swift` (STT 생명주기 및 뷰 모델 연동)
  - `ios/Taption/Core/Speech/SpeechRecognitionService.swift` (ASR/WhisperKit 구동 인터페이스)
- **최소 테스트**:
  - `SpeechRecognitionServiceTests`: prewarm 상태 머신의 이행(`idle -> active -> completed -> failed`) 검증 및 취소 신호 수신 시 Task Interrupt 상태 검증.
- **Connected iPad Proof**:
  - `run_whisper_progressive_device_proof.sh`를 기동하여 Whisper 진행 중 취소 시 메모리 Peak 수치(`memory_peak_mb` <= 800MB)가 즉각 안정화되는지와 기존 자막 세그먼트 보존 상태 증명.
- **False-Confidence Risk**:
  - Core ML/Neural Engine 스레드에 보낸 interrupt 신호가 실제 물리 하드웨어 가속 유닛 상에서 리소스 반환(deallocate)을 보장하는지 확인하지 않고, 스레드 wrapper의 cancel 성공 여부(`status=ok` 리턴)만 보고 정상 롤백되었다고 신뢰하는 리스크.

### [후보 2] SnapCandidateCache & Snap Seam Pre-processor (NLE 부문)
- **설명**: 타임라인/제스처 핵심 파일(No-touch files)을 침범하지 않고 컷 경계 스냅 감도 및 이진 탐색 반응성을 극대화하기 위한 외부 캐싱 Seam 아키텍처.
- **Owner 파일**:
  - `ios/Taption/UX/Editor/SubtitleBoundarySnapping.swift` (스냅 임계값 및 판단 논리)
  - `ios/Taption/Core/Media/VideoCutBoundaryBackgroundDetector.swift` (컷 데이터 추출 엔진)
- **최소 테스트**:
  - `SubtitleBoundarySnappingTests`: `SnapCandidateCache`에 무작위로 입력된 컷 프레임의 오름차순 정렬 유효성 및 이진 탐색 탐색 속도(`O(log N)`) 검증.
- **Connected iPad Proof**:
  - `run_real_device_validation.sh full`을 실행해 `real_device_subtitle_boundary_resize_snap` 어설션 통과 확인 및 드래그 스크러빙 중 캐시 리빌드 횟수(`cache_rebuild_event_count=0`) 입증.
- **False-Confidence Risk**:
  - 비디오 로딩 후 background pre-scan이 완료되지 않아 캐시가 비어 있는(Cold start) 과도기 상태나, 컷 추출 실패 시의 grid snap fallback 로직 예외 검증을 빠트리고, 캐시 데이터가 보장된 케이스의 통과 결과만 보고 드래그 반응성을 신뢰하는 리스크.

defer: (none)
덱스 확인 포인트:
- **추천 후보**: NLE 마이그레이션 안전 규칙에 정렬하기 위해 **후보 2(SnapCandidateCache)**를 다음 1커밋 슬라이스로 제안합니다. 타임라인 뷰포트/제스처 핵심 상태를 건드리지 않는 외부 Seam 패치이기 때문입니다.
