DEX_REVIEW_READY
역할: 한결
범위: Taption next implementation slice after STT proof
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [debug.md](file:///Users/u_mo_c/Documents/taption/docs/real_device_testing/debug.md)
결론:
STT 검증 완료 이후의 아키텍처 안정성을 지키며 목표에 실질적 전진을 이룰 수 있는 다음 1커밋 구현 slice 후보 2개(STT 프리웜 캐시 가드, NLE 스냅 후보 캐시)를 도출하고, 롤백 및 상태 소유권 보장 구조를 수립했습니다.

findings:
1. **후보 1: WhisperKit Prewarm Task Scheduler & Safe Cancellation Handler (STT 부문)**
   - **설명**: cold start 웜업(약 29.7초) 시점의 OOM 방지와 스레드 교착 해소를 위해, 프리웜 및 실행 생명주기를 외부에서 상태 소유(State Ownership)하는 스케줄러 패치.
   - **상태 소유권**: `ContentViewModel` 내부에 `prewarmState` (`idle`, `active`, `completed`, `failed`) 라이프사이클을 두어 뷰 레이어와 STT 엔진을 완전 분리.
   - **롤백 및 예외 보장**:
     - STT 실행 중 취소(`Cancel`) 신호나 배터리 30% 이하/써멀 임계값 수신 시, `Task.isCancelled`를 통해 진행 중인 ASR 추론 태스크를 강제 interrupt.
     - 전처리 중인 오디오 PCM 버퍼 메모리를 완전 해제(deallocate)하고, 에디터 내 기존 자막 세그먼트를 훼손 없이 보존(Rollback to original subtitles).

2. **후보 2: SnapCandidateCache & Snap Seam Pre-processor (NLE 부문)**
   - **설명**: 타임라인 자막 바운더리 드래그 시 반응성(감도)을 확보하고 비주얼 제스처 로직 꼬임을 방지하기 위한 스냅 후보 사전 연산 및 캐싱 레이어.
   - **상태 소유권**: `TimelineViewportState`나 `SubtitleBoundarySnapping` 핵심 파일을 수정하지 않고, 비디오 pre-scan 완료 콜백 시점에 snap 후보 프레임을 이진 탐색 트리 구조로 사전 연산하여 `SnapCandidateCache`가 단방향 독립 소유.
   - **롤백 및 예외 보장**:
     - 드래그 세션이 기동되는 터치 시점에 원본 프레임 경계(`originalFrameRange`)를 백업.
     - 드래그 취소, 스냅 실패, 또는 감도 임계값 이탈 시 백업된 `originalFrameRange`로 즉시 롤백하여 Undo/Redo 무결성 유지.

3. **작업 권장**:
   - 현재 실기기 basic/full 검증이 완료되어 안정화된 NLE 상태를 지키기 위해, **후보 2(SnapCandidateCache)**를 다음 1커밋 구현 슬라이스로 우선 추천합니다. 타임라인 핵심 제스처 파일의 수정을 원천 차단하면서 드래그 감도 및 스냅 로직의 성능 전진을 이룰 수 있기 때문입니다.

defer: (none)
덱스 확인 포인트:
- `SnapCandidateCache` 도입 시 스냅 임계값(snapping threshold) 이탈에 따른 롤백 트리거 연동성 검토.
- 프리웜 상태 머신에 따른 백그라운드 가비지 컬렉션(GC) 시점 확인.
