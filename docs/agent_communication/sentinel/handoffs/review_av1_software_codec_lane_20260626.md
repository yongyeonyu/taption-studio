# DEX_REVIEW_READY

## 역할
한결 (Architecture / Rollback / State ownership)

## 범위
optimize.md 5 AV1 software codec lane

## 읽은 파일
- [optimize.md](file:///Users/u_mo_c/Documents/taption/optimize.md)
- [docs/planning_queue/ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [AV1HEVCTranscodingService.swift](file:///Users/u_mo_c/ios/Taption/Core/Release/Media/AV1HEVCTranscodingService.swift)
- [AV1VLCVideoOnlyHEVCTranscoder.swift](file:///Users/u_mo_c/ios/Taption/Core/Release/Media/AV1VLCVideoOnlyHEVCTranscoder.swift)

## 결론
AV1 -> HEVC 호환 경로에서 소프트웨어 코덱 및 libVLC 폴백 차선(Software Codec Lane)의 현행 구현 구조를 진단했습니다. 유연한 라우팅 테이블 구조의 부재, 실기기(Real-device) 자원 경합 및 메모리 Leak 검증 격차, 라이선스/용량/앱스토어 심사 리스크가 존재하는 부분을 분석하여 구체적인 **위험/증거 체크리스트**로 격리했습니다.

---

## findings

### 1. 현행 라우트 테이블 구조 진단
* **구조적 한계**:
  * 현재 `AV1HEVCTranscodingService.swift`는 명시적인 Route Table(라우팅 맵) 객체 없이, `transcodeAV1ToHEVC` 메서드 내의 거대한 `do-catch` 계단식 폴백 체인에 의존해 오케스트레이션을 하드코딩하고 있습니다.
  * `avFoundationDirect` -> `avFoundationComposition` -> `assetReaderWriter` -> `imageGenerator` -> `vlcFrameStream`
  * **위험**: 향후 하드웨어 가속 AV1 디코더 모듈이나 Swift-native 디코더 등 새로운 코덱 경로가 도입될 때, 폴백 순서 제어와 상태 동기화를 위해 트랜스코더 서비스 본체 전체를 뜯어고쳐야 하므로 OCP(개방-폐쇄 원칙)를 위반합니다.

### 2. Real-device Proof Gap (실기기 검증 격차)
* **VLC 하드웨어 가속 비활성화 오버헤드**:
  * libVLC 옵션으로 `--avcodec-hw=none`, `:avcodec-hw=none`이 지정되어 있어, 100% 소프트웨어 CPU 연산으로 BGRA 프레임을 디코딩합니다.
  * HD/UHD 장시간 비디오의 경우, 실기기 구동 시 급격한 발열(Thermal throttling) 및 배터리 소모가 수반되어 CPU p95 <= 65% 한계선을 쉽게 초과할 수 있습니다.
* **메모리 leak 및 Lifecycle 취소 검증 누락**:
  * 비동기 드래그/임포트 도중 사용자가 동작을 취소(`cancel()`)했을 때, VLC OpaquePointer 인스턴스와 C-style 콜백 리소스(`AV1VLCFrameWriterContext`)의 해제 흐름상 데드락이나 메모리 누수(Memory Leak)가 없는지 실기기 단위의 static instrumentation proof가 확보되지 않았습니다.
  * 장시간 AV1 디코딩 시 메모리 누적이 Jetsam crash(OOM)를 트리거할 리스크에 대해 physical memory analyzer 검증이 부재합니다.

### 3. License, Binary, App Store Review Gate 누락
* **LGPL/GPL 라이선스 컴플라이언스**:
  * libVLC(및 탑재된 코덱 라이브러리들)는 LGPL 라이선스를 준수해야 하므로, Dynamic Link 형식의 배포 의무를 가집니다. iOS 앱 번들 Static 빌드 통합 시 GPL 전염 또는 소스코드 공개 요구 리스크가 검토되지 않았습니다.
* **바이너리 사이즈 폭증**:
  * libVLC 프레임워크와 의존 바이너리들이 앱에 빌드 통합될 시, 수십 MB에서 최대 100MB 이상의 번들 크기 증가가 수반됩니다. Apple의 셀룰러 다운로드 용량 제한(200MB) 충족 여부에 대한 빌드 크기 통제 게이트가 누락되었습니다.
  * **바이너리 정적 검출(App Store rejection)**:
  * libVLC 내부에 포함된 어셈블리 또는 private symbol 패턴이 Apple의 자동화 submission 검사기에서 리젝트를 유발할 소지가 있으나, pre-submission static inspection gate가 작동하지 않고 있습니다.

---

## 위험/증거 체크리스트 (Risk & Evidence Checklist)

### [ ] Risk 1: LGPL Compliance Verification
* **위험**: libVLC 빌드 아티팩트가 iOS 앱 내에서 static link되어 App Store에 올라갈 시, 오픈소스 라이선스 위반 및 스토어 퇴출 리스크.
* **필요 증거**: `App 빌드 타겟 내 libVLC.framework의 Dynamic Linking 확인 로그`, `LICENSES.txt 내 고지 및 소스교체 지원 증명`.

### [ ] Risk 2: App Bundle Size Limit Audit
* **위험**: libVLC 프레임워크 크기로 인해 200MB 셀룰러 다운로드 리밋을 초과하거나 사용자 다운로드 진입 장벽이 상승함.
* **필요 증거**: `libVLC 임포트 전/후 ipa 패키지 용량 델타 리포트 (target increase <= 25MB)`.

### [ ] Risk 3: Real-Device Thermal & CPU Profiling under SW Decoding
* **위험**: AV1 소프트웨어 디코딩 중 실기기 CPU 점유율 폭증으로 코어 스로틀링 발생 및 120Hz UI Cadence 드랍.
* **필요 증거**: `iPad/iPhone 실기기 타겟 5분 AV1 재생/트랜스코딩 시 CPU p95 <= 70% 증명 로그 (Instruments Time Profiler)`.

### [ ] Risk 4: Transcode Cancellation Quiescence & Memory Leak Check
* **위험**: 사용자 취소 액션 시 libVLC 디코더 스레드가 비정상 종료되어 좀비 메모리가 남거나 런타임 Crash 발생.
* **필요 증거**: `VLC 디코더 동작 중 cancel 20회 반복 수행 시 memory leak = 0 byte 및 메모리 그래프 안정화 스냅샷`.

### [ ] Risk 5: App Store Submission Symbol Inspection
* **위험**: Private framework API 혹은 리젝트 대상 기계어 시그니처 정적 검출.
* **필요 증거**: `xcodebuild archive 완료 후 ipa 대상 symbol scan (private API zero detection) 통과 리포트`.
