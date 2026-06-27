DEX_REVIEW_READY
역할: 한결 (AV1 Core Architect)
범위: AV1 HEVC refactor seam only (UI 상태와 변환 엔진 분리를 위한 Seam 설계)
읽은 파일:
- [ContentViewModel+AV1Transcoding.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+AV1Transcoding.swift)

결론:
현재 `ContentViewModel+AV1Transcoding.swift` 파일은 `@Published` UI 상태 제어(`isAV1TranscodingInProgress`, `av1TranscodingProgress`, `statusMessage`)와 AVFoundation 기반의 무거운 순수 변환 엔진 로직(`performAV1HEVCExport`, `transcodeAV1ToHEVC`)이 강하게 결합되어 있습니다. 이를 독립된 모듈로 추출하기 위한 가장 안전한 Seam(경계선)은 **"진행률 클로저/AsyncStream을 입력받고 완료/실패 여부를 던지는 독립된 비동기 트랜스코더 서비스"**로 규정하는 것입니다.

findings:
1. **현재 Taption 소스 상의 UI 상태와 엔진 결합부**
   - 결합부 1: `confirmAV1Transcoding()` 함수 내부에서 `localDirectory`를 생성하고, `withAV1TranscodeSourceAsset`을 활용해 소스를 가져온 후, `self.transcodeAV1ToHEVC`를 비동기 호출합니다.
   - 결합부 2: `performAV1HEVCExport()`가 진행률 변화를 매 프레임 루프마다 `self.av1TranscodingProgress`에 직접 바인딩하여 갱신합니다.
   - 결합부 3: 실패/취소 콜백(`cancelAV1TranscodingActive()`, catch 블록)에서 `self.statusMessage` 및 `self.activeAV1TranscodeOutputURL = nil` 등 UI 바인딩 변수를 직접 변경합니다.

2. **UI 상태와 순수 변환 엔진 Seam (자르는 곳)**
   - `ContentViewModel`은 변환 엔진에 `AVAsset`과 `outputDirectory`를 전달하되, UI 상태를 넘겨주지 않습니다.
   - 대신, 엔진 인터페이스가 **비동기 스트림**(`AsyncThrowingStream<Double, Error>`) 또는 **진행률 업데이트 콜백**(`(Double) -> Void`)을 발행하게 하여, 뷰모델은 이 결과를 구독하여 안전하게 `@Published` 상태만 업데이트합니다.
   - 엔진은 UI 팝업 구조나 뷰모델의 수명주기를 알지 못하는 **순수 함수형/상태 비저장형 서비스**로 기능하게 격리합니다.

3. **새로운 Service / Boundary 후보 파일명**
   - [NEW] `AV1HEVCTranscoder.swift` (또는 `AV1HEVCTranscoderType.swift` 프로토콜): 독립 모듈의 Entry point가 될 순수 트랜스코더 서비스 구현체.
   - [NEW] `AV1HEVCTranscoderConfiguration.swift`: 트랜스코딩 화질 프리셋, FPS 스냅 가이드라인 및 네이밍 템플릿 정보 모델.
   - [MODIFY] `ContentViewModel+AV1Transcoding.swift`: UI 프롬프트 표시 및 `AV1HEVCTranscoder` 인스턴스 호출/상태 동기화용 얇은 래퍼로 축소.

4. **이동 우선순위 (Migration Priority)**
   - **우선순위 1**: `performAV1HEVCExport` 및 `transcodeAV1ToHEVC` 등 AVFoundation 세션과 Feasibility(합치기 등) 의존 유틸리티 코드들을 독립 구조체 `AV1HEVCTranscoder`로 이동. (UI 상태 변수 `@Published` 의존성 제거)
   - **우선순위 2**: `detectAV1Codec(in:)` 함수를 `AVAsset` extension이나 `AV1HEVCTranscoder` 내부 정적 메서드로 이전.
   - **우선순위 3**: `ContentViewModel+AV1Transcoding.swift` 내의 `confirmAV1Transcoding` 등 UI 핸들러를 1순위에서 정의한 `AV1HEVCTranscoder` 인스턴스를 주입받아 비동기 스트림을 관찰/소비하도록 리팩토링.

defer:
- DAV1D/VLC 등 C-API 기반의 백업 디코더 인터페이스를 트랜스코더 서비스 내부에 완전히 숨기는 디스패치 파이프라인 구현은 이번 설계 대상에서 제외합니다.

덱스 확인 포인트:
- **Mocking 용이성**: `AV1HEVCTranscoderType` 프로토콜을 정의함으로써, UI/E2E 테스트 시 실제 트랜스코딩 대신 가상 파일과 0~100% 진행률을 모사하는 Mock 객체 주입이 가능해져 기존의 false-confidence 위험 요소를 선제적으로 예방할 수 있게 됩니다.
