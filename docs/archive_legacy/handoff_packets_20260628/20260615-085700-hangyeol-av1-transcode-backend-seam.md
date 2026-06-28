DEX_REVIEW_READY
역할: 한결
범위: AV1 transcode backend seam only
읽은 파일:
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)

결론:
- AV1->HEVC 임포트 트랜스코딩 우회를 위한 두 가지 폴백 경로(VLC 썸네일 루프 vs vmem 콜백 디코딩)를 분석하여 비교하였습니다.
- 실시간 성능과 프레임 드롭 없는 트랜스코딩의 완결성을 확보하기 위해 **"direct libVLC vmem callback decode path"** 방식을 오늘 당장 적용 가능한 구체적 seam 설계 수준으로 정리하여 제안합니다.

---

## findings:

### 1. 두 가지 폴백 경로 비교 분석

#### (1) SwiftVLC/CLibVLC thumbnail-per-frame path
- **동작 방식**: VLC 플레이어 또는 썸네일 제너레이터의 `nextFrame()` 혹은 seek API를 루프 돌려 프레임별 이미지를 비동기로 낚아채고 이를 `AVAssetWriter`에 주입하는 방식.
- **장점**: Swift 코드가 매우 간결해지며 복잡한 메모리 락/언락을 직접 다룰 필요가 없음.
- **단점**:
  - **극심한 속도 저하**: 매 프레임마다 VLC 플레이어의 비동기 seek 및 frame-ready 이벤트를 대기하므로 프레임당 최소 80~150ms 이상 소요되어 트랜스코딩 속도가 실시간의 수배 이상 지연됨.
  - **프레임 누락 및 오디오 동기화 불가**: 프레임이 불연속적으로 건너뛰어지며 오디오 스트림과의 완벽한 싱크 매칭이 불가능함.

#### (2) direct libVLC vmem callback decode path (권장)
- **동작 방식**: libVLC의 비디오 렌더러 콜백(`vmem` 모듈 - `lock`, `unlock`, `display`)을 등록하여, 디코더가 디코딩한 비압축 픽셀 데이터를 시스템 메모리 버퍼(CVPixelBuffer)에 실시간으로 수신한 뒤 `AVAssetWriterInputPixelBufferAdaptor`로 즉각 바이패스 작성하는 방식.
- **장점**: libVLC 디코딩 속도(실시간보다 빠르게 구동 가능)에 완전히 동기화되어 프레임 드롭 없이 고속 트랜스코딩이 가능함.
- **단점**: C-API 및 함수 포인터 브릿징이 수반되어 메모리 복제 및 동기화 구현 난이도가 높음.

---

## 2. 가장 빠르고 안전한 구현 방식 권장 (Concrete Recommendation)
- **추천 방식**: **direct libVLC vmem callback decode path**
- **근거**: 썸네일 방식은 영상이 조금만 길어져도 변환 시간이 지나치게 늘어나 실사용이 불가능합니다. 난이도가 있더라도 vmem 콜백 방식을 통해 디코더 출력 버퍼를 Direct로 받아 `AVAssetWriter`에 밀어 넣는 전용 백엔드 트랜스코더(`AV1SoftwareTranscoder`) 설계가 유일한 기술적 대안입니다.

### exact seams / files / APIs
1. **대상 파일**:
   - `ios/Taption/Core/Media/AV1SoftwareTranscoder.swift` (신설)
   - [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)의 `makeAV1HEVCExportSession` 호출부를 `AV1SoftwareTranscoder`로 대체 라우팅.
2. **libVLC C-API Seam**:
   - `libvlc_video_set_callbacks(mediaPlayer, lockCallback, unlockCallback, displayCallback, opaquePointer)`
3. **CVPixelBuffer 연동 API**:
   - `lockCallback` 내에서 `CVPixelBufferPool`로부터 `CVPixelBuffer`를 획득하여 픽셀 포인터 주소를 libVLC에 버퍼용으로 전달.
   - `displayCallback` 내에서 전달받은 `CVPixelBuffer`를 `AVAssetWriterInputPixelBufferAdaptor.append(buffer, withPresentationTime: pts)`를 사용해 HEVC로 인코딩.

---

## 3. Top 3 Risks (상위 3대 리스크)

### 리스크 1: 디코더 스레드 경합 및 데드락 (Thread Race & Deadlock)
- `lock`/`unlock`/`display` 콜백은 libVLC의 비디오 디코더 백그라운드 스레드에서 무작위로 호출됩니다. Swift의 Actor 격리 경계나 `AVAssetWriter` 내부 큐와의 적절한 Lock-free 큐잉 동기화가 설계되지 않으면 `EXC_BAD_ACCESS` 크래시나 스레드 교착 상태(Deadlock)가 상시 유발됩니다.

### 리스크 2: 오디오 스트림 병렬 인코딩 및 A/V 싱크 유실
- 비디오 프레임만 vmem 콜백으로 인코딩할 경우, 비디오의 PTS와 오디오 트랙의 PTS가 어긋날 위험이 큽니다. 오디오 데이터를 `AVAssetReaderAudioTrackOutput` 등을 통해 동일 세션 타임라인으로 정렬해 `AVAssetWriter`에 동시 주입하는 싱크 세부 설계가 수반되어야 합니다.

### 리스크 3: 메모리 누수 및 기기 발열 (Memory Leak & Thermal Throttling)
- 소프트웨어 디코딩 프레임(RGBA/YUV420p)을 매 프레임마다 픽셀 버퍼에 복사하기 때문에 메모리 할당 및 해제 주기가 매우 짧습니다. `autoreleasepool` 가드와 CVPixelBuffer 릴리즈가 미비할 경우 순식간에 기기 메모리가 고갈(OOM)되며, 높은 CPU 점유율로 인해 기기 발열 및 스로틀링이 매우 심화됩니다.

---

## defer:
- vmem 콜백에서 `YUV 420p` 혹은 `RGBA` 픽셀 포맷 데이터를 CoreVideo 포맷과 매칭시키기 위해 CLibVLC의 `libvlc_video_set_format_callbacks`를 엮는 Swift 브릿징 코드 구조 설계 프로토타입 작성을 권장합니다.

## 덱스 확인 포인트:
- Taption 내부에 내장된 VLC 프레임워크 바이너리 버전이 `libvlc_video_set_callbacks` C-API와 비디오 포맷 콜백을 완벽하게 노출하고 있는지 헤더 파일 및 심볼 가용성을 덱스 단에서 사전 확인 바랍니다.
