DEX_REVIEW_READY
역할: 한결 / 잼민이
범위: playback tail clipping + VAD project cache review only
읽은 파일:
- ios/Taption/UI/Release/TimelinePlayheadView.swift
- ios/Taption/UI/Release/TimelineViewportCanvas.swift
- ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift
- ios/Taption/Core/Common/Project/LocalAISSProjectStore.swift
- ios/Taption/Core/Common/Project/AISSProjectReader.swift
- ios/Taption/Core/Common/Project/AISSProjectFinalTrackSaver.swift
결론: 재생 중에만 발생하는 플레이헤드 꼬리 잘림 현상의 Phase Mismatch 원인을 진단하고, VAD 추출 결과의 영구 프로젝트 저장/복원 owner path 설계 및 Photos/File 혼합 프로젝트 시 VAD 캐시 무력화 위험 분석에 근거하여 순차 적용(HOLD 후 단계적 수용)을 제안함.
findings:
- **1) 재생 중 플레이헤드 꼬리 잘림 (Playback Tail Clipping) 원인 추정**
  - *현상*: 드래그/스크럽 시에는 꼬리 라인이 마스킹에 잘리지 않고 정상 표시되나, 재생 중(특히 followsPlaybackCentered가 참인 120Hz 보간 재생)에만 꼬리 라인의 하단부가 잘리는 현상 발생.
  - *구조적 원인*: `TimelineViewportCanvas`에서 디스플레이 틱마다 갱신되는 `playbackRenderClock` 기반의 `playheadContentX`는 즉각 이동하는 반면, 뷰포트 오프셋인 `contentOffsetX`는 뷰모델의 느린 프레임 업데이트 주기(15~30Hz)에 묶여 한 발 늦게 갱신되는 위상 지연(Phase Mismatch)이 발생함. 이로 인해 플레이헤드가 순간적으로 뷰포트 중앙에서 벗어나고, `.clipped()`가 걸린 영역의 좌우 경계 밖으로 꼬리 라인이 탈출하며 마스킹 필터링에 의해 잘림.
- **2) VAD 실행 결과 저장/복원 Owner Path 탐색**
  - *현상*: 현재 VAD 결과(`AudioSpeechRegionExtractionResult`)는 메모리 8-슬롯 캐시(`WaveformAsyncSpeechRegionMemoizer`)에만 보관되어 프로젝트 저장/로드 후 유실되며 매번 재추출(Re-extracting)을 유발함.
  - *저장/복원 Seam*:
    - *저장*: `LocalAISSProjectStore.swift` 내 `LocalAISSProjectSaveRequest` 및 `projectManifest` 함수에 VAD `speechRanges` 데이터를 전달받아 JSON `editor_state.workspace.speech_regions` 하위 필드로 직렬화하여 `.aissproj`에 영구 기록.
    - *복원*: `AISSProjectReader.swift` 내 `AISSProjectDocument` 및 `editorState`에 `speech_regions` 파싱 모델을 추가하고, 뷰모델의 `waveformSpeechRanges` 바인딩으로 주입.
- **3) 기존 `.aissproj` Compatibility (호환성) 위험**
  - iOS 앱 리더는 미등록 키에 대해 `optional` 처리로 이전 프로젝트 하위 호환성을 유지할 수 있으나, 데스크탑 AI Subtitle Studio Python 파서 측에서 validation 스키마 충돌 위험이 있으므로 `editor_state` 하위 workspace의 custom metadata 영역에만 이식할 필요가 있음.
- **4) Photos/File Mixed Project 회귀 위험**
  - *VAD 캐시 키 무효화*: `WaveformSpeechRegionAsyncLoader`는 파일 URL의 크기와 수정일을 기반으로 `cacheKey`를 생성하나, Photos Library 비디오는 `ph://` 주소로 유입되어 `fileSizeKey`와 `contentModificationDateKey` 조회가 실패해 VAD 캐시 매칭이 원천 무력화되어 매번 재추출(Re-extract)을 가동하는 위험 내포.
  - *Photos 비디오 해결책*: `ph://` 스키마 복원 시에는 PHAsset UUID + duration + sensitivity의 결합 고유 캐시 키 스키마를 사용하여, 파일 속성 조회 실패에 대응하도록 복원 우회로 필요.
defer:
- live 레코딩 VAD 실시간 저장 기법은 추후 roadmap으로 지연.
덱스 확인 포인트:
- `ph://` 리소스를 사용하는 Photos 비디오의 VAD 캐시 키 생성을 위해, `PHAsset` 고유 UUID와 미디어 로드 헤더의 duration, fps 등을 결합한 대체 고유 캐시 키(UUID + duration + settings) 스키마를 적용해야 캐시 복원 회귀를 차단할 수 있음.
- `accept/hold recommendation`: VAD project save/load 복원은 재생 히치 성능 패치보다 영향도가 크므로, 재생 히치 최적화 1단계 패치를 적용 및 `Animation Hitch` 검증 후 순차 머지(HOLD/Stepwise Accept)할 것을 적극 권장.
