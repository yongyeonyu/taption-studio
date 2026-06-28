DEX_REVIEW_READY
역할: 유진 (editor workflow / interaction clarity)
범위: import and playback performance risk audit
읽은 파일:
- [ios/Taption/UI/Release/ContentViewModel+Import.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel%2BImport.swift)
- [ios/Taption/UI/Release/VideoPlayerPanelView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/VideoPlayerPanelView.swift)

결론:
파일 가져오기, 시스템 포토 앨범 로딩, 그리고 비디오 재생 엔진 초기 기동 파이프라인에서 발생 가능한 주요 성능 지연(UI freezing) 병목 요인을 진단하고, 이를 실증하기 위한 무구현 **Proof Plan(성능 검증 계획)**을 수립했습니다.

findings:
1. **가져오기 경로 병목 요인 분석**
   - **파일 열기**: 외부 iCloud Sandbox의 대용량 비디오 자산을 로컬 앱 컨테이너로 동기 복사(`FileManager.copyItem`)하는 과정이 메인 스레드 상에서 처리될 때 런타임 UI가 굳습니다. (Background QoS Task context 필수)
   - **앨범 열기**: `PHPickerViewController`를 통한 사진 라이브러리 접근 시, iCloud 원본 에셋 다운로드 지연 및 `requestAVAsset` 비동기 메타데이터 질의 루프가 progress indicator 없이 백그라운드에 갇히는 지연이 발생합니다.
   - **재생 시작**: `AVPlayerItem`이 `.readyToPlay` 상태에 진입하기 전에 타임라인이 비동기 `seek(to:)` 명령을 밀어넣어 AVPlayer가 `waitingToPlayAtSpecifiedRate` 상태로 대기하며 오디오 싱크가 튀게 됩니다.

2. **재생/가져오기 성능 실증 계획 (Proof Plan)**
   - **경로별 측정 기동 구간 (Signpost Instrumentation)**:
     - `import_file_io_duration` : Picker 선택 반환 시점 ~ Sandbox 복사 완료 및 URL Resolve 완료 시점
     - `photo_library_load_duration` : PHPicker 기동 시점 ~ AVAsset 준비 완료 콜백 시점
     - `playback_start_latency` : `play()` 호출 시점 ~ `timeControlStatus == .playing` 상태 전이 시점
   - **자동화 검증 환경 (Staged Automation Benchmarking)**:
     - 10MB(소형), 150MB(중형), 500MB(대형 H.264) 비디오 및 SRT 자막 쌍 Fixture를 디바이스 Documents/test 폴더에 선제 Staging합니다.
     - `Scripts/run_real_device_validation.sh` 를 기동하여 각 파일 크기별 가져오기-재생 시퀀스를 강제 실행하고, `automation-latest.jsonl` 로그의 경과 시간(`elapsed_sec`) 스탬프 차이를 획득하여 p95 지연 임계치(3.0초 이하) 통과 여부를 assert 입증합니다.

defer:
- 재생 시작 속도 단축을 위해 비디오 트랙 프레임을 사전 디코딩해 메모리 텍스처로 상주시키는 Pre-warm GPU Cache 시스템 개발은 post-v1으로 보류합니다.

덱스 확인 포인트:
- **로딩 Progress 시각 UI 도입 여부**: 파일/앨범 수입이 1.5초를 초과하여 blocking 상태로 흘러갈 경우, 텍스트 에디터 영역 상단에 모달 인디케이터(Progress Sheet)를 무조건 기동하도록 하는 UX 정책의 반영 시점 합의 필요.
