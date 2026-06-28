DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: Whisper progressive recognition core
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift)
- [ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift](file:///Users/u_mo_c/Documents/taption/ios/TaptionTests/Core/Speech/WhisperRecognitionSkeletonTests.swift)

결론:
현재 `WhisperRecognitionDraftTimelineController`와 관련 유닛 테스트는 `UUID` 기반 동등 연산으로 `user_edited` 행의 보호를 검증하고 있으나, 실제 실시간 및 progressive sliding window 런타임 환경에서는 **심각한 False-Confidence Risk(과신 위험)**를 가지고 있어 실제 시나리오에서 이 세 가지 핵심 정책이 과장 없이 완벽히 기능한다고 보기 어렵습니다.

특히 런타임에서 패킷 ID가 고정되지 않고 매번 새로 발급되는 구조이기 때문에, 시간 범위가 겹침에도 불구하고 사용자가 편집한 행이 덮어쓰여지거나 중복 삽입될 위험이 큽니다. 또한, finalized 세그먼트 생성 시 미확정 임시 인식 결과(.recognizing)가 필터링 없이 그대로 본체 자막으로 유출되는 설계적 결함이 관찰됩니다.

findings:
1. **UUID 일치 검사 기반의 User-Edited 보호 무력화 (False-Confidence)**
   - `WhisperRecognitionDraftTimelineController.applyDraftPacket(_:)`은 오직 `rows.firstIndex(where: { $0.id == packet.id })` 조건이 일치할 때만 `state != .userEdited` 여부를 확인해 오버라이트를 방어합니다.
   - 그러나 실제 런타임 패킷 생성을 담당하는 `WhisperKitRecognitionRuntime.swift` 108라인을 보면:
     ```swift
     RecognitionDraftSubtitlePacket(
         id: UUID(), // <-- 매번 새 UUID를 발급
         jobID: jobID,
         windowID: windowID,
         ...
     )
     ```
     결과적으로 동일한 구간의 오디오를 점진적/중첩하여 재인식할 때마다 매번 고유한 `UUID`를 가진 드래프트 패킷이 방출됩니다.
     이 경우 컨트롤러는 이를 완전히 다른 새로운 자막 행으로 판단하여 `rows.append(incoming)`을 실행하므로, 기존에 사용자가 편집하여 저장해둔 `userEdited` 상태의 행을 시간 범위 상으로 덮어쓰거나(Overlap), 타임라인 상에 중복된 겹침 행으로 나란히 삽입하는 심각한 정합성 붕괴를 초래합니다.
   - **해결 방안**: 단순 ID 비교 대신, **시간 구간(Time-Range) 기반의 오버랩 검사**가 수반되어야 합니다. 이미 `state == .userEdited`인 자막 행의 시간 영역 `[start, end]`와 겹치는 영역을 가진 임시 패킷은 수정을 차단하거나 스킵하는 논리가 보강되어야 합니다.

2. **Unstable/Recognizing 상태의 Finalized 세그먼트 유출**
   - 현재 `WhisperRecognitionDraftTimelineController.finalizedSegments(sourceLabel:)`는 상태 필터링 없이 단순히 비어있지 않은 모든 드래프트 행을 `SubtitleSegment`로 일괄 매핑하여 내보냅니다:
     ```swift
     func finalizedSegments(sourceLabel: String) -> [SubtitleSegment] {
         rows
             .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
             ...
     }
     ```
   - 이는 점진적 인식 중인 미확정 상태의 텍스트(`.recognizing`)조차 `finalizedSegments`로 변환되어 타임라인 본체 및 최종 자막 파일 내보내기 영역으로 조기 노출되는 취약점입니다.
   - **해결 방안**: 최종 자막 커밋 시점에는 상태가 `.stableDraft` 혹은 `.userEdited`인 항목들만 통과시키도록 필터 가드를 설정해야 합니다.

3. **시간대 누적에 따른 임시 드래프트 클린업(Eviction) 누락**
   - 실시간 또는 adaptive window 슬라이딩 인식 중에는 앞부분이 확정(`stable`)되고 뒷부분이 인식(`recognizing`)되는 과정이 계속 반복됩니다.
   - `applyDraftPacket`은 이미 존재하는 ID가 아닐 경우 조건 없이 `rows.append(incoming)`하기 때문에, 이전 윈도우에서 방출했던 임시 상태의 패킷들이 배열 안에 지워지지 않고 계속 누적되어 타임라인 뒷단에 가비지 텍스트를 남길 수 있습니다.
   - **해결 방안**: `applyStableRange` 호출 시 갱신되는 `generatedThrough` 임계점과 시간 윈도우 크기를 연동하여, 확정된 임계 구간 이전에 남아있는 미완료(`.recognizing`) 임시 행들을 명시적으로 drop/evict하는 가비지 컬렉션 정책이 구현되어야 합니다.

defer:
- VAD ensemble mode에서의 cross-check 알고리즘 및 겹침 점수 평가(STT1 vs STT2 Scoring)는 progressive core의 시간적 중복 제거 및 사용자 영역 방어가 완비된 이후에 온전한 검증이 가능하므로, 1단계 단일 모델 파이프라인 방어막이 완성될 때까지 연동을 유예합니다.

덱스 확인 포인트:
- **ID 할당 전략**: 윈도우 인스턴스 간 시간 정렬을 위해, 오디오 프레임 인덱스 또는 VAD 감지 영역을 기준으로 고정된 시간 앵커 기반의 ID(예: 시작/종료 시간의 해시 조합 등)를 사용할지, 아니면 시간 범위 교집합 비교 로직으로 오버라이트를 막을지 방향성 결정이 필요합니다.
- **실시간 렌더링과 최종 데이터 분리**: 에디터 뷰 타임라인 상에서 `.recognizing` 행들을 실시간 스트리밍 형태로 렌더링해주되, 이를 실제 편집 모델 데이터로 커밋하는 시점과의 격리 세부 스펙 정의가 수반되어야 합니다.
