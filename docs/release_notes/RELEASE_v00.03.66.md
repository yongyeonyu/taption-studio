# Taption 00.03.66 (372)

- Release app version: `00.03.66`
- Document version: `00.03.66-ios`
- App build number: `372`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 371 대비 — **변경**: 기본 Whisper Small 모델에 체크섬과 크기를 고정했습니다. 다운로드한 모델을 이 값으로 확인하고, 내용이 다른 Small 폴더는 설치되지 않은 것으로 봅니다. 기존에 정상 설치된 Small은 그대로 유지됩니다.
- **변경**: Small 모델 다운로드 전에 여유 공간(약 742 MB)을 확인하고, 부족하면 기존 여유 공간 안내를 보여 줍니다.
- 테스트: 모델 저장공간 테스트 픽스처의 선택 모델을 Large V3 Turbo로 바꿨습니다(앱 동작 변경 없음).

## Evidence status

- 근거: `ios/Reports/WSPSUM1117/result.md`.
  - 시뮬레이터(iPad Pro 11, iOS 27.0) Debug 집중 단위 테스트 906개 중 905 통과(1개는 고부하 타이밍, 단독 재실행 통과), macOS 패키지 테스트 34/34, 감사 스크립트 통과.
- Release 스택 게이트와 업로드 결과는 파이프라인 증거(`ios/Reports/TestFlight/`)에 기록합니다.

## Candidate-specific unproved gates

- 실제 iPad에서 확인: 고정 체크섬 Small 모델 새 다운로드, 이전 빌드에서 받은 Small이 업데이트 후 그대로 인식되는지, 여유 공간 부족 시 Small 다운로드 안내.
- UI 테스트 `testModelStorageDeleteUnusedForcedFixture` 실행(벤치 영상 필요), 기기 테스트 콘솔 모델 저장공간 항목.
- 371에서 넘어온 실기 항목(`ios/Reports/REVPERF117/result.md`).
- TestFlight로 받은 이 빌드의 설치, 실행, 영상 열기(iPad).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
