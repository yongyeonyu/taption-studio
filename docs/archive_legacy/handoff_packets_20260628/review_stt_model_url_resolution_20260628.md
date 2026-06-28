DEX_REVIEW_READY
역할: 한결
범위: Taption STT installed Small proof stall: model URL resolution only
읽은 파일:
- [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift)
- [BetaDeviceTestRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift)
- [run_stt_installed_small_prewarm_beta_plan.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/run_stt_installed_small_prewarm_beta_plan.sh)
- [analyze_beta_device_test.py](file:///Users/u_mo_c/Documents/taption/ios/Scripts/analyze_beta_device_test.py)
결론:
`stt_installed_small_prewarm` 시나리오 진행 중 다운로드 완료 후에 어설션이 멈추는(Stall) 오작동의 근본 원인이 러너의 하드코딩된 예상 경로 폴링과 뷰모델의 실제 다운로드 정착 경로 간의 불일치에 있음을 확인하고, 안전한 단방향 URL 해제(Resolution) 설계를 수립했습니다.

findings:
1. **실제 Model URL Source of Truth**
   - **출처**: [ContentViewModel+WhisperProgressiveRecognition.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift#L856-L857)에 기록되는 `whisperMenuModelURLsByID[modelID]` 및 [L810](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift#L810)의 `installedWhisperMenuModelURL(for:)` 메서드입니다.
   - **기작**: `whisperRecognitionRuntime.downloadModel`을 거쳐 써드파티 SDK인 `WhisperKit.download`가 내부적으로 생성해 리턴하는 실제 로컬 디렉토리 경로 `modelFolder`가 유일한 source of truth입니다. (샌드박스 내부의 임시 캐시 경로 및 하위 콤보 폴더명이 유동적으로 반영될 수 있음)

2. **Beta Runner가 사용해야 할 동적 URL 해제 (Resolution)**
   - **문제**: `BetaDeviceTestRunner`는 L2213에서 `Self.betaDeviceTestWhisperMenuModelDirectoryURL(for: modelID)`을 호출하여 예상값(`openai_whisper-small`)을 구한 뒤, [L3094](file:///Users/u_mo_c/Documents/taption/ios/Taption/test/BetaDeviceTestRunner.swift#L3094)에서 이 하드코딩 경로만 무한 폴링(`waitForBetaDeviceTestWhisperModelInstall`)하고 있습니다.
   - **해결책**: 러너가 예상 경로를 독단적으로 폴링하는 대신, `ContentViewModel` 인스턴스에 정착된 실제 URL 캐시(`whisperMenuModelURLsByID[modelID]`) 혹은 `installedWhisperMenuModelURL(for: modelID)`을 직접 조회하여 동적으로 갱신된 파일 경로의 완전성을 검사해야 합니다.

3. **거짓 신뢰 방어 및 검증 게이트 (False-Confidence/Validation Gates)**
   - **매칭 게이트**: `stt_installed_model_available` 어설션 시점에는 단순 파일 존재성뿐 아니라, `ContentViewModel`이 인식하고 관리하는 `installedModelIDs` 셋 내에 해당 `modelID`가 명확히 들어와 있는 상태(State transitions)와 동적으로 등록된 URL이 실제 유효한지(MelSpectrogram.mlmodelc가 존재하는지)를 동시 검사해야 합니다.
   - **타임아웃 안전 장치**: 러너의 `waitForBetaDeviceTestWhisperModelInstall` 루프 내에 폴링 타임아웃(timeout)을 강제 준수하게 하여, 경로 불일치 발생 시 10분 동안 스레드를 점유하는 대신 즉각 실패 처리하고 적절한 assertion fail을 뿜어 리포트되도록 제어해야 합니다.

4. **반드시 피해야 할 넓은 변경 (No-Touch Scope)**
   - **비권장 1**: `WhisperKit` 패키지 내부의 다운로드 경로 생성 정책을 직접 override하거나 강제 수정하는 행위.
   - **비권장 2**: `WhisperRecognitionModelCatalog`의 `runtimeVariant` 문자열 명칭을 임의로 하이픈(`openai-whisper-small`) 등으로 임시 방편 수정하여 Core ML 스켈레톤 캐시 정합성을 손상시키는 행위.

defer: (none)
덱스 확인 포인트:
- `BetaDeviceTestRunner.swift` L2316 부근에서 다운로드 감시 성공 직후 `whisperMenuModelURLsByID[modelID] = modelURL`을 대입할 때, 러너가 예상했던 `modelURL`이 아닌 실제 뷰모델이 받은 URL로 덮어쓰도록 갱신 시점을 재배치하는 패치 수립 검토.
