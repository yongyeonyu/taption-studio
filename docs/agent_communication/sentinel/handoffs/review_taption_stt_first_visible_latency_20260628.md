DEX_REVIEW_READY
역할: 한결
범위: Taption STT first-visible-draft latency reduction
읽은 파일:
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [ContentViewModel+WhisperProgressiveProof.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveProof.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
결론:
Whisper progressive STT 구동 시 첫 자막 초안이 출력되는 latency가 약 30초 대에 도달하는 병목의 원인이 `adaptiveLiveDraftWindowDuration` 성능 티어별 최소 윈도우 및 `firstStableWindowDuration` 크기가 너무 길게(30s ~ 60s) 고정되어 있기 때문임을 진단하고, 이를 10초 이하로 단축하기 위한 최소 구현/검증 슬라이스를 수립했습니다.

findings:
1. **병목 원인 분석 (First Visible Draft Latency Stride)**
   - **코드 분석**: [WhisperRecognitionSkeleton.swift L2323 ~ L2331](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift#L2323-L2331)의 `adaptiveLiveDraftWindowDuration`에서 high tier 디바이스의 최소 윈도우를 `30`초, medium `45`초, low `60`초로 넓게 정의하고 있음.
   - **원인**: 오디오 추론 시작 시 첫 윈도우 디코딩이 완결되기 전까지 오디오 스트림 누적 시간이 30초에 도달해야만 첫 snapshot 패킷이 방출되므로 `first_visible_draft_latency_sec` 가 무조건 30초 근방으로 높게 형성됨.

2. **최소 안전 구현 슬라이스 (Smallest Safe Code Slice)**
   - **상수 단축**: High tier 기준 `adaptiveLiveDraftWindowDuration` 기본 임계값을 10.0초 이하(예: 10.0)로 조정하고, `firstStableWindowDuration` 역시 5초 ~ 10초 내외로 단축하여 조기 방출(early draft release) 유도.
   - **무결성 유지**: 윈도우 Stride를 조이더라도, 한국어 자막 min duration 필터링 정책 및 드래그 락(`timelineDragSession` pending lock)으로 사용자 가공 좌표 훼손 방지 구조는 그대로 보존됨.

3. **분석기 플레이스홀더 오류 지적 & 패치 제안 (Invalid Placeholder Flags & Patch)**
   - **경고**: `--require-whisper-progressive-edit-protection` 등은 `analyze_device_timeline_log.py` 에 존재하지 않는 플레이스홀더 인자이므로 쉘 기동 시 unrecognized arguments 에러로 런타임 크래시를 유발함.
   - **분석기 게이트 패치 제안**:
     첫 자막 초안 출현 지연을 강제 검사하기 위해 `analyze_device_timeline_log.py` 에 `--max-first-visible-draft-latency-sec 15.0` 옵션을 공식 수립하고, 로그 내 `first_visible_draft_latency_sec` 가 이 임계치 이하임을 assert 하는 패치 동반 권장.

4. **최소 Proof 명령 (플레이스홀더 제외)**
   - **Unit Test (ASR window plan)**:
     ```bash
     cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' -only-testing:TaptionTests/WhisperRecognitionSkeletonTests -quiet
     ```
   - **Device Proof (iPad)**:
     `cd ios && DEVICE_ID="4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E" Scripts/run_whisper_progressive_device_proof.sh` 기동 후 아래 분석기 명령 실행:
     ```bash
     python3 ios/Scripts/analyze_device_timeline_log.py --latest /tmp/taption-automation-logs/latest.jsonl --require-fresh
     ```

defer: (none)
덱스 확인 포인트:
- window Stride 단축 시, ASR 추론 엔진의 중복 구간(Overlap stride) 디코딩 연산 오버헤드 증가분 및 CPU p95 metric 한도 초과 여부 확인.
