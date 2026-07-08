DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: STT progressive publish latency audit
요청: read-only: iPad에서 Auto Caption 자막이 실시간으로 조금씩 안 나오고 한 번에 나오는 현상. ContentViewModel+WhisperProgressiveRecognition.swift, WhisperRecognitionSkeleton.swift, proof logs를 기준으로 first visible draft, window duration, batch publish/deferred snapshot 가능성을 검토해 false-confidence risk와 owner 함수만 docs/agent_communication/sentinel/handoffs/ 새 파일로 남겨줘. 구현/커밋/릴리즈는 하지 말 것.

결론:
iPad의 STT 자동 자막(Auto Caption) 런타임에서 자막이 실시간으로 흐르지 못하고 한 번에 뭉쳐서 업데이트되는 근본 원인은, 두 번째 윈도우(`index >= 1`)부터 강제 셋업되는 **디바이스 성능 티어별 오디오/디코더 배치 연산(batchesDraftSubtitlePublishes)**에 의한 연쇄 대기(Blocking) 때문인 것으로 규명되었습니다.

findings:
### 1. 첫 자막 노출 지연 (First Visible Draft Latency)
* **영향 함수**: `WhisperRecognitionProgressivePlanner.plan` (2266라인) 및 `firstStableWindowDuration` (2373라인)
* **원인**: 
  - 첫 윈도우의 가로폭은 `performanceProfile.firstStableWindowDuration`에 종속됩니다. 
  - 기기 티어가 `high`일 경우 2초로 짧으나, `medium` 티어나 low 티어 및 Balanced 프로파일 적용 기기에서는 **5초~8초**로 크게 할당됩니다.
  - 윈도우 폭이 길수록 오디오 추출(`extractor.extractAudio`) 및 첫 Whisper Forward Pass 디코딩 시간이 길어져, 첫 프리뷰 자막이 맺히는 최초 대기 시간이 늘어납니다.

### 2. 윈도우 크기 분할 정책 (Window Duration Limit)
* **영향 함수**: `WhisperRecognitionProgressivePlanner.effectiveWindowDuration` (2322라인) 및 `adaptiveLongFormWindowDuration` (2351라인)
* **원인**:
  - `adaptiveWindow` 전략 하에 비디오 길이가 180초를 초과하면, `high` 티어는 180초, `medium` 티어는 120초 단위로 윈도우가 쪼개집니다. 
  - 한 번에 연산하는 윈도우 덩어리(effectiveWindowDuration)가 2분~3분 단위로 크기 때문에, 해당 윈도우 전체에 대한 연산이 끝나야 비로소 자막 정보가 생성됩니다.

### 3. 배치 발행 및 지연 (Batch Publish & Deferred Snapshot)
* **영향 함수**: `WhisperKitRecognitionRuntime.progressiveBatchWindowCount` (429라인) 및 `applyWhisperProgressiveSnapshot` (29라인)
* **원인**:
  - 첫 윈도우(`index == 0`)가 완료된 직후, 두 번째 윈도우(`index >= 1`)부터 `batchesDraftSubtitlePublishes` 정책에 의해 배칭이 기동됩니다.
  - `high` 티어에서는 **최대 4개**, `medium` 티어에서는 **2개**의 윈도우가 한 배치 그룹으로 묶입니다.
  - 이 배칭 그룹에 속한 오디오 추출 루프와 `whisperKit.transcribeWithResults(audioPaths: ...)` 디코딩 연산이 **모두 완료될 때까지 메인 런타임 스트림이 blocking** 상태로 대기합니다.
  - 배치가 다 끝나야 한꺼번에 `continuation.yield`로 우르르 발행되기 때문에 화면에 일시적으로 뭉쳐서 나오는 현상이 나타납니다.
  - 아울러, 사용자가 타임라인 스크럽/드래그 조작을 조금이라도 행하는 순간 `timelineDragSession`이 활성화되어 스냅샷 업데이트가 강제 억제(`pendingWhisperProgressiveSnapshot`으로 defer)되어 렉 현상이 배가됩니다.

### 4. False-Confidence Risks (과잉 신뢰 위험)
* 처리 성능(Throughput) 향상을 위해 도입된 배칭을 단편적으로 차단하거나 배칭 크기를 1로 강제 제한할 경우 다음의 추가적인 QA 사이드 이펙트가 발생합니다.
  1. **Playback UI Hitching**: 자막 갱신 신호(`applyWhisperProgressiveSnapshot` 호출)가 지나치게 조밀한 주기로 들어오면서 메인 스레드의 SwiftUI View Redraw 오버헤드를 유발하여, 동영상 재생 중 화면 끊김(Hitch)이 유발됩니다.
  2. **Total Execution Performance Drop**: 배치 병렬 디코딩의 연산 효율을 타지 못해, STT 전체 자동 자막 추출 완수 소요 시간(Real-Time Factor)이 대폭 지연됩니다.
  3. **Visual Churn**: 미세한 단어 및 텍스트 갱신이 밀리초 단위로 자막 위젯에 무한 redraw되면서 화면 레이아웃이 미세하게 진동하거나 깜빡이는 피로도가 누출될 수 있습니다.

defer: (none)
덱스 확인 포인트:
- `batchesDraftSubtitlePublishes` 플래그는 유지하되, `progressiveBatchWindowCount`에서 `adaptiveWindow` 적용 시 무조건 2~4개로 묶는 것 대신, 첫 20초 구간만은 점진적으로 batch size를 증가시키는 **Warm-up 배칭 정책** 또는 **최대 연산 대기 타임아웃 가드**를 적용할 것을 추천합니다.
- **업데이트 파일**: [review_taption_stt_progressive_publish_20260630.md](file:///Users/u_mo_c/Documents/taption/docs/agent_communication/sentinel/handoffs/review_taption_stt_progressive_publish_20260630.md) (인덱스 반영 완료)
