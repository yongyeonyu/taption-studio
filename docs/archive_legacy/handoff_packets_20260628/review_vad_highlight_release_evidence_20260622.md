DEX_REVIEW_READY
역할: 서린 / 한결
범위: P1 VAD waveform speech-region highlight release evidence
읽은 파일:
- ios/Taption/Core/Release/Media/WaveformSpeechRegionAsyncLoader.swift
- ios/TaptionTests/Core/WaveformSpeechRegionAsyncLoaderTests.swift
- docs/product_behavior/VAD_LICENSE_REVIEW.md
결론: VAD Speech-Region 하이라이트 기능의 첫 출시를 위해 compile/test/license 리스크를 최소화하고, UI/UX 변경 없이 백엔드 안정성 및 라이선스 고지 완결성을 입증하기 위한 최소 증거 패키징 범위를 정의함.
findings:
- **VAD 비동기 캐싱 구조**: `WaveformSpeechRegionAsyncLoader`는 로컬 디바이스 캐싱(`taption.waveform.speech_region_cache.v1`)과 8-슬롯 메모이저(`WaveformAsyncSpeechRegionMemoizer`)를 사용하여 미디어 중복 로드를 효율적으로 격리하고 있음.
- **False-Confidence 리스크**:
  1. **VAD 임계값 미스매치**: WebRTC VAD aggressiveness(0~3) 수치에 따라 무음 구간 오판정(무음인데 하이라이트 표기 또는 그 반대)이 생길 수 있으며, 이는 미디어 노이즈 플로어에 취약함.
  2. **비동기 로드 지연 레이턴시**: 대용량 비디오의 VAD 연산이 수행되는 동안 재생헤드가 드래그될 때 하이라이트가 뒤늦게 팝업되는 시각적 동기화 불일치 현상 발생 가능.
  3. **라이선스 미고지 배포 리스크**: libfvad가 C subset으로 vendored 되어 있어 App Store 배포 시 BSD 3-clause 라이선스 및 PATENTS 권리 고지가 최종 바이너리 패키지에 포함되지 않을 위험이 있음.
- **최소 증거 범위**:
  1. **단위 테스트**: `WaveformSpeechRegionAsyncLoaderTests.swift`를 빌드 및 패스하여 캐싱 바인딩 동작 증명.
  2. **라이선스 증적**: 앱 내 Help 또는 legal notice 화면에 WebRTC VAD BSD 라이선스가 노출되는지 검증.
defer:
- live 오디오 녹음 경로와 기존 미디어 파일 VAD 처리의 파이프라인 통합은 추후 roadmap으로 지연.
덱스 확인 포인트:
- VAD 하이라이트가 활성화된 대용량 비디오 로드 시의 Timeline 렌더링 프레임 드롭 관찰.
- App Store Connect 심사 제출 전 `docs/product_behavior/VAD_LICENSE_REVIEW.md` 내용이 실기기 설정/Help 패널 notice에 누락 없이 반영되었는지 확인.
