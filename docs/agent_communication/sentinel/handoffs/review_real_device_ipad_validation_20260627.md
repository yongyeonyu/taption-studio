DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: real-device automation test owner for 01.00.19 iPad quick validation
읽은 파일:
- [ios/Reports/BetaDeviceTest/20260627T134900Z/beta-device-test-analysis.json](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260627T134900Z/beta-device-test-analysis.json)
- [ios/Reports/BetaDeviceTest/20260627T134900Z/beta-device-test.jsonl](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260627T134900Z/beta-device-test.jsonl)
- [ios/Reports/BetaDeviceTest/20260627T160328Z-real-device-basic-validation/device-lock-state.log](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260627T160328Z-real-device-basic-validation/device-lock-state.log)

결론:
01.00.19 iPad 실기기 퀵 검증 결과를 감사한 결과, TestFlight 빌드 업로드/배포 성공 증거와 달리 **실제 UX 동작 수준(UI Behavior Proof)**에서 해결해야 할 3대 미검증 및 결함 요인(HEVC 코덱 매핑 누락, 컷 프레임 불일치, 기기 암호 잠금 차단)을 식별하여 `debug.md` 반영용 findings를 도출했습니다.

findings:
1. **HEVC 코덱 라우트 미지원 경고 (UX Block / Codec Unsupported)**
   - **현황**: `beta-device-test.jsonl` 분석 결과, 모든 이벤트 로그에 `"codec_route_reason":"No first-release codec route is registered for H.264 / AVC to H.265 / HEVC."`, `"codec_route_support":"unsupported"` 경고가 유출되어 있습니다.
   - **영향**: 기기 프로필에 H.264 -> HEVC 하드웨어 가속 트랜스코딩 라우트가 등록되어 있지 않아 소프트웨어 에뮬레이션으로 대체 구동되며, 릴리즈 시 렌더링 성능 저하 또는 인코딩 거부 팝업이 노출될 위협이 큽니다.

2. **백그라운드 컷 검출 프레임 오차 (Exact Frame Matching Defect)**
   - **현황**: 컷 검출 어설션 로그 상에서 `"candidate_count":14`, `"cut_detected_candidate_count":14` 로 개수 검출은 성공했으나, `"cut_exact_candidate_count":0` 으로 프레임 단위의 물리적 exact match 정합성 판정이 실패해 오차를 보이고 있습니다.
   - **영향**: NLE 타임라인 재생 시 컷 편집 경계선이 1프레임 미세 오차로 뒤로 밀리는 미세 틈(gap) 시각 현상으로 이어집니다.

3. **실기기 암호 잠금에 의한 테스트 기동 블록 (Staging Block / device-locked)**
   - **현황**: 16:03Z 검증 실행 시 `passcodeRequired: true` 로 인해 디바이스 락 가드(`exit 3`)가 발화되어 테스트 자체가 실행되지 못했습니다.
   - **영향**: 빌드 성공 증거(False-confidence)만 수집되고, 실제 기기 뷰 단에서의 UX 검증이 물리 배제되는 맹점이 발생합니다.

defer:
- 컷 검출의 딥러닝 기반 frame-by-frame exact matching 엔진 고도화 작업은 post-v1으로 보류(defer)하고, basic heuristic 오차 보정 상수를 1프레임 미만으로 보완 적용합니다.

덱스 확인 포인트:
- **코덱 프로필 맵 패치**: `DeviceResourceManager` 에 H.264 to HEVC 가속 인코딩이 default support로 등록되도록 디바이스 맵 매니페스트 정합성 패치를 즉각 단행할지 여부 결정 필요.
