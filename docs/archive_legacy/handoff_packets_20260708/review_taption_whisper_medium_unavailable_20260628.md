DEX_REVIEW_READY
역할: 서린 (QA Skepticism)
범위: Whisper Medium unavailable diagnosis only
읽은 파일:
- [WhisperRecognitionSkeleton.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionSkeleton.swift)
- [WhisperDeviceProofRunner.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Release/Speech/Whisper/WhisperDeviceProofRunner.swift)
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)

결론:
사용자가 Taption에서 Whisper Medium 모델을 이용불가(unavailable)로 겪는 현상은 런타임 게이트(`WhisperRecognitionModelExpansionGate`)에 의해 의도적으로 차단(blocked) 상태로 제어되는 현상이며, 이에 대한 근본적인 조건 조건과 식별 경로를 진단 완료했습니다.

findings:
1. **Medium Availability 차단 조건 (Blocked Gate Logic)**
   - **`medium_manifest_missing`**: 전달받은 `manifest`가 `nil`이거나 `isTaptionControlled` 조건(schemaVersion >= 1, issuer == "Taption")을 충족하지 못해 차단됩니다.
   - **`medium_manifest_entry_invalid`**: Manifest 내 Medium 엔트리 설정 중 `checksumAlgorithm`이 `"sha256-directory-v1"`과 일치하지 않거나, 실행 코드 차단 규정(`downloadsExecutableCode == true`)을 위반하는 등 구조적 오류가 있어 차단됩니다.
   - **`medium_download_proof_missing`**: 다운로드된 로컬 바이너리 검증용 `WhisperRecognitionModelDownloadProof`가 누락되었거나, 디렉토리 해시 계산(`digest(for:)`) 결과인 `actualChecksum`이 manifest entry의 `expectedChecksum` 및 expectedByteCount와 하나라도 불일치하는 경우 다운로드가 수락(`isAccepted`)되지 않아 차단됩니다.

2. **ACTION_ITEMS.md 연계 현황 (Proof Context)**
   - `recognition-model-lifecycle-hardening` P0 태스크("Add checksum and manifest proof before enabling Medium or Large public runtime download")가 아직 대기 중(Pending)입니다.
   - 즉, Medium/Large 퍼블릭 다운로드를 런타임에 안전하게 개방하기 위한 Taption 공식 서명 Manifest 프로비저닝 및 local folder checksum 정합성 검증 모듈 연동이 최종 완료되지 않았음을 보여줍니다.

3. **관련 로그 및 추적 식별자 (Log Candidate)**
   - 모델 게이트 통과/차단 시 `AutomationLogger`를 통해 로깅되는 차단 에러 원인(`medium_manifest_missing`, `medium_manifest_entry_invalid`, `medium_download_proof_missing`) 필드값을 디바이스 로그(iCloud 로그 포함)에서 먼저 추출하여 정확한 실패 분기를 판별할 수 있습니다.

4. **검증 누락 (Proof Gaps)**
   - 로컬 테스트 환경 및 `BetaDeviceTestRunner`에서 mock manifest를 기입하여 Medium/Large 모델 활성화 분기가 정상적으로 작동하는지 검사하는 유닛 테스트 및 mock validation assertion 가드가 보강되어야 합니다.

defer: (none)
덱스 확인 포인트:
- 이 문제는 코드 오류가 아니며, Manifest 배포 서버의 Medium 모델 엔트리 정보(`checksumAlgorithm`, `expectedChecksum`)를 Taption 표준 규약(`sha256-directory-v1`)에 맞추고 로컬 checksum verification 모듈을 하드닝(`recognition-model-lifecycle-hardening` 해결)함으로써 활성화시킬 수 있습니다.
