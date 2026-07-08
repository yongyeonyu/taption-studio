DEX_REVIEW_READY
역할: 서린
범위: Taption goal proof split
읽은 파일:
- [ACTION_ITEMS.md](file:///Users/u_mo_c/Documents/taption/docs/planning_queue/ACTION_ITEMS.md)
- [Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
결론:
Taption 프로젝트의 P0/P1 릴리즈 준비와 Whisper STT/NLE 전환을 안전하게 진행하기 위해 (1) 거짓 신뢰 리스크 방어, (2) 변경사항별 최소 iPad 실기기 증거 매핑, (3) STT 전체 테스트 성공 조건 수립, (4) 토큰 및 리소스를 아끼는 로그 최소화 정책을 구조화했습니다.

findings:
1. **거짓 신뢰 리스크 (False-Confidence Risks)**
   - **BM 설정 모호성**: 유료 앱(Paid upfront) 출시 기조와 구 광고 지원 설정(Remove Ads, Banner 등)이 코드 상에 혼재하여 컴파일 성공 여부만으로 비즈니스 로직 적합성을 섣불리 신뢰하는 리스크.
   - **WhisperKit ML 리소스 판정**: 다운로드된 WhisperKit 모델들이 로컬 ML 자원임을 증명하지 못하여 App Store 리뷰 가이드라인 위반으로 거절될 리스크.
   - **오디오 전처리 오버헤드**: Clear Voice/Denoise 필터 및 리미터 가드가 로컬 임시 오디오에 적용될 때 클리핑 방지(-1 dBFS) 등이 작동하는지 실측 비교 없이 통계 수치만 신뢰하는 리스크.
   - **독립 재생 재생성**: 타임라인 CPU/GPU 경합 상황에서 재생 버그 유발 요소를 인지하지 못하고, 단순 빌드 성공을 재생 원활성 증거로 오인하는 리스크.

2. **변경사항별 최소 iPad Proof 선택 (Minimum Real-Device Proof)**
   - **STT/Whisper 엔진 및 모델 변경**: `run_whisper_progressive_device_proof.sh`를 구동하여 HeyDealer 180s 클립의 실기기 실행 메트릭(첫 안착 레이턴시, RTF, 웜업 시간 등) 수집.
   - **BM 및 유료화 카피 변경**: AdMob 배너 및 광고 제거 UI의 제거 상태를 검증하고, 디바이스의 스냅샷 결과물([device-test-output/](file:///Users/u_mo_c/Documents/taption/ios/Reports/BetaDeviceTest/20260628T164508Z-quick-ipad-basic-unlocked/device-test-output))로 레이아웃 충돌 무결성 입증.
   - **NLE 타임라인/제스처/편집 변경**: basic/full 실기기 자동화 테스트 스크립트를 기동하여 재생Monotonic 전진 및 자막에디터 포커스(`expected_surface == "subtitleEditor"`) 등 14개 이상의 어설션 통과 확인.

3. **STT 전체테스트 필요 조건 (STT Full Test Requirements)**
   - **열화/전력 방어 검증**: 배터리 `30%` 이하 경고 표출, 저전력 모드 감지, 써멀 스테이트 임계 상황 시 안전하게 자막 상태를 보존하고 작업을 취소하는 제어 흐름 입증.
   - **편집 자막 덮어쓰기 차단**: STT 연동 중 사용자가 수동 편집한 자막(`user_edited` 상태)이 후속 STT 분석 업데이트에 의해 유실되거나 덮어써지지 않도록 차단하는 제어 신뢰성 검증.
   - **로컬 디스크 공간 클린업**: 취소/완료/실패 시 생성된 임시 PCM 파일 및 중간 후보 SRT/JSON 파일(`STT1.srt`, `STT2.srt` 등)이 정상 삭제되는지 감시.

4. **로그/트레이스 최소 추가 기준 (Log Minimization Guardrails)**
   - **성공 로그 요약 및 생략**: 컴파일/테스트가 성공하면 상세 장황한 출력을 LLM 컨텍스트 유입 차단을 위해 `xcodebuild -quiet` 등을 활용하고 경로와 에러 핵심부만 추출하여 토큰을 절약.
   - **세션 앵커 필수 기록**: `beta-device-test.jsonl`과 `latest.jsonl`에 `nle_playback_test_start` 등 전역 앵커를 명시적으로 삽입하여 파서가 정상 필터링하도록 설계.
   - **자막 텍스트 원본 제외**: timing 보고 시 최대 100건의 로테이션 메타데이터만 유지하되, 오디오 데이터나 자막 텍스트 본문 자체는 로깅 정보에서 배제하여 개인정보 유출 방지 및 토큰 최소화 달성.

defer: (none)
덱스 확인 포인트:
- `ACTION_ITEMS.md` 상에서 광고 설정(StoreKit/AdMob) 정리 커밋이 들어가기 전에 `MonetizationManager`와 빌드 타겟 분기가 Paid-first에 정렬되어 있는지 검토.
- 실기기 테스트 러너인 `BetaDeviceTestRunner.swift` 내의 플레이백 웜업 및 비디오 정보 팝업 닫기 API 개선 검증.
