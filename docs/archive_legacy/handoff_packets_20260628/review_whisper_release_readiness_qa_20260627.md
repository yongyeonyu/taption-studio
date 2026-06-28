DEX_REVIEW_READY
역할: 서린 (QA / false confidence / fixture truth)
범위: Whisper C08 release readiness paid-first QA slice
읽은 파일:
- [docs/speech_stt/Whisper_STT.md](file:///Users/u_mo_c/Documents/taption/docs/speech_stt/Whisper_STT.md)
- [ios/Taption/Core/Common/Monetization/MonetizationState.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/MonetizationState.swift)
- [ios/Taption/Core/Common/Monetization/FeatureAccessResolver.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/Core/Common/Monetization/FeatureAccessResolver.swift)
- [ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/ContentViewModel+ExportVideo.swift)

결론:
Taption v1의 paid-first 출시 정책(유료 다운로드, 앱 내 전면 광고 제거)을 안전하게 구현하기 위해 현재 코드 베이스의 광고/인앱결제 의존성을 조사한 결과, **심각한 False-Confidence Risk(기본 무료 상태 진입 시 유료 구매자 기능 차단 및 결제 유도 유출)**가 발견되었습니다.

이를 방지하기 위해 기본 프리미엄 상태 강제 활성화 가드를 설정하고, UI 및 내보내기 게이트 상에 잔류하고 있는 광고 사전로드 로직과 IAP Upsell 문구를 완전히 억제해야 합니다. 또한, 3분 HeyDealer proof 시뮬레이션 시 검증해야 할 실기기 성능 로그 계약을 수립했습니다.

findings:
1. **기본 무료 상태(`defaultFree`) 시작에 따른 Premium 기능 Upsell 회귀 위험**
   - 현재 `MonetizationState.swift`는 신규 설치 상태를 `defaultFree` (removesAds = false)로 개시합니다.
   - paid upfront 유료 다운로드 전용 배포판에서 이 로직이 그대로 구동되면, `FeatureAccessResolver.swift` 에 의해 핵심 프리미엄 기능(음성 자동 자막, 최종 렌더링 출력, 폰트 임포트 등)이 `.upsell` 상태로 차단됩니다.
   - 이미 유료로 앱을 구매한 유저에게 앱 내에서 추가 IAP 결제(StoreKit Remove Ads)를 유도하게 되므로, 사용자 이탈과 더불어 이중 결제 유도에 따른 Apple App Store 심사 리젝(Review Guideline 3.1.1) 사유가 됩니다.
   - **해결 방안**: 유료 다운로드 릴리즈 빌드 한정으로 `MonetizationState.free` 초기 기본 생성 상태를 강제 프리미엄 활성화 상태(`removesAds = true`)로 교체하는 static override를 심어야 합니다.

2. **내보내기 게이트(Export Gate) 및 Ad Request SDK 누출**
   - `ExportMonetizationPolicy.swift` 및 `ContentViewModel+ExportVideo.swift` 내의 `preloadAdIfNeeded` 및 `pendingSubtitleVideoExportAdGate` 와 같이 내보내기 시점에 interstitial/rewarded 광고 시트를 띄우거나 SDK 요청을 생성하는 분기가 살아있습니다.
   - **해결 방안**: `MonetizationState.removesAds = true` 일 경우 모든 내보내기 포맷의 `AdMobAdapterRequest`가 `.none` 으로 확실하게 억제되는 것을 unit test 레벨에서 재차 고정하고, AdMob SDK 이니셜라이즈 단계를 릴리즈 빌드에서 배제해야 합니다.

3. **설정 및 도움말 내 IAP Upsell / Remove Ads UI 누출**
   - 에디터의 설정 팝업 뷰([EditorSettingsPopupView.swift](file:///Users/u_mo_c/Documents/taption/ios/Taption/UI/Release/SettingsRelease/EditorSettingsPopupView.swift)) 및 도움말 가이드 내에 "Remove Ads" 및 "Restore Purchases" 문구와 관련 액션 버튼이 하드코딩되어 노출될 우려가 있습니다.
   - **해결 방안**: 유료 다운로드 빌드 전용 전처리 지시자(e.g. `#if PAID_RELEASE`) 또는 Feature Flag를 통해 해당 UI 콤포넌트를 확실하게 감추는 UI 차단이 요구됩니다.

4. **3분 HeyDealer Proof 시뮬레이션 로그 수립**
   - `/tmp/taption-heydealer-first180s.mp4` 시뮬레이션 매체를 활용하여 progressive STT 실기기/시뮬레이터 검증 시, `run_whisper_progressive_device_proof.sh`를 실행하여 trace해야 할 주요 성능/정합성 로그 목록입니다:
     - `[Whisper-Engine] transcription_worker_count: N` (프로파일 기반 Neural Engine 할당 스레드)
     - `[Playback-Lane] active_frame_drops: 0` (STT 백그라운드 연산 중 디스플레이 120Hz/30fps 렌더링 간섭 여부)
     - `[Hysteresis-Control] stable_range_generated_through: T` (확정 완료 시간 구간 monotonic 갱신 여부)
     - `[Clear-Voice] output_gain_normalized_dbFS: G` (mono PCM 임시 오디오 오프셋 값 로깅)

defer:
- Apple Speech framework 활용 auto-captioning(SPEECH_BETA) 기능은 paid-first v1 범위에서 제외되므로, `PremiumFeatureAccessPolicy` 레벨에서 영구 disabled/hidden 상태로 봉인 유지합니다.

덱스 확인 포인트:
- **로컬 UserDefaults 연동**: StoreKit Testing을 통한 validation matrix를 전면 우회하고, 로컬 디바이스의 paid upfront 상태를 `UserDefaults` 혹은 static build flag로 고정하여 upsell UI를 완전히 생략할 것인지 결정.
