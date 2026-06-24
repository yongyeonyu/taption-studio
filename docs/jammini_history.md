# 잼민이 히스토리 (Codex 인수인계 문서)

이 문서는 덱스(Codex)가 자리를 비운 동안 잼민이(Antigravity)가 수행한 작업 내역을 카테고리별로 기록한 인수인계 문서입니다.

> [!NOTE]
> 2026-06-03 이전의 오래된 잼민이 히스토리 내역은 [jammini_history_old.md](old/jammini_history_old.md) 아카이브 파일로 분리 보관하고 있습니다.

---

## 🔍 92. Metal default backend switch 롤백 리스크 및 영속 저장 흐름 검토 (2026-06-24)
- **내용**: Metal default backend switch 작업에 따른 롤백(fallback) 안정성과 런타임 저장(UserDefaults override) 권한 차단 등의 보안 리스크를 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 영속 launch override는 `supportsInternalBuildControls`로 내부/TestFlight 계열에 제한됨을 확인했습니다. (2) SwiftUI fallback은 `AISS_TIMELINE_RENDER_BACKEND=swiftui`로 유지됩니다. (3) Render-Only Candidate 테스트/launch helper 정리는 기본 Metal 전환 후에도 rollback proof에 사용할 수 있습니다.
  - **최적화 대책**: override 격리와 fallback 확인 포인트는 채택합니다. 다만 handoff의 “기본 backend가 `.swiftui`로 유지된다” 판단은 전환 전 stale 판단이므로 채택하지 않습니다.
  - **덱스 판정**: 수정채택.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_default_switch_rollback_risk_20260624.md)

## 🔍 91. Taption P0 boundary-crossing stutter and explicit keyboard hide plan (2026-06-24)
- **내용**: boundary drag stutter 및 explicit keyboard hide preservation 결함의 최고 위험 소유자 경로와 focused test 목록을 정리한 handoff 계획을 수립했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `SubtitleFrameTrackView`의 `blockCache` 비교 키에 `frameRanges`가 포함되어 있어 드래그 매 프레임마다 캐시 미스 및 blocks 재작성이 유발되는 stutter 원인, (2) `will_hide` 시점의 text input registration 소멸에도 불구하고 timeline focus reacquisition이 hide를 보존 상태로 락시키는 keyboard hide preservation 원인을 분석했습니다.
  - **최적화 대책**: 캐시 키에서 드래그 시 변동하는 frameRanges를 격리하고, `EditorTextInputNavigationController`에 명시적 hide를 식별/분리하는 예외 처리를 제안했습니다.
  - **덱스 판정**: 수정 채택. Cache-key churn 진단을 반영해 `SubtitleFrameTrackBlockCache`를 안정 base cache + preview frame overlay 구조로 수정했고, explicit keyboard hide 우선순위도 함께 반영했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_stutter_keyboard_hide_plan_20260624.md)

## 🔍 90. launch/autosave ad-ordering unit failures 테스트 실패 원인 진단 및 대응 제안 (2026-06-24)
- **내용**: 런칭 광고 재귀 호출과 복구 전면 광고 duplicate placement로 인한 유닛 테스트 실패를 진단하고 대응책을 제시했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `onAppear` 시점에 기동된 첫 번째 런칭 광고 Task가 펜딩 중인 상황에서 비동기 premium restore가 완료되어 `applyRemoveAdsStoreKitResult`가 `scheduleLaunch`를 재차 호출할 때, `didAttempt` 플래그 중복으로 인해 `resolveLaunchInterstitialOrdering()`이 실행되어 blocking이 조기 해제되는 문제, (2) 런칭 광고가 완료되지 않은 상황에서 `requestSubtitleAutosaveRecoveryRestore`가 호출되어 중복 광고로 실패 처리된 후 조기 자막 복구가 일어나는 문제를 진단했습니다.
  - **최적화 대책**: `scheduleLaunch` 내부에서 런칭 광고가 이미 동작 중인 경우 조기 해제 분기 진입을 방지하는 가드를 추가하고, 테스트 상에서 `requestSubtitleAutosaveRecoveryRestore` 호출 전 런칭 광고 종료(`completeShow`)를 보장하도록 Rebaseline을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_ad_ordering_unit_failures_20260624.md)

## 🔍 89. TaptionTests 유닛 테스트 스위트 10여 개 실패 사례 원인 분석 및 대응 제안 (2026-06-24)
- **내용**: `TaptionTests` 유닛 테스트 스위트의 10여 개 실패 사례(버전 체크포인트, SRT export, local-project/recent-projects, launch/autosave recovery 등)에 대해 `서린`, `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 로컬 디렉토리 스캔 최적화로 인한 recentProjects 조회 실패, (2) 시작 전면 광고 early return 판단 흐름 내 조건식 부정 연산자 누락으로 인한 광고 조기 해제 및 대기 실패, (3) 프리미엄 유저 대상의 화자 컬러 태그 지정 프롬프트 활성화로 인한 SRT Exporter 미노출 충돌, (4) MainActor 비비동기 Task.sleep 실행 시 실제 상태 해제 반영 시점과 expect 단언 사이의 타이밍 지연 경쟁 상태(Flaky) 결함 등 10여 개 실패 케이스들의 근본적인 발생 원인을 구체적으로 규명했습니다.
  - **최적화 대책**: (1) 최근 프로젝트 테스트 대상을 현행 최적화 설계(lazy-loaded)에 정합하도록 `projectBrowserEntries`로 갱신하고, (2) 시작 전면 광고의 early return 조건식을 원래 설계대로 `!isLaunchInterstitialBlocking`으로 복구하며, (3) SRT Export 관련 테스트용 Mock 자막에서 화자 정보를 배제하여 프롬프트 우회 흐름을 보장하고, (4) 비동기 키보드 보존 테스트들에서 Task.yield() 또는 폴링 헬퍼를 적용하여 MainActor 큐의 flush를 완수하도록 보완하는 대안을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_unit_tests_non_p0_failures_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_unit_tests_non_p0_failures_20260624.md)

## 🔍 88. full-scheme xcodebuild 테스트 시 시뮬레이터 실행/설치 워커 데드락으로 인한 Harness Block 분석 (2026-06-24)
- **내용**: 11인치 시뮬레이터 환경에서 full-scheme `xcodebuild test` 구동 시 `IDELaunchParametersSnapshot` 관련 로그를 반복 출력하며 무한 대기/락에 걸리는 현상에 대해 `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `xcodebuild` 실행 로그 분석 결과, 테스트 시작 전 로그 파일 생성 단계인 `_IDETestingFinalizeLogsOperation`에서 멈추며, 내부적으로 `_IDEInstalliPhoneSimulatorWorker` (앱 설치) 및 `IDELaunchiPhoneSimulatorLauncher` (시뮬레이터 실행) 워커가 완료되지 않고 미완(unfinished) 상태로 교착에 빠진 원인을 규명했습니다. (2) debugger가 차단된 no-debugger 스키마 테스트 시 출력되는 `IDELaunchParametersSnapshot: no debugger version` 내부 경고 로그 자체는 정상이나, 시뮬레이터 워커가 데드락에 빠져 무한 재실행 루프를 도는 과정에서 이 로그가 매초 단위로 반복 수집되어 25분 이상 멈춰 있는 결함입니다. (3) 이는 디스크 공간 부족, DerivedData 누적, 또는 단일 xcodebuild 명령으로 유닛 테스트와 UI 테스트 타겟을 통합 실행하며 발생한 시뮬레이터 서비스의 자원 고갈이 주요 원인입니다.
  - **최적화 대책**: (1) Monolithic full-scheme 실행 방식을 지양하고, 유닛 테스트(`TaptionTests`)와 UI 테스트(`TaptionUITests`) 타겟을 명시적으로 분산 실행(`-only-testing`)하는 **분할 검증(Split-Validation)**을 적용합니다. (2) 컴파일 부하와 시뮬레이터 구동 부하를 분리하기 위해 `build-for-testing`과 `test-without-building`을 이중 분할하여 순차 구동할 것을 제안합니다. (3) 락과 오버헤드를 줄이기 위해 `-enableCodeCoverage NO` 및 `-parallel-testing-enabled NO` (worker count 1) 옵션을 커스텀 빌드 명령 스펙에 가미하고, (4) 사전 예방 조치로 simctl shutdown 및 DerivedData 청소를 수반하는 파이프라인 정비안을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_simulator_harness_blocker_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_simulator_harness_blocker_20260624.md)

## 🔍 87. 최적화 성능 모드 빌드(Metal Default Candidate)와 테스트 하니스 수집기 간의 진단 로그 불일치로 인한 UI 테스트 실패 분석 (2026-06-24)
- **내용**: `testTimelinePlaybackSixtySecondMetricsMetalDefaultCandidate` UI 테스트가 `lastSummary=nil`로 실패하는 결함에 대해 `서린`, `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 해당 테스트는 성능 측정을 위해 `"AISS_TIMELINE_DIAGNOSTICS_LOGGING": "0"` 및 `"AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS": "0"` 환경 변수를 사용해 최적화 성능 모드 빌드로 구동됩니다. (2) 이로 인해 `usesTimelineRenderDiagnosticsLogging`이 `false`가 되어 `SubtitleFrameTrackView`가 `usesUIKitTimelineInputOverlay = false`로 판정하고 오버레이 및 진단 뷰를 SwiftUI 계층에 렌더링하지 않습니다. (3) 또한, `TimelineViewportCanvas`의 `emitsPlaybackHitchDiagnostics` 플래그도 `false`가 되어 `recordDisplayLinkHitchIfNeeded` 메서드의 `timeline_playback_render_frame_drop` 로그 생성이 원천 차단됩니다. (4) 결과적으로 테스트 수집기인 `waitForTimelinePlaybackMetricSummary`에서 필수적으로 기대하는 `playback_performance_sample` 등의 진단 로그가 한 줄도 기록되지 않아, `lastSummary=nil`로 실패가 유발됨을 규명했습니다. 즉, 실제 미디어 재생의 오류가 아니라 **성능 최적화 빌드와 진단 로그 수집에 강하게 결합된 테스트 하니스 간의 구조적/논리적 불일치(Collision)**입니다.
  - **최적화 대책**: (1) UI 테스트 모드(`XCTestConfigurationFilePath != nil`)에서는 성능 최적화 진단 오버레이가 비활성화되어 있더라도 백그라운드에서 필수 성능/드랍 메트릭 로그(`playback_performance_sample`)를 최소 수준으로 남기도록 예외 우회 통로를 구성하거나, (2) 해당 성능 전용 테스트 케이스에서 로그 획득 실패 시 타임아웃 대신 warning 처리를 하거나 모니터링 수집을 분리하는 보완책을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_playback_metrics_ui_test_failure_20260624.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_playback_metrics_ui_test_failure_20260624.md)

## 🔍 86. 시뮬레이터 터치 지터 및 줌 레이아웃 불일치로 인한 자막 경계선 드래그/롱프레스 오동작 분석 (2026-06-23)
- **내용**: 시뮬레이터 UITest 환경 및 특정 기기 해상도에서 자막 경계선(boundary handle)의 드래그나 롱프레스 조작이 도중에 무시되거나 스크롤 뷰가 간섭하여 터치가 흘러가는(passthrough) 현상에 대해 `서린`, `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayView`의 `touchesMoved`에서 드래그 시작 전 미세한 터치 움직임(travel)이 `10pt`를 초과할 경우 롱프레스 타이머를 즉각 취소하도록 하드코딩되어 있는데, 시뮬레이터나 UITest에서 마우스 좌표 전환 시 발생하는 10pt 초과의 미세 jitter 때문에 long press 편집 모드(`singleEdgeMove`)가 임의 해제되는 것을 확인했습니다. (2) 타임라인 줌/스크롤 액션 직후 레이아웃 무효화 시차(desync)로 인해 `TimelineInputRouter` 내 `boundaryHandleTarget(at:)`이 매칭 대상을 찾을 때 `rect.contains(contentPoint)`가 어긋나 `nil`을 반환하여, 오버레이 뷰가 제스처를 취하지 못하고 하위 뷰로 터치를 passthrough하는 결함을 식별했습니다.
  - **최적화 대책**: (1) `touchesMoved` 내 롱프레스 취소 임계치를 `18pt ~ 25pt`로 상향하여 지터 내성을 확보하고, (2) `boundaryHandleTarget` 검색 컨테인먼트 식에 `insetBy(dx: -6, dy: -6)`의 히트박스 패딩을 가상으로 확장 부여해 줌/레이아웃 미세 오차 시 터치를 놓치지 않도록 설계 보강안을 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_drag_activation_failure_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_drag_activation_failure_20260623.md)

## 🔍 85. 앱 실행 시 전면 광고 제어 로직 미스매치로 인한 시작 전면 광고 미노출 분석 (2026-06-23)
- **내용**: 앱 구동 시 전면 광고 노출 제어 로직 흐름 내에서 광고가 비정상적으로 스킵되어 송출되지 않는 오류에 대해 `유진`, `서린` 관점으로 원인을 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `ContentViewModel+Ads.swift`의 `scheduleLaunchInterstitialIfNeeded` 메서드 내에서 전면 광고로 앱 진입 화면을 차단해야 하는 상태인 `isLaunchInterstitialBlocking`이 `true`이고, `isForceReleaseAdMode`가 `false`인 일반적인 타겟팅 광고 상황일 때, 광고를 띄우지 않고 early return해버리는 조건식 논리 미스매치를 규명했습니다. (2) 이 때문에 광고 차단이 필요 없는 안전 모드(결제 구매자)가 아닌 일반 무료 플랜 유저임에도 `"disabled_by_settings"` 로깅과 함께 전면 광고 요청이 강제 스킵되는 비정상 작동을 규명했습니다.
  - **최적화 대책**: (1) 조건식을 원래 기획 및 설계에 맞게 부정 연산자(`!`)를 추가해 `!isLaunchInterstitialBlocking && !isForceReleaseAdMode` 일 때만 early return하여 흐름을 우회하도록 수정하고, (2) 최대 광고 차단 시간(10.0초) 동안 차단 홀딩 화면이 안전하게 유지되고 로딩 시점에 해제되는 전체 결합 생명주기 흐름을 보장하는 대책을 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_launch_ad_logic_mismatch_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_launch_ad_logic_mismatch_20260623.md)

## 🔍 84. 디바이스 환경 백엔드 오버라이드 UserDefaults 영속 저장 기능 유실 분석 (2026-06-23)
- **내용**: 실기기 및 배포 빌드에서 devicectl을 통해 주입한 타임라인 Metal 렌더 백엔드 등 설정이 다음 앱 실행 시 UserDefaults 유실로 유지되지 않는 기능적 오작동에 대해 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineRenderPerformanceTuning.swift` 내부에서 devicectl을 통한 환경 변수 값을 영속화하고 읽어들이는 핵심 세부 헬퍼들(`persistLaunchEnvironmentOverrides`, `persistedEnvironmentValue` 등)이 통째로 `#if DEBUG` 컴파일 지시문 블록 안에 작성되어 있어 Release/TestFlight 타겟 컴파일 단계에서 기능 자체가 완전히 삭제되는 구조를 파악했습니다. (2) 이로 인해 1회성 launch variable 주입 후 앱 재시작 시 UserDefaults 로딩이 원천 불가하여 지속적 오버라이드 유지가 되지 않음을 식별했습니다.
  - **최적화 대책**: (1) 해당 헬퍼들에서 `#if DEBUG` 지시문을 전면 제거하여 TestFlight/AdHoc 빌드 구성에서도 로직을 통합 지원하고, (2) 일반 스토어 사용자에게 노출되는 것을 방지하기 위해 `AppEnvironment.shared.isInternalBuild` 또는 `AppUILocalization.isBetaOrInternal` 내부 필터링을 게이트 조건으로 가미하여 정합성을 유지시킬 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_backend_override_persistency_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_backend_override_persistency_20260623.md)

## 🔍 83. 비디오 재생 시 VAD 추출 프로세스(Audio Extraction) CPU 경합 완화 대책 분석 (2026-06-23)
- **내용**: 비디오 재생 상태가 활성화되어 있는 동안 고부하의 VAD extraction 백그라운드 연산이 ProMotion(120Hz) 재생 메인 렌더링 루프를 간섭하여 화면 hitch 및 스터터 현상을 유발하는 병목에 대해 `유진`, `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 미디어 로드 완료 또는 VAD 설정 온/오프 토글 시점에 `startWaveformSpeechRegionLoad`가 즉시 실행되는데, 현재 비디오가 재생 중인지(`isPlaying == true`)를 전혀 체크하지 않고 VAD extraction task를 대량 큐업하여 코어 연산 자원을 선점하는 오동작 메커니즘을 식별했습니다. (2) ProMotion 120프레임 드로잉 스케줄러와 백그라운드 오디오 디코딩/추출이 겹쳐 렌더 지연이 강하게 걸리는 것을 파악했습니다.
  - **최적화 대책**: (1) VAD extraction 로드 진입 시 `isPlaying`이 `true`라면 작업을 물리적으로 실행 대기(defer) 상태로 펜딩시키고, (2) 재생 일시정지(`isPlaying == false`)되는 시점에 대기 중인 VAD extraction 요청을 백그라운드 우선순위로 일괄 스케줄링하여 재생 품질 간섭을 무조건 차단하는 큐잉 구조를 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_vad_playback_contention_defer_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_vad_playback_contention_defer_20260623.md)

## 🔍 82. 타임라인 스크롤 및 재생 중 스팸 로깅으로 인한 ProMotion 120Hz 렌더링 프레임 드랍 완화 분석 (2026-06-23)
- **내용**: 타임라인 드래그나 재생 진행 시 발생하는 과도한 Automation Logger I/O 연산과 이로 인한 Metal 렌더링 프레임 끊김 현상에 대해 `유진`, `서린` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayView`의 `logBoundaryTargetSnapshot` 내에서 디바이스 진단 및 테스팅 로깅을 위한 `geometrySignature`를 조합할 때, 실시간 스크롤 및 비디오 재생에 따라 매 프레임 수치 변경이 일어나는 변수인 `packet.layout.contentOffsetX`를 조합 문자열에 결합한 결함을 규명했습니다. (2) 이 실시간 변동 때문에 중복 로깅을 스로틀링하는 `boundaryTargetSnapshotThrottle` 필터가 무효화되어 매 프레임 AutomationLogger의 파일 IO 시스템 쓰기가 중복 폭주하고 화면 주사율이 떨어지는 병목이 있었음을 파악했습니다.
  - **최적화 대책**: (1) `geometrySignature` 조합 항목에서 `contentOffsetX` 및 실시간 물리 좌표를 원천 배제하여 고정 signature를 유지하고, (2) 재생 중 또는 드래그 이동 활성화 기간에는 로깅 발행을 펜딩시켰다가 움직임이 완전히 멈췄을 때 최종 1회 기록하는 디바운싱(Debounce) 적용 설계를 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_log_throttling_bottleneck_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_log_throttling_bottleneck_20260623.md)

---

## 🔍 81. 플레이헤드 핸들 첫 탭/누름 후 드래그 반대 방향 튐(Inverse Movement) 원인 분석 (2026-06-23)
- **내용**: 플레이헤드 핸들 조작 시 첫 탭/터치 직후 드래그가 반대 방향으로 튀는 현상에 대해, `TimelineInputOverlayView`, `TimelineViewportCanvas`, `TimelineInputRouter` 내의 초동 앵커(Anchor) 계산 및 부호(Sign) 매핑 결함 원인을 `한결` 관점으로 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayView`를 `.content` 좌표계 플래그로 띄우면서, 실제 터치 위치는 뷰포트 로컬 좌표로 전송되는 공간 불일치(Space Mismatch) 결함을 규명했습니다. (2) `TimelineInputOverlayPlayheadRoutingPolicy`에서 음수인 `contentOffsetX` 오프셋을 역으로 감산(`location.x + contentOffsetX`) 적용하여 플레이헤드가 좌측(역방향)으로 튀었음을 확인했습니다. (3) 또한 트랙패드 드래그와 달리 초동 터치 오프셋을 상쇄(Anchor offset subtract)하는 앵커 상태 저장이 누락되어 탭 시작 시 핸들 가장자리를 터치하면 순간이동하는 현상(Snap Jump)이 복합적으로 나타났음을 규명했습니다.
  - **최적화 대책**: (1) `coordinateSpace`를 `.viewport`로 정합성 일치를 시키거나, (2) `SubtitleFrameTrackView` 수준에 `inputOverlayPlayheadTouchOffsetX` 임시 상태 앵커를 추가하여 드래그 중 감산 보정하는 패치 방향을 제시(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playhead_handle_first_touch_inverse_movement_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playhead_handle_first_touch_inverse_movement_20260623.md)

## 🔍 80. optimize.md 성능 최적화 문서 축약(Trim) 계획 및 검증 경계 리뷰 (2026-06-23)
- **내용**: `optimize.md`를 완료 이력 제거 및 남은 Metal/default-switch/실기기 재검증 요건 위주로 축약할 때 발생 가능한 false-confidence 리스크와 반드시 유지해야 하는 검증 경계를 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 이미 구현/패치된 내역과 기각된 기법들(shader pre-warm, direct draw work, vertex normalization 등)의 기록을 전부 삭제할 경우, 타 작업자나 에이전트가 동일한 한계가 있는 접근법을 무모하게 재시도하여 회귀를 유발하거나 오판(False Confidence)하는 위험이 있음을 확인했습니다. (2) 각 단계의 성능 원점 기준(`.xcresult` 매칭 기록)이 유실되면 후속 성능 튜닝 시의 참조점을 잃게 됨을 식별했습니다.
  - **최적화 대책**: (1) Metal default switch를 결정하는 10대 절대적 기준인 `Default Switch Gates`와 뷰/입력 비정상 동작 시의 `Rollback & Fallback Protocol`은 문서 내에 그대로 유지해야 하며, (2) 시뮬레이터 0-drop이 실기기 120Hz/Pencil 감도 보증을 대체하지 않는다는 검증 경계(Proof Boundary)를 남기고, (3) 완료 상세 이력은 `docs/waste_action_item.md`나 `docs/complete_action_item.md` 등으로 아카이브하여 안전하게 이관 보존할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_md_trim_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_md_trim_20260623.md)

## 🔍 79. Metal 백그라운드/포그라운드 전환(Background/Foreground Cycling) 안정성 검증 설계 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 Default Switch Gates 중 background/foreground cycling Metal stability proof를 시뮬레이터 UITest로 구현할 때의 Over-assertion 방지, False Confidence 방지 대책 및 실기기 검증 경계를 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 백그라운드 전환 시 디코더 정지 지연 및 스레드 스케줄링 변수로 플레이헤드 프레임이 미세하게(±1~3프레임) 어긋날 수 있어, 정밀 타임스탬프를 절대값으로 매칭(Over-assertion)하면 Flaky Test가 유발됨을 지적했습니다. (2) 시뮬레이터에서는 macOS GPU 자원 할당 정책 상 iOS 실기기의 GPU 자원 회수(Resource Eviction) 및 suspend 실행 제한을 완전히 에뮬레이션하지 못하므로, 시뮬레이터 UITest 패스 결과를 크래시 안전성 보증(False Confidence)으로 착각하지 않아야 합니다. (3) 뷰 복귀 시 SwiftUI 2-pass layout으로 인한 `TimelineInputOverlayView` 재마운트 시 인스턴스 주소는 바뀔 수 있으므로, 기능적 동작 생존 여부만을 입증해야 합니다.
  - **최적화 대책**: (1) `press(.home)` 후 복귀 시 재생 정지 및 대략적인 프레임 범위 수렴만을 검증하고, (2) 복귀 후 타임라인 영역 가상 드래그(±50px)를 통해 `timeline_input_overlay_sample` 로그가 정상 검출(`capture_decision == "capture"`)되는지 확인하여 입력 라우터 생존성을 검증하며, (3) 백그라운드 상태의 GPU 메모리 누수 및 Core Animation 프레젠테이션 레이스는 실기기 Instruments(Leaks & GPU trace) 검증 UUID 링크를 필수 게이트로 상향할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_background_foreground_stability_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_background_foreground_stability_20260623.md)

## 🔍 78. 다수 자막 노출 시 핀치 줌인/줌아웃(Zoom In/Out) 시뮬레이터 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 줌 시나리오 중 다수 자막 세그먼트가 화면에 표시된 상태의 zoom in/out 시뮬레이터 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 다수 자막 노출 시의 줌인/줌아웃은 단순 캔버스 조작과 달리 자막 가로 크기 변화에 맞춰 내부 텍스트 노출 여부(`shouldRenderTimelineText`)가 매 프레임 재평가되어 SwiftUI 자막 텍스트 뷰 노드의 실시간 Mount/Unmount와 무효화(Layout Churn) 부하가 매우 크며, 모든 버텍스 좌표의 가로 오프셋이 비선형적으로 재계산되므로 GPU 버텍스 버퍼 교체 및 렌더 렉 감지에 효과적임을 확인했습니다. (2) 그러나 특정 줌 상태 자막 너비를 절대값 상수로 비교(Over-assertion)하면 기기 비율별 픽셀 오차로 인해 Flaky Test가 유발되며, 단순히 앱 생존 여부만 판단하는 것(Under-assertion)은 줌인 시 텍스트 영역 렌더링 정지 오류(Freeze Viewport)나 줌아웃 시 과도하게 잔존하는 접근성 포커스 노드 누수를 탐지하지 못함을 식별했습니다.
  - **최적화 대책**: (1) 최대/최소 줌 시 자막 텍스트 뷰의 마운트 개수 변화율 비율 검증(`Content Render Visibility Bounds Assert`)과 줌 스케일링 계수의 비선형 Bounds 범위 안전 검증 및 VAD 프리미티브 렌더 상태 조회를 결합하고, (2) 이 시뮬레이터 합격 결과가 실기기 검증 게이트를 대체하지 않음을 명시하며, (3) Instruments Allocations Leaks UUID 기록을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_zoom_many_segments_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_zoom_many_segments_proof_20260623.md)

## 🔍 77. Metal 웨이브폼 스크럽(Waveform Scrub) 20회 반복 조작 시뮬레이터 Smoke 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행하는 오디오 웨이브폼 스크럽(Waveform Scrub) 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 웨이브폼 스크럽은 단순 글로벌 캔버스 스크럽과 달리 플레이헤드 이동에 맞춰 `DetailedWaveformColumnMemo` 캐시 대량 룩업 및 가시 영역 밖의 파형 컬럼 피크 데이터 렌더 버퍼 매핑/텍스처 업로드 비용이 극대화되고, VAD 스피치 영역 오버레이 반투명 블렌딩 연산이 겹쳐 Metal 드로우 콜 부하가 가장 큰 비주얼 렌더 패스임을 파악했습니다. (2) 그러나 힛트율의 100% exact 일치나 스크럽 최종 프레임의 오차 없는 고정을 강하게 Assert(Over-assertion)하면 Flaky Test가 쉽게 유발되며, 반대로 단순히 크래시 무/리프레시 유만 검증하는 것(Under-assertion)은 파형이 공백으로 렌더링되거나 캐시 룩업 실패로 CPU를 과다 점유하는 병목을 탐지하지 못함을 식별했습니다.
  - **최적화 대책**: (1) 스크럽 후 플레이헤드 프레임 이동량 변위 검증(`Playback/Scrub Frame Shift Assert`)과 캐시 힛트율을 범위로 체크하는 유연한 Assert(`Hit Rate Bounds Assert >= 90%`) 및 VAD 렌더 프리미티브 드로우 콜 정합성 감시를 결합하고, (2) 이 시뮬레이터 합격 결과가 실기기 검증 게이트를 대체하지 않음을 명시하며, (3) Instruments Allocations 및 GPU Leaks UUID 기록을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_waveform_scrub_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_waveform_scrub_20_repetition_proof_20260623.md)

## 🔍 76. Metal 자막 세그먼트 이동(Segment Move) 20회 반복 조작 시뮬레이터 Smoke 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행하는 자막 세그먼트 이동(Segment Move) 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 세그먼트 이동 조작은 단순 캔버스 스크럽이나 경계 조절과 달리 타임라인의 자막 순서 재정렬(Reorder) 혹은 덮어쓰기(Overwrite)를 동반하여, 드래그 시 삽입 포인터 가이드(`InsertionCursorView`)가 실시간 신설/파괴되는 레이아웃 인스턴스화 오버헤드가 극도로 크며, 20회 조작 동안 20번의 Undo 히스토리가 연속적으로 스택에 축적되어 메모리 참조 누수(Memory Leak)를 검증하는 데 효과적임을 확인했습니다. (2) 그러나 인위적인 가상 드래그 직선 궤적으로 인해 실기기 Apple Pencil의 120Hz 고주파 micro-jitter 입력 신호 병목을 탐지할 수 없고, macOS 하드웨어 에뮬레이션 왜곡에 의해 디스플레이 스로틀링이나 실기기 발열에 따른 프레임 드롭(hitch)을 가려버리는 False Confidence(거짓 확신)를 유발함을 식별했습니다.
  - **최적화 대책**: (1) 자막 이동 후 최종 인덱스 배열의 전후 순서 정합성(`Sequence ID Assert`)과 드래그 중인 가이드 라인의 렌더링 검증 및 20회의 Undo Stack 크기 일치 검증을 Assertion에 결합하고, (2) 이 시뮬레이터 반복 성공 결과가 실기기 검증 게이트를 대체할 수 없음을 명시하며, (3) Instruments Leaks UUID 및 Apple Pencil 수동 검증 합격 증명서 기록을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_segment_move_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_segment_move_20_repetition_proof_20260623.md)

## 🔍 75. Metal 다이아몬드 핸들 20회 반복 조작 시뮬레이터 Smoke 테스트 및 검증 설계 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행 가능한 다이아몬드 핸들 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 검증/Assertion 설계 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 다이아몬드 조작(`.pairedBoundary`)은 단일 화살표 조작과 달리 양측 자막의 `endFrame` 및 `startFrame`을 동시에 동기 Mutation 시키므로 두 자막 영역의 동시 무효화 및 redraw 부하(약 2배)가 가중되어, 렌더 패킷 재생성 자원 누수 감지에 더욱 유효한 검증임을 파악했습니다. (2) 그러나 Exact pixel 단위 오프셋 일치 등 너무 과도한 Assertion(Over-assertion)을 적용하면 기기 스케일이나 반올림 오차에 의해 Flaky Test가 유발될 위험이 있고, 반대로 단순히 크래시 유무만 판정하는 약한 Assertion(Under-assertion)은 내부 데이터가 갱신되지 않는 Silent Failure 및 힛테스트 변색(제스처 이탈)을 감지하지 못함을 식별했습니다.
  - **최적화 대책**: (1) 20회 다이아몬드 조작 완료 후 양측 경계 프레임 변위 변경량의 범위 검증(`Delta Range Assert`)과 제스처 타겟 고정 유지 감시(`Active Drag Phase Assert`)를 Assertion 설계에 가미하고, (2) 이 시뮬레이터 성공 결과가 실기기 검증 게이트를 대체할 수 없음을 명시하며, (3) Instruments Allocations Leaks UUID 및 Apple Pencil Robustness Verification 필드를 `docs/test_result.md`에 유지할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_diamond_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_diamond_20_repetition_proof_20260623.md)

## 🔍 74. Metal Boundary Handle 20회 반복 조작 시뮬레이터 Smoke 테스트 리스크 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 수행하는 boundary-handle 20회 반복 조작 UITest smoke 추가 계획에 대해 false-confidence 리스크를 진단하고 문서화 검증 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) boundary-handle의 20회 반복 조작은 단순 캔버스 스크럽과 달리 실시간 모델 갱신 및 ZStack 뷰 리마운트에 따른 버텍스 메모리 누수나 키보드 잠금/해제 카운터 엇박자 타이밍 버그를 가려내는 데 효과적인 검증 가치가 있음을 확인했습니다. (2) 그러나 시뮬레이터 가상 드래그의 인위적인 직선 궤적으로 인해 실기기 Apple Pencil에서 유입되는 120Hz 고주파 micro-jitter 입력 신호 병목을 탐지할 수 없고, macOS 하드웨어 가속에 기인하여 뷰 파괴/재설치(dismantle) 타이밍 지연으로 인한 실기기 키보드 락 유실(레이스 컨디션)을 가려버리는 False Confidence(거짓 확신)를 유발함을 식별했습니다.
  - **최적화 대책**: (1) 시뮬레이터 반복 테스트 성공이 실기기 검증 게이트를 대체하지 않음을 문서에 명시하고, (2) 20회 드래그 직후 Instruments Allocations/Leaks를 프로파일링하여 메모리 누수 없음(Zero-leak)을 보여주는 UUID 링크를 `docs/test_result.md`에 첨부하도록 의무화하며, (3) 펜슬의 첫 contact 후 발생하는 micro-slip 현상에도 boundary behavior가 오동작 없이 정상 판정됨을 보증하는 Apple Pencil 검증 항목을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_boundary_handle_20_repetition_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_boundary_handle_20_repetition_proof_20260623.md)

## 🔍 73. 13인치 Boundary Handle 드래그 시 키보드 조기 닫힘(keyboard_hide) 회귀 분석 (2026-06-23)
- **내용**: `optimize.md` 상의 13인치 boundary handle 조작 중 `keyboard_hide` 카운트가 `0 -> 2`로 증가하는 회귀 버그에 대해, `TimelineInputOverlayView`, `SubtitleFrameTrackView`, `EditorCanvasView` 간의 아키텍처 및 상태 오너십(State Ownership) 관점으로 원인을 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 드래그 진행 중 자막 경계의 변경이 데이터 모델에 반영되면서 상위 뷰가 갱신될 때, `SubtitleFrameTrackView`가 다시 렌더링되면서 로컬 임시 상태인 `@State private var inputOverlayBoundaryPreservesKeyboard`가 초기값(`false`)으로 리셋되는 데이터 상태 손실(State Loss) 결함을 규명했습니다. (2) 레이아웃 무효화 범위가 넓은 13인치 기기에서 뷰 갱신 주기에 따라 `TimelineInputOverlayView`가 파괴되고 새로 마운트될 때, `dismantleUIView` 혹은 일시적 분리(`window == nil`)에 의해 `cancelActiveTouch`가 강제 트리거되어 `.cancelled` 이벤트를 송출함으로써 키보드가 짝 맞추기 전에 언락되는 현상을 확인했습니다.
  - **최적화 대책**: (1) 임시 키보드 보존 플래그 상태들을 뷰 계층이 아닌 외부의 영속적인 `ContentViewModel` 혹은 컨텍스트 레이어로 격리 승격(State Promotion)시키거나, (2) `TimelineInputOverlayView`의 dismantle/cancel 터치 리셋 시점에 즉각 종료 콜백을 던지지 않고 약 100ms 내외의 디바운스 가드(Late Resign Shield Delay)를 삽입할 것을 제안(Adopt with modifications)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_handle_keyboard_hide_20260623.md)

## 🔍 72. Metal Default 후보 20회 반복 스크럽 UITest 및 검증 문서화 기준 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 반복 드래그 검증 중 시뮬레이터에서 1차 수행 가능한 global-canvas 20회 반복 스크럽 UITest 추가 계획에 대해 false-confidence 리스크를 진단하고 문서화 검증 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 시뮬레이터의 20회 반복 스크럽은 Metal 버퍼 메모리 누수 및 GPU 커맨드 포화로 인한 크래시, 시간에 따른 성능 누적 저하 등의 자원 고갈(Resource Starvation)을 조기 감지하는 목적에서 높은 실용성이 있음을 확인했습니다. (2) 그러나 인위적인 직선형 가상 궤적 드래그로 인해 Apple Pencil 사용 시 수집되는 120Hz 고주파 micro-jitter 입력 이벤트 병목을 탐지할 수 없고, macOS 하드웨어 에뮬레이션 성능에 기인하여 디스플레이 스로틀링이나 발열로 인한 프레임 드롭(hitch) 발생을 감추는 등 심각한 False Confidence(거짓 확신)를 낳는 것을 확인했습니다.
  - **최적화 대책**: (1) 시뮬레이터의 20회 반복 성공이 실기기 검증 게이트를 대체하거나 충족하지 않음을 문서에 못 박고, (2) Instruments Allocations/Leaks 프로파일링을 통해 MTKView의 GPU 버퍼 및 힙 메모리 잔여가 없음을 보여주는 캡처 증거(UUID) 링크를 `docs/test_result.md`에 의무 명기하며, (3) Apple Pencil 연속 드래그 적합성 증명(`Pencil Jitter Robustness Verification`) 라인을 기재할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_default_repeated_drag_proof_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_default_repeated_drag_proof_20260623.md)

## 🔍 71. Metal Default 후보 touch/drag proof 및 실기기 검증 기준 리뷰 (2026-06-23)
- **내용**: `optimize.md` 상의 Metal default 활성화 조건 중 touch/drag proof에 대해 현재 시뮬레이터 UITest smoke가 충분히 주는 신뢰 범위와, 실기기/Apple Pencil 환경에서의 false-confidence 리스크를 진단하고 검증 기준을 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 시뮬레이터 UITest 스모크는 제스처 캡처/라우팅 정확도와 상태 머신의 정합성, 드래그 드롭 후 모델 Mutation 반영 여부 등의 논리적 결합도를 신뢰도 있게 입증하고 있음을 확인했습니다. (2) 그러나 120Hz ProMotion 주사율 하의 터치 및 Apple Pencil 고해상도 입력 신호에서 오는 micro-jitter, 펜슬 접촉 첫 16.7ms 내 초동 레이턴시, 실제 손가락 조작 반경 감도(proximity margin) 등은 시뮬레이터 가상 드래그 테스트만으로 보증할 수 없으며, 이를 시뮬레이터 통과만으로 합격 처리하면 실제 사용 시 뚝뚝 끊기는 반응성을 은폐하는 False Confidence(거짓 확신)를 유발함을 식별했습니다.
  - **최적화 대책**: (1) `docs/test_result.md`에 시뮬레이터 결과와 실기기/Apple Pencil 검증 결과를 라인 단위로 엄격히 독립 분리하여 기록하고, (2) 시뮬레이터 UITest에 드래그 좌표 값을 인위적으로 ±5px 내외로 변조(變造)하여 감도의 Robustness를 교차 검증하는 proximity jitter 증명을 기재하며, (3) Instruments trace 델타 수치 및 실기기 screen recording proof(UUID) 링크 첨부를 필수 게이트로 상향할 것을 제안(Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_touch_drag_proof_gate_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_touch_drag_proof_gate_20260623.md)

## 🔍 70. playback_active_subtitle_synced 진단 로깅 게이팅 및 최적화 리뷰 (2026-06-23)
- **내용**: `playback_active_subtitle_synced` 로깅 자체를 `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS` 플래그 뒤로 게이팅하고 60초 재생 성능 측정에 미치는 영향 및 리스크를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 로깅 자체를 숨기면 성능 측정 중 노이즈는 제로화될 수 있으나, 재생 중 싱크 어긋남 등 실제 동기화 오류 발생 시 I/O 및 진단 증거가 유실(Lost QA Evidence)되는 중대한 결함이 있음을 파악했습니다. (2) `TaptionUITests` 및 단위 테스트에서 이 로깅을 기반으로 동작 정합성 Assert를 걸어 검증하고 있기 때문에, 플래그를 꺼둔 상태에서는 테스트가 통과되지 않거나 갱신 여부를 확인할 수 없는 문제(False Confidence)가 발생함을 지적했습니다.
  - **최적화 대책**: 기능적 통합 테스트나 QA 환경 감지(XCTestConfiguration 등) 시에는 플래그 상태와 무관하게 로깅이 자동으로 활성화(Bypass)되도록 동적 가드를 설계하고, 성능 계측(Metric Lane)과 기능 검증(QA Lane) 파이프라인을 분리하여 운영할 것을 제안(Modify-Adopt)했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_active_subtitle_synced_gating_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_active_subtitle_synced_gating_20260623.md)

## 🔍 69. SegmentTimelineBlockView Equatable 최적화 제안 리스크 리뷰 (2026-06-23)
- **내용**: `SegmentTimelineBlockView`를 `EquatableView` / `.equatable()`로 래핑하여 타임라인 렌더링 성능을 개선하려는 패치 후보의 타당성을 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 내부 `@State` 기반의 자막 포커스 및 `draftText` 편집 커밋 생명주기가 뷰 캐싱으로 인해 외부 포커스 트리거(`focusedEditingSegmentID`) 상태 변경을 감지하지 못해 데이터 커밋 유실 위험이 존재함을 파악했습니다. (2) 타임라인 드래그/패닝/스크롤 및 줌 시, 뷰는 `contentStartX`, `displayWidth` 등 다수의 실시간 기하학적 파라미터 변화에 의존하며, 이를 비교에 포함하면 캐싱 히트율이 0%에 수렴하고 무시하면 자막 위치가 화면에 고정되는 렉(layout desync)이 유발됨을 규명했습니다. (3) `@Environment(\.editorInterfaceSettings)` 변경이 SwiftUI `EquatableView` 갱신을 트리거하지 못해 다크모드/설정 미반영 오류가 예상되며, 자막 추가 및 접근성 정보 업데이트가 즉각 갱신되지 못함을 식별했습니다.
  - **최적화 대책**: Equatable 래핑은 UI/UX 및 데이터 무결성 회귀 리스크가 극히 높으므로 **전면 Reject**를 권고하며, Metal 단에서의 dynamic vertex buffer 재사용 최적화 또는 가시 영역 외부 타일에 대한 View-recycling 방식으로 접근해야 함을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_segment_timeline_block_equatable_20260623.md)

## 🔍 68. Playback Active Subtitle Sync 진단 전용 필드 패치 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS` 플래그 활성화 시 `playback_active_subtitle_synced` 이벤트에 진단용 필드(`sync_elapsed_ms`, `timeline_state_elapsed_ms`, `selection_changed`, `used_indexed_entry`)를 추가하는 패치의 타당성을 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 진단 필드 추가 코드가 디버그 피처 플래그 하에서만 런타임 분기되어 컴파일되므로 프로덕션 릴리즈 빌드 오버헤드는 영(Zero)에 수렴함을 확인했습니다. (2) 미세 런타임 지터(jitter) 방지를 위해 플래그 활성화 시점에만 초소형 델타 연산을 수행하도록 제한을 제안했습니다. (3) 11인치/13인치 60s metric 분석 결과, active sync 룩업의 인덱스 캐싱 최적화 완료 후에도 frame 900 자막 진입점에서 여전히 spikes가 발생하는 원인은 pure lookup 병목이 아니며, SwiftUI `selectedSubtitleID` publish 무효화 및 `GeometryReader` preference measurement fanout이 실질적 주범임을 규명했습니다.
  - **최적화 대책**: 진단 필드를 물리 탑재하여 계측 정밀도를 확보하고, 차기 패치 타겟으로 `TimelinePlayheadView` 내 `PlayheadSubtitleWidget` 의 재생 중 GeometryReader update 우회/static 캐싱 패치로 이행할 것을 권장했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_active_sync_diagnostic_fields_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_active_sync_diagnostic_fields_20260623.md)

## 🔍 67. PlaybackResourceSampler CPU 델타 기반 추정 최적화 리뷰 (2026-06-23)
- **내용**: `PlaybackResourceSampler.processCPUPercent` 에서 성능 메트릭 수집 시 발생하는 CPU 오버헤드(스레드 전체 순회 루프 및 시스템 콜 다중 호출)를 개선하기 위해, Mach `TASK_ABSOLUTETIME_INFO` 델타 기반 CPU 추정치로 교체하는 패치 제안에 대하여 리스크 및 검증 방안을 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 기존의 `task_threads`를 통한 모든 스레드 루프 순회와 각 스레드별 `thread_info` 시스템 콜 호출은 비디오 재생 시 수십 개의 스레드로 인해 메인 스레드에 micro-hitch(1~3ms)를 빈번하게 유발하는 문제를 파악했습니다. (2) 단일 Mach API(`task_info` - `TASK_ABSOLUTETIME_INFO`) 호출을 통해 전체 CPU 절대 시간을 획득하여 델타 계산으로 추정하는 방식이 훨씬 경제적이고 안전함을 입증했습니다. (3) 델타 계산 시 스레드 경합(Race Condition) 및 sequential call에 의한 Division-by-Zero, peak 둔화(Smoothing) 현상 등의 한계와 리스크를 식별했습니다.
  - **최적화 대책**: (1) 멀티스레드 동시 호출에 안전하도록 Lock 보호 장치를 가미하고, (2) $\Delta t < 0.1\text{초}$ 인 미세 주기의 델타 계산 시 clamping/guard 로직을 필수 탑재하며, (3) 멀티코어 합산 스케일링을 기존 단위와 일치시키기 위해 CPU % 변환 단위를 보정하도록 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_resource_sampler_cpu_delta_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_resource_sampler_cpu_delta_20260623.md)

## 🔍 66. 재생 중 Frame 900 자막 진입점 Hitch 해결 차기 패치 분석 (2026-06-23)
- **내용**: `optimize.md` 상의 60초 재생 성능 테스트 중 frame 900(새 자막 진입점)에서 유독 튀는 frame-drop outlier의 병목 원인을 규명하고, UI/UX 및 기능 동작을 전혀 건드리지 않고 성능을 획득할 수 있는 좁고 안전한 최적화 차기 패치 후보를 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 진입 시 `activeSubtitleText` 변경이 일어날 때 `TimelinePlayheadView`의 프리뷰 상자(`PlayheadSubtitleWidget`)에서 글자 크기에 따른 너비를 측정하여 parent 뷰에 전달하기 위해 `GeometryReader`와 `PlayheadWidgetWidthPreferenceKey` Preference를 전파하는 레이아웃 루프가 작동하는 것을 확인했습니다. (2) 이 루프는 parent의 `@State measuredSubtitleWidth`를 갱신시켜 한 프레임 내에 SwiftUI의 2-pass layout/redraw를 강제하여 병목을 극대화합니다.
  - **최적화 대책**: 재생 중(`isPlaying == true`)일 때는 실시간 dynamic 너비 측정을 건너뛰고 static 가상 너비(예: 글자 수 비례 추정치)를 뷰포트 내에 고정하거나, 마지막 idle 상태의 측정 너비를 재사용하는 우회 정책을 제안했습니다. 이로써 텍스트 변경 프레임에서의 preference-based layout 루프를 완전히 가둡니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_frame_900_entry_hitch_next_patch_20260623.md)

## 🔍 65. 일반 재생 중 editorMode.selectedSubtitleID 동기화 우회 타당성 리뷰 (2026-06-23)
- **내용**: 일반 재생(normal playback) 중 `editorMode = .normal(selectedID:)` 변경을 생략하고 우회하는 최적화 패치(selectedSubtitleID fast path)의 타당성 및 리스크 요인을 `한결` 관점으로 진단하고 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 재생 중 `@Published var selectedSubtitleID`가 갱신되어 1차 무효화가 일어날 때, `handleSelectedSubtitleIDChange`에서 `@State var editorMode`를 `.normal(selectedID:)`로 한 번 더 재설정하는 2차 무효화(이중 뷰 갱신) 흐름이 CPU 오버헤드를 유발함을 규명했습니다. (2) 그러나 이 동기화를 우회하면, 재생 중에 사용자가 특정 행을 탭하여 즉시 편집 모드로 진입하거나 Magic Keyboard 단축키/화살표 네비게이션 시 stale `selectedSubtitleID`를 기준으로 획득 대상이 결정되어 **오작동(editing target mismatch)**이 발생하게 됩니다. (3) 또한 재생 정지 후 텍스트 편집 포커스 복원 시 재생 시작 시점으로 복원 지점이 롤백되는 버그가 발생합니다.
  - **최적화 대책**: 재생 중에는 `editorMode` 변경을 스킵하되 재생이 정지되거나 편집에 진입하는 시점에만 늦은 바인딩(Late Binding)으로 상태를 강제 싱크하는 구조가 수반되지 않으면 도입을 **보류(Reject)**해야 한다고 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md)

## 🔍 64. 재생 중 Frame 900 자막 진입점 Hitch 분석 및 최적화 리뷰 (2026-06-23)
- **내용**: 60초 재생 성능 테스트 중 frame 900 부근(새 자막 진입점)에서 발생하는 frame-drop outlier의 병목 원인(`VideoPlayerPanelView`/`StyledSubtitleTextView`의 2-pass layout, `selectedSubtitleID` publish 등)을 조사하고, 안전한 최소 패치 후보와 False-Confidence 리스크를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 자막 없는 구간에서 자막 구간(frame 900)으로 진입 시 `StyledSubtitleTextView`가 새로 렌더링되는데, 이때 개별 라인의 너비를 측정하기 위해 `GeometryReader`와 `SubtitleLineWidthPreferenceKey`를 거쳐 `@State` 값을 업데이트하는 2-pass layout 무효화 루프가 발생함을 규명했습니다. (2) 플레이헤드에 맞춰 `selectedSubtitleID`가 변경(publish)되면서 전체 에디터 캔버스 하위 뷰들이 한꺼번에 무효화되어 CPU 부하를 발생시킴을 확인했습니다.
  - **최적화 대책**: (1) 배경 너비가 `.fit`인 경우에만 `GeometryReader` 측정을 수행하도록 가드를 치는 Conditional GeometryReader Guard, (2) 재생 중 불필요한 `selectedSubtitleID` publish 차단, (3) 자막 텍스트 갱신 시 `disablesAnimations = true` 트랜잭션을 적용해 UI 레이아웃 무효화 파급을 가두는 방법 등을 제안했습니다.
  - **덱스 판정**: 검토 대기.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_frame_900_subtitle_entry_hitch_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_frame_900_subtitle_entry_hitch_20260623.md)

## 🔍 63. 재생 중 Active Subtitle 전환 및 스크롤 퍼블리시 비용 리뷰 (2026-06-23)
- **내용**: 재생 중 active subtitle 전환/selected/editing sync publish가 11/13인치 Metal default-candidate frame-drop outlier(프레임 드롭 스파이크)를 만드는지 조사하고, 관련 owner 파일과 가장 안전한 좁은(smallest safe) 패치 후보를 찾아 분석했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `activeSubtitleID` 변경 시 `SubtitleEditorPanelView`에서 `scrollTo(id: newValue, animated: true)` 애니메이션이 강제 트리거되는 것을 확인했습니다. 이는 비디오 재생 및 메인 스레드 스케줄링 시점에 SwiftUI offset interpolation 연산 오버헤드를 유발하여 디스플레이 주기에 프레임을 드롭하는 주원인으로 분석되었습니다. (2) active 자막 전환에 맞춰 전체 패널이 무효화되고 텍스트 포커스가 리빌드되어 CPU 연산량이 튀는 현상을 파악했습니다.
  - **최적화 대책**: (1) 재생이 켜진 상태(`isPlaying == true`)에서는 애니메이션을 생략하고 즉시 snap하도록 처리하는 Playback-aware Animation Clamping, (2) 대상 자막이 이미 visible 범위 내에 있거나 이동량이 적을 때 scroll 명령을 차단하는 Viewport Proximity Guard, (3) activeSubtitleID 퍼블리시 단에서 무효화 빈도를 프레임 단위로 디바운스/병합하는 Publish Debouncing 등을 제안했습니다.
  - **덱스 판정**: 수정 채택. 재생 중 active subtitle 전환/퍼블리시 비용이 default-candidate outlier의 유력 owner라는 진단은 채택했습니다. 다만 `SubtitleEditorPanelView`의 playback-aware animation clamping은 재생 중 패널 움직임을 즉시 snap으로 바꿀 수 있어 UI/UX 불변 원칙상 이번 패치에서는 보류했습니다. 대신 `ContentViewModel`의 active subtitle/text 조회를 timeline cache의 `PlaybackSubtitleRangeIndex`와 `displayedSubtitleIndexByID`로 전환하고, playback sync에서 ordered range의 `activeEntry`를 재사용해 선형 검색/중복 lookup을 줄였습니다. Focused test 통과 후 default-candidate 60초 metric은 11-inch CPU p95 `57.1 -> 51.9`, frame-drop p95 `78.43ms -> 71.07ms`, drop `1 -> 1`; 13-inch CPU p95 `57.9 -> 56.1`, frame-drop p95 `237.61ms -> 124.02ms`, drop `4 -> 2`로 개선됐지만 Metal default switch gate는 계속 미통과입니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_playback_active_subtitle_transition_publish_cost_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_playback_active_subtitle_transition_publish_cost_20260623.md)

## 🔍 62. Metal No-Ad 60초 재생 메트릭 잔여 Frame Drops 리뷰 (2026-06-23)
- **내용**: 60초 Metal 재생 성능 테스트 시 11인치 3 drops, 13인치 8 drops로 타겟 기준에 미달하는 병목 원인(재생 클럭, 백그라운드 VAD/파형 연산, 메트릭 하네스 웜업, 메탈 드로우 루프)을 구분하고, 3가지 안전한 패치 후보와 False Confidence 리스크를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 재생 시작 극초반 1~2초 내에 MTLRenderPipelineState 컴파일(Metal 셰이더 빌드) 랙이 발생해 2~3 drop을 일으키는 Harness Warmup 병목이 주원인임을 식별했습니다. (2) 타임라인 스크롤/재생 시 백그라운드 파형 연산 및 WebRTC VAD 스레드가 메인 스레드 displayLink 스케줄링 자원을 침식(Thread pool starvation)하여 드롭을 일으킬 가능성을 확인했습니다. (3) 시뮬레이터 displayLink 갱신 지터 노이즈 가능성을 확인했습니다.
  - **최적화 대책**: (1) `makeUIView` 시점에 Metal 셰이더를 사전 빌드하여 첫 렌더 랙을 가드하는 Shader Pre-warming, (2) 파형/VAD 피크 연산 스레드의 GCD QoS를 `.background`로 낮춰 렌더링 스레드 CPU 우선순위를 보장하는 Thread QoS Demotion, (3) UI Test 웜업 구간(초반 2초)을 계측에서 제외하여 노이즈를 필터링하는 Harvester Warmup Exclusion 등을 제안했습니다.
  - **덱스 판정**: 수정 채택. `AISS_TIMELINE_UIKIT_INPUT_OVERLAY`가 꺼진 Metal baseline metric에서는 overlay-only boundary input target을 만들 필요가 없으므로 `SubtitleFrameTrackView`에서 해당 계산을 건너뛰게 했습니다. 이로써 13-inch no-ad metric은 CPU p95/drop count가 `61.4/drop8 -> 56.5/drop4`로 개선됐고, 11-inch는 CPU p95 `53.4`, drop `0`으로 회복했습니다. 반면 Metal pipeline prewarm 실험은 13-inch metric을 CPU p95 `57.1`, drop `7`로 악화시켜 즉시 되돌렸습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_no_ad_60s_metric_remaining_frame_drops_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_no_ad_60s_metric_remaining_frame_drops_20260623.md)

## 🔍 61. 13인치 Metal 재생 메트릭 회귀 리뷰 (2026-06-23)
- **내용**: SwiftUI boundary handles 하드 언마운트 패치 이후, Metal 전용 60초 재생 스크러빙 테스트 하에 13인치 CPU p95 70.7%, frame-drop p95 20.55ms/drop 12로 회귀한 현상을 분석하고, 3가지 안전한 최적화 패치와 False Confidence 테스트 리스크를 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 핸들이 제거되었으나 뷰 바인딩이나 상태 변경에 따라 SwiftUI ZStack 구조 재구성(Layout Invalidation) 오버헤드가 발생하거나, diagnostics 뷰의 매 프레임 무효화 및 `TimelineRenderPacket` 버텍스 재생성 연산 낭비가 겹쳐 CPU 점유율이 70.7%로 상승함을 규명했습니다. (2) 디코더를 비활성화한 시뮬레이터 테스트(`AISS_DISABLE_PLAYER_FOR_UI_TESTS=1`) 결과가 디코더 스레드 경합을 은폐하거나, macOS 호스트 ANGLE 에뮬레이션 오버헤드를 과장하여 가짜 오류(False Alarm) 혹은 가짜 안전(False Confidence)을 낳을 수 있는 테스트 하니스의 한계를 식별했습니다.
  - **최적화 대책**: (1) 패킷 내 플레이헤드 틱을 제외한 자막 기하구조(지오메트리) 불변 시 버텍스 재조립을 건너뛰는 Packet Signature Caching, (2) `TimelineRenderDiagnosticsView`를 프로덕션/테스트 빌드에서 `#if DEBUG` 컴파일 타임 하드 스트리핑, (3) 타임라인 미세 줌/너비 갱신에 픽셀 Clamping/Throttling을 적용해 layoutSubviews 루프 억제 등의 패치 후보를 도출했습니다.
  - **덱스 판정**: 수정 채택. Packet Signature Caching 제안을 `TimelineMetalSurfaceView`의 static-geometry vertex cache로 구현해 playback-only playhead tick에서 static vertex buffer를 재사용하도록 했습니다. Diagnostics compile-time stripping은 계측 UI test 의미를 바꿀 수 있어 보류했고, 대신 metric harness에서 launch interstitial override 보존 및 waveform hitch diagnostics 중복 방지를 반영했습니다. 최신 no-ad Metal-only 60초 metric은 13-inch CPU p95 `70.7 -> 61.4`로 개선됐지만 11-inch drop `3`, 13-inch drop `8`이 남아 Metal default switch는 계속 보류합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_13inch_metal_playback_regression_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_13inch_metal_playback_regression_20260623.md)

## 🔍 60. TimelineInputOverlay Hard-Unmount UI Test Smoke 실패 리뷰 (2026-06-23)
- **내용**: SwiftUI boundary handles를 타임라인 뷰 계층에서 완전히 언마운트(hard-unmount)한 이후, `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`가 accessibility 요소를 찾지 못해 실패하는 문제를 분석하고 진단 로그 좌표 기반 드래그 우회 패치의 위험 요소와 최소 검증 게이트를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `TimelineInputOverlayUIView` diagnostics 로그에 대표 boundary target의 window 좌표를 기록하고 UI Test가 SwiftUI handle 대신 이 로그 좌표를 파싱하여 overlay view 위로 직접 드래그를 수행하는 대안을 수립했습니다. (2) 이 우회 패치가 유발할 수 있는 두 가지 False Confidence(좌표 기하학 오프셋 오차로 테스트는 성공하나 실기기는 터치가 안 되는 현상, 렌더 파이프라인이 멈췄음에도 모델 기준 고정 로그 좌표로 성공 오판하는 현상) 위험을 규명했습니다.
  - **최적화 대책**: (1) viewport coordinate의 UIWindow 좌표 변환 행렬 정확성을 단위 테스트에서 검증하는 Calibration Assert 게이트, (2) 고정 좌표 대신 hit margin Proximity 범위 내에서 미세 지터(+5px, -8px)를 주어 힛테스트 실질적 감도를 검증하는 Hit Target Margin Jitter 게이트, (3) 최종 드래그 완료 후 underlying model의 프레임 변경을 강결합 검증하는 Model Mutation Assertion 게이트 등 3대 최소 검증 게이트를 정의했습니다.
  - **덱스 판정**: 수정 채택. 좌표 기반 UI smoke 자체는 채택했지만, 실제 실패 로그에서 단순 테스트 의존성이 아니라 `TimelineInputRouter`가 playhead를 explicit boundary target보다 먼저 판정하는 문제와 `TimelineInputOverlayUIView.point(inside:)`가 bounds 밖 playhead hit로 아래 overlay가 위 boundary target을 가로채는 문제를 확인했습니다. 이에 따라 boundary target 우선순위, bounds-origin 보정, out-of-bounds playhead steal 방지를 코드로 반영했고, `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`를 SwiftUI handle accessibility 요소 없이 diagnostics snapshot 좌표와 overlay sample로 검증하도록 수정했습니다. 11-inch `/tmp/taption-hardunmount-boundary-11-final.xcresult` 및 13-inch `/tmp/taption-hardunmount-boundary-13b.xcresult`에서 smoke 통과를 확인했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_TimelineInputOverlay_hard_unmount_smoke_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_TimelineInputOverlay_hard_unmount_smoke_20260623.md)

## 🔍 59. Metal UIKit Overlay 하에서 SwiftUI Boundary Handles Hard-Unmount 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 활성화 및 Metal/Layer 모드 시, SwiftUI `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView`를 뷰 계층에서 완전히 배제(hard-unmount)하는 구조적 최적화의 리스크(fallback, 텍스트 편집, 팝업, 접근성)와 방어책을 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 팝업 배치(`TouchWidgetPopupContainer`)는 개별 SwiftUI 핸들의 geometry가 아닌 전역 뷰포트 기하학에만 의존하므로 hard-unmount로 인한 팝업 배치 오차 리스크는 없음(Zero Risk)을 검증했습니다. (2) 레거시 런타임 폴백과 하향 호환성을 위해 무조건적 제거가 아닌 조건부 unmount 매크로/플래그(`rendersBoundaryHandleChromeInMetal`) 하에 뷰를 인스턴스화해야 함을 도출했습니다. (3) 핸들 unmount 시 터치 전권이 UIKit Overlay로 가므로, `touchesBegan` 시 동기식 `onTouchBegan` 노티를 통해 텍스트 편집기 포커스가 소실(키보드 churn)되는 것을 선제 차단해야 함을 명세했습니다. (4) 자막 블록(`SegmentTimelineBlockView`)이 여전히 접근성 트리에 노출되므로 VoiceOver 등 접근성 훼손도는 극히 낮음(Low Risk)을 확인했습니다.
  - **검증 게이트**: 핸들 unmount 후 UI integration test(`testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`)를 실행하여 투명 SwiftUI 탭 가짜 성공(False Confidence) 없이 UIKit Overlay가 정상 캡처 및 작동함을 실증하는 1순위 증거 게이트를 수립했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_uikit_overlay_hard_unmount_swiftui_boundary_handles_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_uikit_overlay_hard_unmount_swiftui_boundary_handles_20260623.md)

## 🔍 58. Metal Visual Ownership 잔여 SwiftUI Mounts 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_RENDER_BACKEND=metal` 조건 하에서 SwiftUI 타임라인 트랙 내에 불필요하게 여전히 마운트되거나 갱신(redrawn)되고 있는 비주얼 요소와 발생 가능한 False Confidence(거짓 확신) 위험 및 아키텍처 결함을 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) Metal 렌더링 활성화 시에도 세마포어/백엔드 분기 없이 무조건 마운트되어 테두리를 중복 렌더링(overdraw)하는 `SegmentTimelineChromeOverlayView`를 식별했습니다. (2) `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView`가 시각적으로는 가려지나(`.opacity(0)`, `showsVisualChrome: false`) SwiftUI 트리 내에 터치 인식 가능한 상태로 유지되어, XCUI 테스트가 망가진 오버레이 힛테스트를 우회해 투명 뷰를 터치하고 성공으로 오판하게 만드는 False Confidence 위험을 규명했습니다. (3) 가이드 라인이 Unmount 대신 Opacity 조절로 연산 코스트를 낭비하는 문제를 확인했습니다.
  - **최적화 대책**: (1) `SegmentTimelineChromeOverlayView`를 `renderBackend == .swiftui` 일 때만 마운트되도록 제한, (2) Metal 모드 시 SwiftUI 핸들 뷰들에 `.allowsHitTesting(false)` 및 `.accessibilityHidden(true)`를 강제하여 터치 차단 및 테스트 관통 방지, (3) `DiamondGuideLineView`를 `if` 문으로 완전히 언마운트 처리하는 경량 패치를 제안했습니다.
  - **덱스 판정**: 수정 채택. `SegmentTimelineChromeOverlayView`는 이미 `usesSwiftUISegmentChromeOverlay(for:)`를 통해 Metal/layer에서 빈 layout으로 처리되고 있어 추가 중복 패치는 하지 않았습니다. 대신 segment-local SwiftUI playhead-tail overlay를 SwiftUI backend 전용으로 제한했고, UIKit input overlay가 켜진 Metal/layer 후보 경로에서 숨겨진 SwiftUI boundary handle의 hit-testing/accessibility를 끄도록 반영했습니다. Overlay가 꺼진 Metal/layer diagnostic 경로에서는 SwiftUI handle fallback을 유지합니다. `DiamondGuideLineView`는 Metal/layer boundary chrome 소유 시 opacity 0 대신 hard-unmount로 바꿨습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_visual_ownership_remaining_swiftui_mounts_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_visual_ownership_remaining_swiftui_mounts_20260623.md)

## 🔍 57. TimelineMetalSurfaceView 13-inch Metal 재생 회귀 리뷰 (2026-06-23)
- **내용**: 13인치 시뮬레이터 재생 시 Metal 백엔드 성능 저하(CPU p95 58.2%, frame-drop p95 23.47ms/drop26)의 원인을 분석하고, UI/UX 및 폴백 정합성을 보존하면서 적용 가능한 최소한의 안전한 최적화 패치를 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `draw(in:)` 루틴 내에서 GPU 렌더 버퍼 포화로 프레임을 드롭할 때도 버텍스 생성(`replaceVertices`)을 세마포어 대기 전에 무조건 실행하는 CPU 연산 낭비를 식별했습니다. (2) `configureDrawableSize`가 윈도우 스케일 메인스레드 API를 무겁게 호출하는 작업을 프레임 주기 내 3중 중복 수행하는 병목을 확인했습니다. (3) 0ms 스케줄링 시에도 메인 큐 비동기 디스패치를 강제해 렌더 틱 레이턴시를 늘리는 문제를 파악했습니다.
  - **최적화 대책**: (1) 버텍스 계산을 세마포어 락 획득 후로 미루는 Late Vertex Generation, (2) `draw(in:)` 내부의 중복 `configureDrawableSize` 제거, (3) 지연 없는 즉시 드로우 호출(`workItem.perform()`) 등 3가지 경량 패치를 제안했습니다.
  - **덱스 판정**: 수정 채택. Late Vertex Generation과 `draw(in:)` 내부 중복 drawable size 계산 제거는 채택했고, rect/polygon vertex 조립의 임시 배열 생성도 제거했습니다. 단, 동기 즉시 드로우(`workItem.perform()`)는 13인치 Metal metric에서 CPU p95 `65`, frame-drop p95 `34.2ms`로 악화되어 철회했습니다. 즉시 draw coalescing 실험도 13인치 CPU p95 `64.6`, frame-drop p95 `27.34ms`로 악화되어 철회했습니다. GPU vertex-normalization 실험도 11인치에서 새 frame-drop(`22.64ms/drop6`)을 만들어 폐기했습니다. 최종 채택 후보는 13인치 frame-drop count를 `26`에서 `4`로 줄였지만 CPU gate는 아직 통과하지 못해 Metal default switch는 계속 보류합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_TimelineMetalSurfaceView_13inch_metal_playback_regression_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_TimelineMetalSurfaceView_13inch_metal_playback_regression_20260623.md)

## 🔍 56. Post-Fastpath Full Backend Rebaseline Interpretation 리뷰 (2026-06-23)
- **내용**: Metal Fast path 및 Diagnostics unmount 패치 이후 최신 시뮬레이터 60초 재생 성능 메트릭의 false-confidence 포인트를 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 0.00 FPS / 0 drops 수치가 실제로는 수치 수집 누락(harvester trap)일 확률이 높음을 지적하고 이로 인한 가짜 안전(false confidence) 위험을 밝혔습니다. (2) 13인치 시뮬레이터에서 Metal 백엔드가 CPU 60.5% 및 16.84 FPS로 Layer 백엔드(CPU 56.8%, 23.69 FPS)보다 성능이 regressed되는 문제를 식별했습니다. (3) 따라서 120Hz ProMotion 실기기 실증이 끝나기 전까지는 Metal default switch를 보류하고 feature-flag 정책을 유지해야 함을 결론지었습니다.
  - **덱스 판정**: 채택. 최신 rebaseline은 default-switch 근거가 아니라 보류 근거로 문서화했습니다. SwiftUI `0ms/drop0`은 “완벽한 SwiftUI” 증거가 아니라 harvester false-negative 가능성이 있어 `AISS_TIMELINE_PLAYBACK_HITCH_DIAGNOSTICS=1` metric opt-in과 `frame_drop_p95_source` 필드를 추가했습니다. 11인치 SwiftUI 재측정에서 `11.06ms/drop2/source=drop_events`가 확인되어 이전 0-drop 수치는 과소수집으로 판정했고, Metal은 계속 feature-flagged 상태로 유지합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_post_fastpath_backend_rebaseline_interpret_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_post_fastpath_backend_rebaseline_interpret_20260623.md)

## 🔍 55. Metal Playback Diagnostics Overhead Gate 리뷰 (2026-06-23)
- **내용**: `optimize.md` default-switch blocker 해결을 위해 시뮬레이터 frame-drop 및 CPU 성능을 저해하는 요인을 추적하고, `TimelineRenderDiagnosticsView`의 잦은 `updateUIView` 무효화 루틴과 `TimelineRenderDiagnosticsSignature`의 매 프레임 시그니처 연산 부하 등 아키텍처/QA 관점의 오버헤드와 롤백 가드를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 레이아웃상 `isHidden = true`로 가려진 DiagnosticsView가 `currentFrame`이 매번 변경될 때마다 SwiftUI 런타임의 뷰 무효화를 발생시켜 불필요하게 CPU를 점유하는 오버헤드를 규명했습니다. (2) 프로덕션/릴리즈 빌드 단계에서 이DiagnosticsView를 렌더 트리에서 완전히 배제(unmount)하기 위한 기능 플래그 `enableTimelineDiagnosticsLogging = false` Seam을 제안했습니다. (3) 뷰포트 배율이나 위치가 변하지 않고 단순 재생 틱만 흐를 때는 시그니처 갱신을 생략(currentFrame을 시그니처에서 제거)하는 최적화와 검증용 focused unit test 2종(`testDiagnosticsViewUnmountsOnReleaseMode`, `testDiagnosticsSignatureExcludesPlayheadFrameTicks`)을 도출했습니다.
  - **덱스 판정**: 수정 채택. `TimelineRenderDiagnosticsView`는 `AISS_TIMELINE_DIAGNOSTICS_LOGGING=1`일 때만 마운트되도록 기본 unmount 경로를 추가했고, diagnostics가 필요한 UI tests는 해당 flag를 명시적으로 켜게 했습니다. 함께 `TimelineMetalSurfaceView`는 screen-only drawable fast path(`framebufferOnly == true`, `presentsWithTransaction == false`)를 쓰도록 보강했습니다. currentFrame 시그니처 제거는 diagnostics가 기본 unmount된 뒤에도 계측 모드 샘플 의미를 바꿀 수 있어 이번 패치에서는 보류했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_playback_diagnostics_overhead_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_playback_diagnostics_overhead_20260623.md)

## 🔍 54. Render-Only Preview Commit Split Gate 리뷰 (2026-06-23)
- **내용**: `optimize.md` Metal Full Migration Completion Protocol 5번 Keep Preview And Commit Fully Split 규칙 하에서, 임시 프리뷰(`subtitleDragPreviewSubtitles`)와 원본 모델(`subtitles`)을 완전히 분리할 때 발생할 수 있는 거짓 확신(False Confidence) 위험 요소(Undo/Redo 시 Stale 캐시 잔존, 드래그 도중 Autosave 시의 정합성 괴리)를 분석하고, owner 파일 및 필요한 focused test 후보를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `undoSubtitleEdit()` / `redoSubtitleEdit()` 시 원본 모델만 롤백되고 임시 드래그 오버라이드 캐시가 `nil`로 리셋되지 않아 화면상에 롤백 전의 임시 형상이 잔존하는 심각한 Visual Stale 위험을 식별했습니다. (2) `performAutosaveBackup`은 `subtitles` 원본만 직렬화하여 영구 오염 위험은 없으나 드래그 중간 상태에서 저장 시 파일 백업본과 뷰포트 레이아웃 간 1프레임 미세 지오메트리 차이가 발생할 여지를 파악했습니다. (3) 이 위험을 가드하기 위한 3종의 focused unit test(`testUndoRedoClearsSubtitleDragPreviewSubtitles`, `testAutosaveDuringDragPreservesModelIntegrity`, `testDeleteOrMergeResetsDragPreviewState`)와 소스 이음새(undo/redo 진입 시 `clearSubtitleDragRenderOnlyPreview` 강제 선행 호출)를 도출했습니다.
  - **덱스 판정**: 수정 채택. `undoSubtitleEdit()` / `redoSubtitleEdit()`와 delete row / delete selection / silence delete source mutation 직전에 `clearSubtitleDragRenderOnlyPreview()`를 추가했습니다. `ContentViewModelSubtitleDragPreviewTests`에는 delete, undo/redo, save/autosave document source integrity 케이스를 추가했고, merge/overwrite는 기존 clear-path 테스트와 함께 유지했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_render_only_preview_commit_split_gate_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_render_only_preview_commit_split_gate_20260623.md)

## 🔍 53. Metal Default Candidate Boundary Handle Smoke 리뷰 (2026-06-23)
- **내용**: Phase 6 candidate 조합에서 boundary/diamond handle을 UIKit overlay가 실제 capture하여 처리하는지 검증하는 UI smoke 테스트에 대해 발생 가능한 세 가지 거짓 확신(False Confidence) 포인트(XCUI의 접근성 트리 관통 오진, 보이지 않는 비활성 크롬의 탭 성공, 드래그 중 캡처 타겟 유실)를 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) XCUIElement가 zIndex를 무시하고 accessibility tree를 뚫고 터치하여 SwiftUI 레거시 제스처를 작동시킬 우려가 있으므로, 스크러빙 진행 로그의 `target_kind == "boundary_handle"`를 반드시 검증해야 함을 식별했습니다. (2) On-Demand chrome 상태와 동기화되지 않은 비가시성 다이아몬드 핸들의 탭 오동작을 막기 위해 드래그 전 `isHittable == true` 및 `accessibilityValue == "selected"` 가드Assert를 제안했습니다. (3) 가로 드래그 중 y축 이탈 등으로 인해 타겟이 `.none`이나 `.segment`로 흘러가 동작이 끊어지는 target drift 방지를 위해 시퀀스 락(Lock) 확인 방어책을 수립했습니다.
  - **덱스 판정**: 수정 채택. `TaptionUITests/testTimelineInputOverlayMetalBoundaryHandleCandidateSmoke`를 추가해 `timeline_input_overlay_sample target_kind == "boundary_handle"`, `capture_decision == "capture"`, expected `boundary_kind`, actual terminal commit source, and moved-sequence capture lock을 Assert했습니다. `isHittable` / `accessibilityValue == "selected"` 가드는 overlay-owned input 구조에서 XCUI tree와 결합되어 flaky 또는 거짓 확신을 만들 수 있어 이번 default-candidate gate에서는 보류했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_default_candidate_boundary_handle_smoke_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_default_candidate_boundary_handle_smoke_20260623.md)

## 🔍 52. Metal Default Candidate Smoke Assert Fields 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 6 Default Candidate Trial을 진행할 때 환경변수 조합(`AISS_TIMELINE_RENDER_BACKEND=metal`, `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1`, on-demand handles/chrome, `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW=1`)에 따른 Unit/UI 테스트의 silent fallback(자동 레거시 롤백)과 false confidence(가짜 성공)를 선제 방어하기 위해 검증 단계에서 Assert해야 할 핵심 로그 및 상태 필드 매트릭스를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) Unit Test 단에서는 `packet.backend == .metal`, `swiftUIOverlayNodeEstimate < 10`(노드수 축소 실증), `usesDashedStroke`(경계 점선 필드), 자막 모델 프레임 불변성(`startFrame` 보존) 등을 명시적으로 Assert해야 함을 수립했습니다. (2) UI Test 단에서는 드래그/스크러빙 조작 완료 직후 AutomationLogger 버퍼를 파싱하여 `render_backend` == `"metal"`, `display_hz` >= `120`, `preview_target_kind` 및 `behavior` 등의 필드를 Assert 강결합하여 가드할 것을 설계했습니다.
  - **덱스 판정**: 일부 채택. `TimelineRenderDiagnosticsView`에 후보 조합 flag 로그(`uikit_input_overlay_enabled`, `on_demand_handles_enabled`, `on_demand_chrome_overlays_enabled`, `render_only_drag_preview_enabled`, `playback_render_fps_cap`)를 추가했고, Metal global-canvas UI smoke가 해당 field와 overlay-ended actual commit sample을 강결합 Assert하도록 반영했습니다. 현재 11/13인치 시뮬레이터 sample은 `display_hz == 60`으로 보고되므로 `display_hz >= 120` Assertion은 보류하고, `playback_render_fps_cap == 120` 및 실기기 ProMotion proof를 별도 default-switch gate로 유지합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_default_candidate_smoke_asserts_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_default_candidate_smoke_asserts_20260623.md)

## 🔍 51. TimelineInputOverlay Global Canvas Keyboard Preservation 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` 활성화 상태에서 글로벌 캔버스 스크러빙 제스처를 UIKit Overlay 경로로 전환했을 때 기존 SwiftUI의 에디터 키보드 보존 정책 및 포커스 유지가 회귀 없이 동일하게 보장되는지 분석하고, 컴포넌트 간 유실될 수 있는 취소/종료 복구 이음새(cancel recovery seam)를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 터치가 닿는 즉시 `.began` phase에서 동기식으로 `onUserNavigationStarted()`가 호출되도록 라우팅 정책을 설계해야 키보드가 껌뻑이며 내려앉는 Churn(Keyboard dismissal race) 현상을 예방할 수 있음을 규명했습니다. (2) 기존 SwiftUI의 `@GestureState` 해제 시 작동하는 세션 취소 복구(Cancel Recovery) 장치가 차단되므로, UIKit의 `touchesCancelled` 이벤트 발생 시 `cancelsScrub = true` 신호를 명확하게 리턴받아 `endScrubGestureSessionIfNeeded()`를 명시적으로 트리거하는 복구 Seam의 완결이 필수적임을 도출했습니다.
  - **덱스 판정**: 수정 채택. `SubtitleGlobalCanvasView`에 `onKeyboardNavigationTouchBegan/Ended` 배선을 추가하고, timeline text editing 또는 keyboard preservation 상태에서만 overlay capture 경로와 기존 SwiftUI gesture 경로가 같은 키보드 보존 콜백을 쓰도록 반영했습니다. Overlay flag 활성화 중에는 SwiftUI global-canvas scrub gesture를 비활성화하여 `TimelineInputOverlayView`가 실제 capture owner가 되도록 보정했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_global_canvas_keyboard_preservation_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_global_canvas_keyboard_preservation_20260623.md)

## 🔍 50. Overlay Metal Global Canvas UI Smoke UITest 리뷰 (2026-06-23)
- **내용**: `AISS_TIMELINE_UIKIT_INPUT_OVERLAY=1` + `AISS_TIMELINE_RENDER_BACKEND=metal` 환경에서 실행할 global canvas scrub smoke UITest를 설계하고, 기존의 복잡한 키보드 감사용 테스트와 중복되지 않도록 최소 검증 포인트와 발생 가능한 거짓 확신(False Confidence) 위험 요소를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 활성 백엔드 실증(`render_backend == metal`), 패스스루 후 가로 스크롤 오프셋 변위 검증, 드래그 중 missed_frames 무손상 검증이라는 3대 최소 검증 포인트를 도출했습니다. (2) 기능 플래그 오작동 시 레거시 SwiftUI로 조용히 하향 후퇴(Silent Fallback)하여 성공 오판을 유발하는 False Confidence 위험 및 Assert 강결합 방어책을 수립했습니다. (3) XCUIElement Drag API의 저해상도 마우스 에뮬레이션과 120Hz 실기기 햅틱/Pencil 주사율의 차이, macOS Metal 에뮬레이션과 iPad Silicon TDR 하드웨어 크래시 검증 한계 등을 명시했습니다.
  - **덱스 판정**: 일부 채택. `render_backend == metal` 및 overlay sample `capture_decision == capture` assert는 채택했습니다. 다만 이번 `optimize.md` gate는 global canvas를 overlay-owned input route로 승격하는 단계이므로, pass-through만 검증하라는 제안은 보류했습니다. 120Hz 실기기 성능 증거는 여전히 별도 default-switch gate로 남깁니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_overlay_metal_global_canvas_smoke_uitest_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_overlay_metal_global_canvas_smoke_uitest_20260623.md)

## 🔍 49. TimelineInputOverlay Boundary Route Policy 리뷰 (2026-06-23)
- **내용**: UIKit `TimelineInputOverlayView`가 자막 경계의 다이아몬드(`.pairedBoundary`) 및 화살표(`.singleEdge` / `.singleEdgeMove`) 제스처 입력을 캡처하여 기존 SwiftUI 제스처 오너와 동등하게 라우팅할 때 발생하는 콜백 격리 결함, 롱프레스 지연 바인딩(late binding) 실패, 키보드 보존 타이밍 유실에 의한 Churn(키보드 껌뻑임) 등의 아키텍처/QA 회귀 위험 요소를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 다이아몬드 조작용 콜백 세트와 화살표 조작용 콜백 세트가 각자 힛테스트 결과에 매핑되어 상호 간섭 없이 전달되도록 격리 구조를 제안했습니다. (2) UIKit Overlay가 터치를 전역 캡처해 SwiftUI의 롱프레스 제스처 타이머가 정지되는 위험을 해결하기 위해 0.4초 타이머 감지 상태 머신을 오버레이 내부로 이전하여 late binding하는 모델을 설계했습니다. (3) 터치 개시(`.began`) 시점에 즉시 동기식으로 `onTouchBegan`을 SwiftUI에 전달하여 iOS 윈도우 키보드 해제를 방어해야 함을 규명했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_timeline_input_overlay_boundary_routing_policy_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_timeline_input_overlay_boundary_routing_policy_20260623.md)

## 🔍 48. Boundary Handle Input Metadata Parity 리뷰 (2026-06-23)
- **내용**: `TimelineRenderPacket`/`TimelineInputRouter`에 boundary handle hit target metadata를 추가하여 다이아몬드/화살표/동적 동작(behavior) 정보를 탑재하려는 설계안과 관련해, 기존 SwiftUI `DiamondHandleView` 및 `SubtitleBoundaryArrowHandleView` 터치 지오메트리 및 상태 매핑 간의 불일치(parity risk)와 검증 테스트 포인트를 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 화살표의 오프셋 편향(`offsetX`) 및 키보드 상태별 가변 너비(12px~54px)와 다이아몬드의 34px 고정 중앙 정렬 등 기하학적 형상 오차를 식별했습니다. (2) 다이아몬드 핸들의 줌 수준에 따른 실제 렌더링 가시성 상태를 라우터 힛테스트에 연동하지 않을 경우 보이지 않는 유령 크롬이 터치를 가로채는 위험을 확인했습니다. (3) 롱프레스에 의한 단일 경계 이동 모드(`.singleEdgeMove`)와 같은 동적 상태 전이는 최초 힛테스트 시점(`.began`)에 섣불리 결정하지 않고 드래그 동작 중에 늦은 바인딩(late binding)으로 우회 처리해야 함을 규명했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_boundary_handle_metadata_parity_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_boundary_handle_metadata_parity_20260623.md)

## 🔍 47. UIKit Input Overlay Playhead Routing 리뷰 (2026-06-23)
- **내용**: `TimelineInputOverlayView`의 캡처된 입력을 `SubtitleFrameTrackView`를 통해 기존 플레이헤드 스크럽 콜백으로 전달하는 playhead-only 패치 계획에 대해 state ownership 불일치, 120Hz 고주파 중복 스크럽에 의한 디코더 병목, 포트레이트 편집 모드에서의 포커스 훼손 등의 아키텍처/QA 회귀 위험 요소를 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 스크러빙 진행 중 재생을 일시정지시키고 단방향 상태를 보존할 수 있도록 `onTrackpadPlayheadMovementModeChanged(true)`와의 생명주기 바인딩을 설계했습니다. (2) `touchesMoved`에서 프레임 번호 중복 필터링을 수행하고, 드래그 도중 `finished = false` 경량 seek를 사용하며 릴리즈 순간에만 `finished = true`를 1회 트리거하여 디코더 부하를 예방하는 대책을 수립했습니다. (3) 편집 모드 스크러빙 시작 시 포커스 강제 해제(`dismissPortraitEditing`) 처리를 보장하는 이음새 연동을 제안했습니다.
  - **덱스 판정**: 수정 채택. 이번 패치는 playhead-only로 제한하고, active captured target 보존, content/viewport 좌표 변환, `finished = true` release-only 매핑, cancel cleanup, moved 중복 프레임 필터링을 반영했습니다. Boundary handle은 diamond/arrow/behavior 구분 정보가 router에 들어오기 전까지 기존 SwiftUI gesture owner로 pass-through합니다. 편집/키보드 정리는 새 경로를 만들지 않고 기존 `onUserNavigationStarted` 및 trackpad playhead scrub owner 경로를 재사용합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_uikit_input_overlay_playhead_routing_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_uikit_input_overlay_playhead_routing_20260623.md)

## 🔍 46. UIKit Timeline Input Overlay Pass-Through Policy 리뷰 (2026-06-23)
- **내용**: `TimelineInputOverlayView`가 `zIndex(80)`으로 타임라인 최상단을 점유하고 있는 상황에서 UIKit 터치 캡처로 인해 발생할 수 있는 SwiftUI 텍스트 필드 포커스 락, 핀치 줌 및 뷰포트 스크롤 먹통, 에디터 해제 탭 오동작 등의 핵심 UI/UX 회귀 위험 요소를 규명하고 타겟별 조건부 패스스루(Pass-Through) 정책을 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 플레이헤드(.playhead) 및 바운더리 핸들(.boundaryHandle)은 제스처 감도 확보를 위해 UIKit Overlay가 항상 독점 캡처하도록 권장했습니다. (2) 자막 세그먼트(.segment)는 터치 즉시 캡처하지 않고, 탭에 의한 텍스트/커서 편집 진입을 허용한 후 가로 드래그 임계치 초과 시 조건부 캡처로 전환하는 Seam이 필요함을 식별했습니다. (3) 배경 및 빈 공간(.globalCanvas, .none)은 무조건 터치를 통과(`return nil`)시켜 SwiftUI 뷰포트 제스처와 에디터 dismissal 탭이 정상 작동하도록 매트릭스를 수립했습니다.
  - **덱스 판정**: 수정 채택. 실제 commit ownership이 아직 SwiftUI에 남아 있으므로 이번 패치는 segment/globalCanvas/none을 pass-through로 두고, playhead/boundaryHandle만 overlay capture 후보로 제한했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_timeline_input_overlay_passthrough_policy_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_timeline_input_overlay_passthrough_policy_20260623.md)

## 🔍 38. Optimize Phase 7/8 증거 게이트 및 False Confidence 리뷰 (2026-06-23)
- **내용**: `optimize.md` 실행 중 남은 Phase 7/8 항목을 코드 단위로 닫을 수 있는 항목과 11/13인치 시뮬레이터 또는 실기기 로그가 없으면 완료 처리하면 안 되는 항목으로 분리하기 위해 잼민이 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `Commit model changes only on drag end`는 `AISS_SUBTITLE_DRAG_RENDER_ONLY_PREVIEW` 기본값을 render-only로 전환하고 테스트로 고정하면 코드 단위 완료 후보라고 판단했습니다. (2) normal/edit selection sync, backend 비교, regression checklist는 실제 focus cycle, 60초 playback/frame-drop metric, popup/ad/save/VAD/project workflow 증거가 없으면 완료로 마킹하지 말아야 한다고 분리했습니다. (3) 드래그 중 autosave나 gesture cancel이 끼어드는 경우 render-only preview가 유실될 수 있는 false confidence 위험을 추가 확인했습니다.
  - **덱스 판정**: 채택. `TimelineRenderPerformanceTuning.defaultUsesRenderOnlySubtitleDragPreview`를 `true`로 전환하고, `ContentViewModelSubtitleDragPreviewTests`로 boundary/segment/selection preview가 `subtitles`를 바꾸지 않고 finish에서만 commit되는지 증명했습니다. 단, Phase 8 backend 비교와 11/13 시뮬레이터/실기기 워크플로우 항목은 실제 증거 전까지 미완료로 유지합니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_optimize_phase7_phase8_remaining_20260623.md`

## 🔍 44. Metal 타임라인 렌더러 프레임 케이던스(preferredFramesPerSecond) 패치 리뷰 (2026-06-23)
- **내용**: `TimelineMetalSurfaceView`가 `packet.metrics.displayHz`에 따라 `preferredFramesPerSecond`를 설정하는 패키지 변경안의 회귀 위험 요소를 검토하고, ProMotion 120Hz 렌더링 목표에 도달하기 위한 실질적인 스케줄러 병목을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **덱스 판정**: 수정 채택. 이전 패치에서 50ms 고정 지연은 이미 제거됐으므로, 이번 리뷰는 `preferredFramesPerSecond`만으로 자동 연속 렌더링이 켜지지는 않는다는 한계를 반영해 `MTKView` FPS 목표치를 `packet.metrics.displayHz`와 playback FPS cap으로 clamping하고 setter 중복 호출을 막는 범위만 채택했습니다. on-demand draw 모델과 UI/UX는 유지합니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_cadence_patch_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_cadence_patch_20260623.md)

## 🔍 45. Metal/Layer 세그먼트 크롬 오버레이 pruning 리뷰 (2026-06-23)
- **내용**: `SegmentTimelineChromeOverlayView`를 `layer`/`metal` backend에서 마운트하지 않고 render surface의 segment fill/stroke에 맡기는 최적화 패치의 시각 회귀 위험을 잼민이 `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - **덱스 판정**: 수정 채택. 순수 시각 overlay pruning 자체는 채택하되, Metal backend에서 dashed segment의 base solid stroke가 dashed gap을 메울 수 있다는 지적을 반영해 `usesDashedStroke` segment는 Metal 기본 solid stroke를 생략하고 기존 dashed preview primitives만 보이도록 보완했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_chrome_overlay_pruning_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_chrome_overlay_pruning_20260623.md)

## 🔍 43. 2D Metal 렌더러 전체 마이그레이션 단계별 계획 아키텍처 리뷰 (2026-06-23)
- **내용**: `optimize.md` 및 기존 렌더러/터치 오버레이 명세에 따라 Metal 전체 마이그레이션을 완성하기 위한 단계별 계획의 architecture risk(상태 레이아웃 지터, 백그라운드 TDR 크래시, 터치 포커스 락 등), 롤백 복구 수단, default backend 스위칭 합격 기준을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI 프레임워크와 Metal/UIKit Overlay 간의 1프레임 단위 비동기 줌/스크롤 지터링 및 백그라운드 렌더 중단 누락에 의한 TDR GPU 크래시, 터치 가로채기로 인한 에디터 포커스 데드락 등의 3대 위험 요인을 식별했습니다. (2) 이를 제어하기 위해 `AISS_TIMELINE_RENDER_BACKEND` 환경변수 런타임 폴백 복구 및 UIKit Overlay 격리 플래그, 드래그 프리뷰 분리 토글을 롤백 안전 세마포어로 수립했습니다. (3) 기본 백엔드를 `.metal`로 전환하기 위한 4대 합격 기준(ProMotion 120Hz 실기기 missed_frames 70% 감소, CPU 15% 개선, 1픽셀 오차 미만의 visual parity 및 Pencil/Gesture 반응도, Background/Foreground TDR 생명주기 통과)을 구조화했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_metal_full_migration_plan_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_metal_full_migration_plan_20260623.md)

## 🔍 42. Regression Checklist 최종 3개 잔여 명세(VAD/임시 폴더) 검증 분석 (2026-06-23)
- **내용**: `optimize.md` Regression Checklist에 명시된 남은 3개 비시각적/구조적 항목(VAD 완료 전 Waveform 노출, VAD progress 가시성, 임시/프로젝트 폴더의 Files 앱 연동)에 대하여 발생 가능한 False Confidence(거짓 확신) 위험 및 Cheapest-first(가장 저렴한) 증명 게이트를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
  - **조치 결과**:
  - **검토 결과**: (1) VAD 전 Waveform 노출 요건은 소형 미디어 로드 시 연산 직렬화(await chain) 결함을 오진할 위험이 크므로, Mock Loader의 비동기 지연(`Task.sleep`) 전이 상태 XCTest 게이트를 수립했습니다. (2) VAD progress 가시성은 값의 갱신 외에도 실제 SwiftUI 스택 레이아웃 클리핑 우려가 있으므로 시뮬레이터 snapshot 획득 검증을 게이트로 수립했습니다. (3) 임시/프로젝트 폴더 가시성은 Sandbox 권한 오진 예방을 위해 Plist 정적 유효성 스크립트(`validate_version.sh` 내 PlistBuddy 연동)와 실기기 Files app 수동 연동 실증을 각각 1, 2단계 최종 게이트로 제안했습니다.
  - **덱스 판정**: 수정 채택. slow VAD mock 전이 상태 XCTest와 Files-visible plist/path 검증은 즉시 반영했고, 실기기 Files app 수동 탐색과 VAD progress snapshot은 다음 기기/시각 증거 확장 게이트로 남겼습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_remaining_regression_3items_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_remaining_regression_3items_20260623.md)

## 🔍 41. optimize.md 미체크 체크박스 종결 가드(Closeout Guard) 분석 (2026-06-23)
- **내용**: `optimize.md`에서 아직 체크되지 않은 항목들을 전수 조사하여, 기존 XCTest 유닛 테스트 결과만으로 정직하게 체크할 수 있는(XCTest-Closeable) 항목과, 시뮬레이터/기기 시각적/정량적 실증 자료가 축적되기 전까지 체크를 엄격히 제한해야 하는(Closeout-Blocked) 항목을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 렌더 패킷 내 프리미티브 추가(Phase 2), 드래그 프리뷰 디커플링(Phase 7), 프로젝트 입출력/자동저장/광고 게이팅 등(Phase 8 및 Regression)은 기존 유닛 테스트 통과로 완료 처리 가능함을 규명했습니다. (2) 그러나 120Hz 렌더 주사율 프레임 드랍 성능 비교, 플레이헤드 재생 튐 여부, 텍스트 편집 진입 포커스 및 Files 샌드박스 가시성 등은 시뮬레이터/기기 수동 실증이 누락될 경우 False Confidence(거짓 확신)를 유발하므로 완료 마크를 동결 차단(Closeout Guard)하는 예방적 검증 지침을 마련했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_checklist_closeout_guard_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_checklist_closeout_guard_20260623.md)

## 🔍 40. Regression Checklist의 기능 요건 focused tests 매핑 리뷰 (2026-06-23)
- **내용**: `optimize.md` Regression Checklist에 명시된 기능 요건(앱 기동 광고, 오버라이트/스플릿 팝업, 자막 경계 드래그 및 다이아몬드 이동, 일반/편집 모드 분리 및 싱크)에 대하여 코드 마이그레이션 도중 regression 여부를 선제 차단할 수 있는 기존 focused tests 지도를 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 앱 기동 광고 및 임시저장 복구 흐름(`ContentViewModelTests+Monetization`), (2) 병합/분할/덮치기 팝업(`ContentViewModelTests+Boundary`, `TouchWidgetPopupRoutingTests`), (3) 자막 경계 드래그(`ContentViewModelTests+Boundary`, `SubtitleDragFrameSmoothingTests`), (4) 다이아몬드 세그먼트 이동(`ContentViewModelSubtitleDragPreviewTests`, `SubtitleTimelineRowsTests`), (5) 일반/편집 모드 격리(`EditorModeTests`, `EditorUIModeTests`) 등의 유닛 테스트 매핑을 구조화하여, 렌더러 전환 시 기능 훼손을 예방할 수 있는 1순위 코드 레벨 회귀 검증 지도를 수립했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_remaining_functional_regression_evidence_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_remaining_functional_regression_evidence_20260623.md)

## 🔍 39. optimize.md 미체크 Phase 7/8 및 회귀 검증 증거 게이트 리뷰 (2026-06-23)
- **내용**: `optimize.md`에서 아직 체크되지 않은 Phase 7/8 및 Regression Checklist의 요구 요건(normal/edit drag, playhead/selection sync, project save/load/autosave, ad/save popup, VAD cache/project restore)을 코드 레벨에서 선제 증명할 수 있는 기존의 유닛 테스트 맵을 구축하고, 여전히 실제 iPad 결합 테스트(Real-device evidence)를 필수적으로 요구하는 예외 항목들을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) drag preview model decoupling(`ContentViewModelSubtitleDragPreviewTests`), 플레이헤드 튐 방지(`TimelineTextEditingPlaybackSyncPolicyTests`), 자동저장(`ContentViewModelTests+Monetization`), 광고 게이팅(`ContentViewModelTests+Monetization`) 등 기존의 풍부한 유닛 테스트 자산을 통해 코드 레벨 정합성은 약 75% 수준까지 입증 가능함을 확인했습니다. (2) 그러나 StoreKit 결제/복원, 120Hz ProMotion 실기기 스레드 성능 지연(`timeline_playback_render_frame_drop`), Apple Pencil 고주파 touch frequency, Magic Keyboard 장착 시의 포커스 전이 Exception, Sandbox Documents/project 디렉토리 마이그레이션 등은 시뮬레이터에서 모사할 수 없으므로 실제 iPad 기기 증거가 반드시 수반되어야 함을 증명 게이트로 명시했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_optimize_remaining_evidence_gates_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_optimize_remaining_evidence_gates_20260623.md)

## 🔍 38. Phase 8 60초 재생 백엔드 메트릭 하네스 및 로그 검증 타당성 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 8의 백엔드 비교(60초 재생) 항목을 UITests 하네스 및 기존 자동화 로그(playback_performance_sample, timeline_playback_render_frame_drop, timeline_render_packet_sample)만으로 검증할 수 있는 정량적 신뢰 수준과 발생 가능한 False Confidence(거짓 확신) 위험 및 주의사항을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) CPU/Memory 사용량, 프레임 드랍 레이턴시(`frame_drop_ms`) 및 유실 프레임 수(`missed_frames`), 그리고 백엔드 활성화 여부를 60초간 축적하여 정량적으로 비교 분석하는 것은 **완벽히 가능**함을 확인했습니다. (2) 그러나 시뮬레이터 환경의 주사율(120Hz vs 60Hz) 한계, `AISS_DISABLE_PLAYER_FOR_UI_TESTS=1` 설정으로 인한 비디오 디코딩 부하 누락, XCTest의 Accessibility IPC 통신에 의한 CPU/Hitch 노이즈 등 **상당한 False Confidence 위험**을 규명했습니다. (3) 이에 따라 메트릭은 상대적 경향 지표로 제한하고, 최종 default backend 스위칭 승인은 실기기 ProMotion 120Hz 환경의 디코딩 포함 프로파일링 결과가 필수적임을 caveat로 수립했습니다.
  - 물리 산출물: [.agents/sentinel/handoffs/review_phase8_60s_backend_metric_harness_20260623.md](file:///Users/u_mo_c/Documents/taption/.agents/sentinel/handoffs/review_phase8_60s_backend_metric_harness_20260623.md)

## 🔍 37. 일반/편집 모드 플레이헤드 동기화 및 텍스트 편집 진입 회귀 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 7 normal/edit playhead selection sync 최적화 명세에 따라, 일반 모드에서 특정 자막 영역 내에 플레이헤드가 머무르고 있는 상태(하이라이트)로 자막 편집 모드에 진입할 때 발생 가능한 포커스 및 플레이헤드 튐(seek jump) 문제를 예방하기 위한 최소한의 회귀 증명(regression proof)과 소스 이음새(code seam)를 잼민이 `유진` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `beginSubtitleTextEditingCommon` 진입 시 `preferredFrame`이 `nil`로 넘어가는 특성으로 인해 `selectSubtitleAndSyncPlayback` 내부에서 무조건 자막 시작 프레임(`lowerBound`)으로 강제 점프하는 **UX 파괴적 이음새(code seam)**를 규명했습니다. (2) 이를 보완하기 위해 현재 플레이헤드 위치가 해당 자막 범위 내에 머물고 있으면 시작선 이동을 바이패스(bypass)하고 현재 프레임을 유지하는 예외 처리를 제안했습니다. (3) 텍스트 편집 전환 시 플레이헤드가 시작 프레임으로 리셋되지 않고 현재 위치를 완벽히 유지하는지 증증하는 `testEnteringEditModeOnHighlightedSubtitlePreservesCurrentPlayheadFrame` focused test 설계를 도출했습니다.
  - **덱스 판정**: 채택. `TimelineTextEditingPlaybackSyncPolicy`를 추가해 편집 진입 대상 세그먼트 안에 현재 플레이헤드가 있으면 해당 프레임을 `preferredFrame`으로 전달하도록 보정했고, `TimelineTextEditingPlaybackSyncPolicyTests`와 render packet sync 테스트로 회귀 방지 증거를 만들었습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_normal_edit_playhead_selection_sync_proof_20260623.md`

## 🔍 36. On-Demand Primitive Generation Phase 5 최적화 타당성 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 5 핸들/크롬의 메탈 프리미티브 온디맨드 생성 항목을 추가 단위 테스트 작성을 통해 완료 상태로 마킹할 수 있는지, 아니면 소스코드 상에 누락된 이음새(code seam)가 존재하는지 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **핸들 프리미티브**는 이미 `boundaryControlBlockLayouts` 필터링에 기반하여 온디맨드로 한정 생성(generation)되고 있으나, (2) **크롬 오버레이**(중복 alert, restored 보라 마커 등)는 메탈 프리미티브 변환 루프가 누락된 채 SwiftUI ZStack 오버레이 뷰단에서 개별 마운트되고 있는 **코드 이음새(code seam)**를 발견했습니다. (3) 따라서 완결을 위해서는 크롬 오버레이를 메탈 사각형 프리미티브로 빌드하는 루프 신설이 수반되어야 하며, (4) 최종 패킷의 프리미티브 총수가 핀 자막 및 뷰포트 마진 정책에 맞춰 실제 축소되는지 검증하는 Integration 단위 테스트(2종) 설계를 제안했습니다.
  - **덱스 판정**: 수정 채택. 핸들 쪽 on-demand source seam은 그대로 채택했고, 크롬 쪽은 별도 rect primitive가 아니라 `TimelineRenderSegmentPrimitive.stroke`가 overlap/restored/boundary/merge visual state를 이미 Metal/layer packet으로 운반하는 구조임을 확인했습니다. 따라서 이번 패치에서는 공용 `TimelineInputRouter.onDemandPrimitiveSegmentIDs` 정책과 focused packet tests로 source selection을 고정하고, SwiftUI chrome overlay mount pruning을 같은 정책에 연결했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_on_demand_primitive_generation_proof_20260623.md`

## 🔍 35. Metal 렌더 프리미티브 미구현 항목 최저위험 패치 식별 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 2/5 Metal 프리미티브 확장 로드맵에 따라, 미구현된 4종 후보군(VAD silence band, arrow/diamond/handle completion, gray segment border visibility, on-demand primitive generation)의 구현 복잡도와 제스처 및 터치 상호작용 의존성, 렌더링 회귀 가능성을 잼민이 `한결` 관점으로 다각적으로 분석하고 최저 위험(Lowest-risk) 패치를 규명했습니다.
- **조치 결과**:
  - **검토 결과**: (1) **`VAD Silence Band Primitives`**를 최저 위험 항목으로 도출했습니다. 이는 터치 제스처/hit-testing과 완벽히 격리된 순수 배경 장식 요소(visual decoration)이며, (2) 기존 `TimelineRenderRectPrimitive` 구조와 `appendRectVertices` 메탈 셰이더를 그대로 재사용해 사각형 렌더링이 가능해 Vertex Triangulation 수학 연산 및 복잡도가 낮고, (3) theme/palette 변경에 따른 visual parity 검증 외에는 기능 장애 가능성이 극히 희박하기 때문입니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_remaining_metal_primitives_lowest_risk_20260623.md`

## 🔍 34. On-Demand Timeline Handles 및 Chrome Feature-Flag 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 1/5 handles/chrome 렌더 최적화에 따라, 다수 자막 세그먼트의 좌우 조절 핸들 및 데코레이션(크롬)을 상시 렌더링하던 오버헤드를 줄이기 위해, 선택/편집/VAD 및 무음 구간 인접 영역에 대해서만 요청 기반(On-Demand)으로 핸들과 크롬을 그리는 기능 플래그 및 ID 라우터(`TimelineInputRouter`) 패치의 회귀 위험(Handles 누락, 갭 인접 핸들 오밀, restored/overlap 마커 소실, SwiftUI default path)을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 활성/선택/드래그 및 gap 인접 actual 자막들의 핸들이 핀셋(pinned) ID 계산에 정상 포함되어 조절 감각이 보장됨을 확인했고, (2) 중복 오버랩(overlap) 경고 및 restored 보라색 마커도 뷰포트 내 chrome overlay ID 결합을 통해 누락 없이 표현됨을 확인했습니다. (3) 릴리즈 빌드의 기본값은 `false`로 유지되어 SwiftUI 레거시 렌더링 경로의 안전성을 100% 확보했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_on_demand_handles_chrome_feature_flag_20260623.md`

## 🔍 33. DetailedWaveformColumnMemo Playback Bucket Key 및 Waveform Memoization 리뷰 (2026-06-23)
- **내용**: `optimize.md` Phase 1/7 waveform memoization 최적화에 따라, 재생 중 미세한 sub-column playhead jitter에 의해 매 프레임 파형 연산 캐시 미스가 발생하던 문제를 해결하고자 캐시 키의 milliseconds 단위를 column bucket 인덱스로 그룹핑하는 패치의 정합성 및 회귀 위험(Visual Drift, ASR highlight alignment, zoom/width stale)을 잼민이 `한결` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 1 컬럼 미만의 미세 playhead 이동(jitter)에 대해서는 캐시가 정상 히트되어 peak 연산을 건너뛰고, 1 컬럼 이상 이동 시에만 정상 연산(cache miss)이 수행됨을 XCTest 검증을 통해 확인했습니다. (2) 서브픽셀 단위의 미세 visual drift(1픽셀 미만의 파형 멈춤/계단식 점프 현상)가 발생할 수 있으나 120Hz 디바이스 재생 시 인지가 불가능하며, (3) 줌 조절이나 디바이스 회전 시에는 캐시 키의 width와 secondsPerColumn이 실시간 변경되어 stale cache가 발생하지 않는 안전성을 확보했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_waveform_memoization_playback_bucket_20260623.md`

## 🔍 32. Playback Time-Only Publish Coalescing 및 Snap 중복 배제 리뷰 (2026-06-23)
- **내용**: 재생 시간 틱에서 `isPlayheadSnapped`에 중복 값 대입으로 인해 강제적인 `@Published` 뷰 모델 퍼블리시가 발생해 SwiftUI 뷰 무효화 병목이 야기되던 문제를 해결하고자, `setPlayheadSnapped(_:)` 헬퍼 함수를 통한 중복 대입 방지 패치의 안전성과 회귀 위험(Snap Indicator 해제, 스크럽 반응성, VAD magnet snap, 재생 발행 정책)을 잼민이 `서린` 관점으로 진단하고 검토했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 재생 중 same-frame 시간 틱 시 `objectWillChange` 퍼블리시 횟수가 0회로 격리되어 SwiftUI redraw 부하가 근본적으로 제거됨을 확인했고, (2) 상태가 바뀌는 전이 지점(Transition)에서는 `isPlayheadSnapped` 상태(true/false)가 정상적으로 갱신되어 visual snap feedback 및 스크럽 해제가 누락 없이 안전하게 동작함을 검증했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_time_only_publish_coalescing_20260623.md`

## 🔍 31. ContentViewModel 자막 드래그 프리뷰 분리 설계 (2026-06-23)
- **내용**: 드래그 편집 시 전체 SwiftUI 뷰 무효화 과부하를 줄이기 위해, ContentViewModel 내의 활성 드래그 업데이트 로직이 뷰모델의 subtitles(소스 오브 트루스)를 직접 훼손하지 않고 별도의 드래그 전용 프리뷰 배열(dragPreviewSubtitles)에 갱신하도록 설계하고 회귀 위험(Undo 히스토리 등록, Snap/Merge/Overwrite 작동 조건, Normal/Edit 모드 동기화)을 잼민이 `한결` 관점으로 검증했습니다.
- **조치 결과**:
  - **검토 결과**: (1) `AISS_DECOUPLE_DRAG_PREVIEW` 환경변수 기능 플래그로 레거시 동작(기본값)을 안전하게 유지하고, (2) `timelineSourceSubtitles`가 `dragPreviewSubtitles`를 최우선 반환하게 하여 타임라인만 부분 렌더링되도록 격리했으며, (3) 드래그 드롭 해제(Finish) 시점에만 최종 연산본을 `subtitles`에 일괄 커밋함으로써 기존 Undo 매칭 파라미터(`before`)와 변경 로그, Overwrite 팝업 배치 등의 메커니즘을 그대로 보존하는 안전성을 수립했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_direct_viewmodel_drag_preview_decoupling_20260623.md`

## 🔍 30. TimelineRenderPacket 메탈 프리미티브 확장 및 마이그레이션 QA 감사 (2026-06-23)
- **내용**: TimelineRenderPacket에 segment state flags(선택/편집 등의 상태 플래그)와 playhead rect primitive(플레이헤드 기하 구조)를 추가하고, TimelineMetalSurfaceView가 이를 그리도록 하는 패치에 대한 회귀 위험 요소(시각 결과 일치성, 패킷 Equatable 및 테스트 대응, Layer Fallback 동기화, Metal Vertex 버퍼 용량 관리)를 잼민이 `한결` 관점으로 진단하고 검토 문서를 발송했습니다.
- **조치 결과**:
  - **검토 결과**: (1) SwiftUI와 CALayer 및 Metal 백엔드 간 동일 스타일 유지를 위해 styling 변환 로직이 CPU 측의 SegmentTimelineChromeStyleResolver에 일원화되어야 함을 확인했고, (2) 패킷 Equatable 구조 변경에 따른 뷰모델 및 유닛 테스트 Mock 코드 컴파일 무결성을 보강했으며, (3) fallback 모드인 CALayer 뷰포트도 playhead rect primitive를 따르도록 동기 업데이트가 필수적임을 진증했습니다.
  - **메모리 안정성**: 동적 정적 버퍼 크기 조절(`roundedBufferCapacity`)의 안전성과 더불어, 메탈의 트리플 링 세마포어(`inflightSemaphore`) 주기 내에서 활성 버퍼가 임의 갱신되지 않도록 락 배치를 설계했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/performance_metal_primitive_expansion_20260623.md`

## 🔍 29. VAD Speech Overlay 렌더 캐시 도입 QA 감사 (2026-06-23)
- **내용**: DetailedWaveformView의 WaveformSpeechOverlayLayout.snappedAndMergedSpeechRanges 연산을 렌더 루프 내부에서 캐시하는 패치안에 대하여, 회귀 위험 요소(시각 결과 불변성, FPS/프로젝트 변경 시 Invalidation 누락, 스레드 안전성, 유닛 테스트 보강 포인트)를 잼민이 `서린` 관점으로 진단하고 검토 문서를 발송했습니다.
- **조치 결과**:
  - **검토 결과**: (1) 동일 조건의 VAD 범위 시각 결과 불변성을 보장하면서, (2) 프로젝트 또는 파일 교체 시 Invalidation이 확실히 일어나도록 Key 구성(sourceID + fpsMilliframe + speechRanges)을 설계했고, (3) SwiftUI 멀티 스레드 렌더 업데이트에 대비하여 NSLock 기반의 동기화 락킹 적용의 필수성을 확인했습니다.
  - **테스트 보강안**: WaveformSpeechOverlayLayoutTests에 Cache Hit 검증, FPS/SourceID 변경 시 강제 Invalidation 검증, Concurrency background stress 유닛 테스트 설계 방향을 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_VAD_speech_overlay_render_cache_20260623.md`

## 🔍 28. 타임라인 및 재생 성능 병목 Owner Map 진단 (2026-06-23)
- **내용**: 재생 및 스크롤 시의 ProMotion 120Hz 타임라인 성능 병목 현상을 해결하기 위해 현재 적용된 최적화 항목과 향후 추가 예정인 렌더링/VAD 캐싱/GPU 가속 전환 항목을 잼민이 `한결` 관점으로 진단하고 정리했습니다.
- **조치 결과**:
  - **이미 적용된 항목**: (1) displayLink ticking을 전체 뷰 무효화와 분리하고 GPU translate(`.transformEffect`)만으로 이동시키는 Playback Render Clock Isolation, (2) AVPlayer Observer 주기를 1/10s~1/30s로 감축하고 정지 시 최종 Offset을 Settle하는 snap-back 방지, (3) AVPlayerLayer preview 복구 및 AV1 Transcoding 파이프라인 정착, (4) Seeking 및 Touch event coalescing 처리, (5) Waveform Column Caching을 매핑했습니다.
  - **미적용/과도기 항목**: (6) DetailedWaveformView에서 VAD snapped range 연산을 매 프레임 반복 호출하는 성능 누수 방지, (7) SubtitleFrameTrackView의 On-Demand Handles Mount 기능(기본값 false) 안정화 및 활성화, (8) SwiftUI 드로잉 병목을 우회하여 CAShapeLayer 기반으로 렌더링하는 CALayer/Metal backend 전환을 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/performance_owner_map_20260623.md`

## 🔍 27. Files 앱 내 임시 및 프로젝트 폴더 가시성 확보 감사 (2026-06-23)
- **내용**: iPad Files(파일) 앱에서 Taption 에디터의 임시파일과 프로젝트 파일들이 보일 수 있게 해달라는 요구사항에 따라, Info.plist의 파일 공유 키 설정, LocalAISSProjectStore의 Documents/project 디렉토리, TaptionTemporaryWorkspace의 임시 폴더 수명주기를 잼민이 `한결` 관점으로 진단하고 발송했습니다.
- **조치 결과**:
  - **원인 및 방안**: (1) Info.plist 파일에 `UIFileSharingEnabled`와 `LSSupportsOpeningDocumentsInPlace` 키를 동시에 추가해야 Files 앱에 Taption 디렉토리가 생성되는 것을 규명했고, (2) `LocalAISSProjectStore`는 이미 `Documents/project/` 하위에 위치하여 Info.plist 설정 시 자동 노출되지만, (3) `TaptionTemporaryWorkspace`는 시스템 임시 폴더(`/tmp/`)에 숨어 있어 보이지 않는 것을 확인하여 Documents 하위로 rootDirectory를 이동하는 패치안을 수립했습니다.
  - **회귀 위험 검토**: 임시 폴더를 Documents 하위로 옮기면 OS의 자동 디스크 정리 혜택을 받지 못해 **저장 공간 부족 크래시(Storage Leak)**가 발생할 수 있음을 규명하고, 앱 종료/기동 시 강제 Pruning 정책 도입과 recent_projects.json 등 기존 파일의 경로 마이그레이션 보장 등 안전 장치를 마련했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_files_app_visibility_and_temp_folders_20260623.md`

## 🔍 26. SRT Save 원본 파일 인플레이스(In-place) 업데이트 누락 진단 (2026-06-23)
- **내용**: 사용자가 자막 편집 후 저장을 눌렀음에도 원본 SRT 파일이 직접 덮어써지지 않고 다른 이름으로 저장(사본) 시트가 뜨거나 내부 프로젝트 전용 파일에만 쓰이는 이슈에 대하여, ContentView의 fileImporter 연동부, sandbox 보안 scope 권한 수명, selectedSrtURL 및 activeSRTSaveURL의 분기를 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - **원인 분석**: (1) 프로젝트 모드일 때는 `saveLoadedAISSProjectFinalTrackIfNeeded()`에 의해 원본 파일이 아닌 프로젝트 내부의 `final.srt`가 우선 저장되는 점, (2) 일반 SRT 파일 열기는 `Save`가 `selectedSrtURL`에 직접 쓰도록 되어 있지만, SwiftUI `fileImporter` 경로가 iOS 문서 피커의 copy/import 성격을 타면 앱이 원본이 아닌 가져온 복사본 URL을 보유할 수 있는 점을 좁혔습니다.
  - **덱스 채택 패치**: 메인 파일 열기 UI를 `UIDocumentPickerViewController(forOpeningContentTypes:asCopy: false)` 기반 wrapper로 전환하여, Files에서 연 SRT의 원본 URL/security scope를 유지하고 이후 `Save`가 같은 위치의 원본 SRT를 직접 업데이트하도록 수정했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_SRT_save_original_file_20260623.md`

## 🔍 25. 자막 비디오 내보내기 HEVC/GPU 하드웨어 코덱성능 감사 (2026-06-23)
- **내용**: 대표님이 지적하신 자막 비디오 내보내기 렌더링 성능 저하 문제를 진단하기 위해 H.265 (HEVC) GPU/HW 가속 코덱 사용 메커니즘, 코덱 설정, Core Animation 레이어 트리 합성 병목, 그리고 렌더 속도 향상을 위한 패치 방안을 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - **코덱 현황**: `SubtitleVideoExportRenderer`는 MOV 내보내기 시 H.265+Alpha(`hevcWithAlpha`) 하드웨어 코덱을, `BurnedSubtitleVideoExportRenderer`는 `AVAssetExportSession`에 HEVC 프리셋(`HEVCHighestQuality` 등)을 전달하여 물리적으로 H.265 GPU 인코딩을 우선 탑재하고 있음을 규명했습니다.
  - **속도 저하 원인**: (1) 디바이스 성능 프로파일에 따라 `allowsMultiPass = true`가 강제 켜짐으로 인해 2-Pass 분석 오버헤드가 발생하여 속도가 2배 이상 저하되는 점, (2) `AVVideoCompositionCoreAnimationTool`을 사용하면서 수백 개의 자막에 대해 `CALayer`를 개별 생성하여 매 프레임 opacity 애니메이션을 연산하고 CPU Core Graphics 래스터화 이미지를 밀어 넣음으로써 발생하는 병목을 찾아냈습니다.
  - **패치 제안**: H.265 Multi-Pass 옵션을 `false`로 고정하는 즉각적인 2배 속도 개선안과, 다중 레이어 합성을 Dynamic reuse 방식 또는 Core Image GPU compositing으로 전환하는 최적화 패치 경로를 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_subtitle_video_export_HEVC_GPU_codec_20260623.md`

## 🔍 24. 자막 핸들 가시성, 저장 광고 회귀 및 무음 갭 흡수 Normalization 리뷰 (2026-06-23)
- **내용**: 자막을 삭제하여 무음 gap이 생겼을 때 양옆 자막의 핸들 및 가이드라인이 소실되는 이슈와 저장 팝업 후 다음 저장 시 광고가 미송출되는 회귀 문제를 진단하고, 4프레임 이하의 무음 갭을 양옆 실제 자막으로 흡수시키는 import/load normalization 아키텍처 및 에지 케이스 검증 가이드를 잼민이 `한결` / `서린` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - **자막 핸들 가시성**: `isBoundaryAttached` 분기로 인한 다이아몬드 핸들 및 회색 가이드 라인 소실, 60초 이상 줌아웃 시 화살표 핸들 숨김으로 인한 무반응 경계 영역을 진단하고 가이드라인 항시 렌더링 및 갭 인접 화살표 노출 정책을 대안으로 도출했습니다.
  - **저장 광고 회귀**: `saveCurrentLocalProjectForSaveAction()` 및 `cancelSpeakerTaggedSRTSavePrompt()`에서 `pendingSRTExportAdRequest`를 `nil`로 초기화하지 않아 stale request가 영구 잔존하는 버그를 검출하고 패치 지점을 규명했습니다.
  - **무음 갭 흡수**: SRT Import 시 4프레임 이하의 짧은 무음 갭을 프레임 단위로 쪼개어 양옆 자막에 최대 2프레임씩 배분 흡수하도록 `absorbingShortImportedSilenceGaps` 소스 구현안을 마련하고, 프로젝트 복원(Project Restore) 시에는 의도적인 gap이 뭉개지지 않도록 예외 처리해야 하는 핵심 예방책을 수립했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_subtitle_handle_and_save_ad_regression_20260622.md`

## 🔍 23. 콘크리트 P0/P1 패치 후보 7종 코드레벨 리뷰 (2026-06-22)
- **내용**: 메인 브랜치의 주요 P0/P1 패치 후보 7종(AV1 일시정지 레이스, Photo Kit 비동기 더블 리줌 크래시, 보상형 광고 락, 보안 스코프 누수, 음성 입력 VAD 오디오 탭 데이터 레이스, Export 픽셀 포맷 불일치, 구조적 동시성 취소 전파)에 대해 코드 레벨의 정밀 분석 및 트리아지를 잼민이 `한결` / `서린` 관점으로 수행하여 발송했습니다.
- **조치 결과**:
  - **기완료/오비비에이트**: AV1은 재생 전 HEVC로 트랜스코딩되므로 일시정지 레이스에서 자유로우며, 구조적 동시성 취소 체크도 정상 작동 중임을 규명했습니다.
  - **대기/미커밋 적용**: 더블 리줌(continuation box 도입), 보상형 광고(12초 Watchdog 타이머), 보안 스코프(deinit 시 강제 해제), 픽셀 가드(32BGRA/단일 평면 체크) 등이 워크트리에 반영되어 안정성을 확보했습니다.
  - **미결(추가 패치안 제안)**: VoiceInput의 오디오 탭 콜백(`AVAudioPCMBuffer` 공유) 데이터 레이스를 해결하기 위해 콜백 스레드 내 동기식 Buffer Deep-copy 헬퍼 및 탭 블록 패치안을 도출했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_remaining_concrete_patches_20260622.md`

## 🔍 22. 풀스크린 광고 중복 프레젠테이션 방지 가드 리뷰 (2026-06-22)
- **내용**: 광고가 2개 겹쳐 송출되거나 이중 모달 노출로 앱이 먹통이 되는 회귀 문제를 해결하기 위해 '전역 풀스크린 광고 게이트(Global Fullscreen Ad Gate)' 도입 시의 비동기 레이스 및 필수 검증 요소를 잼민이 `서린` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - `LiveInterstitialAdCoordinator`와 `LiveRewardedAdCoordinator` 간의 상태 고립으로 인한 동시 present 경합을 방지하기 위한 전역 단일 Actor 기반 락킹의 중요성을 검토했습니다.
  - 비동기 진입로의 아토믹 체크-앤-셋 토큰 마킹, AdMob 프레젠트 레이턴시 공백 선점, 닫힘(Dismiss) 후 500ms 트랜지션 쿨오프 여백 보장 등 레이스 완화책을 도출하고 관련 검증 단위 테스트 설계안을 제안했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_fullscreen_ad_duplicate_presentation_guard_20260622.md`

## 🔍 21. 앱 기동 광고 블랙스크린 락 및 타임라인 저위험 최적화 리뷰 (2026-06-22)
- **내용**: 앱 기동 광고(LiveInterstitialAdCoordinator) 로딩 실패/블랙스크린 발생 시 X 버튼을 눌러도 화면이 닫히지 않는 원인을 진단하고, 2D 타임라인 GPU 전환 외에 코드 단에서 즉시 적용 가능한 저위험 최적화 3안을 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - 광고 락 원인으로 AdMob SDK와 뷰모델 간 델리게이트 유실, 타임아웃 시 좀비 뷰 컨트롤러 잔존, SwiftUI 터치 가로채기 가능성을 진단했습니다. 이에 대응하여 타임아웃 시 강제 VC dismiss 처리 및 SwiftUI 레벨 Skip/Close 버튼 가드 설계를 제안했습니다.
  - 추가 최적화로 Waveform Column 캐싱, 드래그 중 자막 텍스트 레이아웃 간소화, 제스처 스크롤 상태 임시 동기화(Debounce) 3안을 도출했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_launch_ad_blackscreen_and_timeline_optimizations_20260622.md`

## 🔍 20. 2D Metal 렌더러 전환 스켈레톤 구현 무결성 및 QA 리뷰 (2026-06-22)
- **내용**: 2D Metal Renderer 1차 스켈레톤(Feature Flag, Command Queue, Render Packet, Input Router) 설계에 대비하여 GPU 하드웨어 크래시 예방과 터치 오염(False-Confidence) 방지를 위한 QA 가이드라인 및 필수 테스트를 잼민이 `서린` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - `MTLDevice` 미지원 기기용 Canvas 폴백 가드, 더블/트리플 버퍼링 기반 링 버퍼링 세마포어 적용, 백그라운드 전환 시 즉각적인 렌더 중단(`isPaused = true`) 등 GPU 메모리 및 드로잉 제출 안전 장치 요구사항을 제안했습니다.
  - 가로/세로 줌 상태에서의 NDC 좌표계 드리프트 및 hit-testing 불일치를 확인하기 위한 검증 가이드라인을 정의했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_metal_renderer_transition_QA_20260622.md`

## 🔍 19. 2D 타임라인 반응성 및 GPU 가속 아키텍처 로드맵 리뷰 (2026-06-22)
- **내용**: Apple Pencil 및 첫 터치 입력 지연(Hitch)과 재생/스크러빙 시의 무거움을 해결하기 위해 SwiftUI 2D 타임라인/파형/자막 렌더러의 병목 요인을 분석하고 GPU(Core Animation CALayer) 가속으로의 전환 가능성 및 단계별 패치 로드맵을 잼민이 `한결` 관점으로 수립하여 발송했습니다.
- **조치 결과**:
  - SwiftUI의 뷰 무효화 및 hit-testing 병목이 수백 개의 자막 오버레이 노드와 핸들 뷰에서 유발됨을 규명하고, `CAShapeLayer`와 `CATextLayer` 기반의 단일 UIKit 캔버스 전환 아키텍처 타당성을 비교했습니다.
  - 위험도가 낮고 효과가 우수한 1단계(핸들 동적 마운트 최적화), 2단계(UIViewRepresentable 및 CAShapeLayer 파형/트랙 격리), 3단계(단일 UIKit 캔버스 완전 통합 및 layer hit-testing)의 3단계 패치 실행 안을 도출했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_2d_timeline_gpu_responsiveness_plan_20260622.md`

## 🔍 18. 프로젝트 삭제 및 임시저장 복구 광고/자동저장 QA 리뷰 (2026-06-22)
- **내용**: Project 리스트 삭제 메뉴, 10초 주기 임시저장, 시작 시 실질 백업 존재 검사, 임시저장 복구 광고 게이트를 일반모드/편집모드 공통 경로에 적용하기 위해 잼민이 `한결` / `서린` 관점 검토를 진행했습니다.
- **조치 결과**:
  - `LocalAISSProjectStore` 삭제 범위를 `Documents/project` 바로 아래 `.aissproj`와 동명 `.assets` 폴더로 제한해야 한다는 검토를 채택했습니다.
  - autosave 쓰기는 백그라운드 작업과 generation guard로 격리하고, 자막 텍스트 편집과 타임라인 타이밍 편집이 모두 `refreshSubtitleUnsavedChanges()`를 거쳐 같은 autosave scheduler를 타도록 확인했습니다.
  - 복구 광고는 `.autosaveRecovery` 전용 placement로 export 광고 요청과 분리했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_project_browser_delete_autosave_recovery_20260622.md`, `.agents/sentinel/handoffs/review_autosave_recovery_project_delete_qa_20260622.md`

## 🔍 17. 재생 렌더 클록 격리 및 성능 스무스니스 아키텍처 리뷰 (2026-06-22)
- **내용**: 120Hz ProMotion 디바이스에서의 재생 성능 저하와 프레임 드롭 문제를 완화하기 위해 재생 시 SwiftUI 뷰 트리 전체의 무효화(Invalidation)를 차단하는 '재생 렌더 클록 격리' 아키텍처 및 자막 탐색 성능 최적화 패키지에 대해 잼민이 `한결` / `서린` 관점으로 검토 및 산출물 발송을 수행했습니다.
- **조치 결과**:
  - `AISS_PLAYBACK_RENDER_CLOCK_ISOLATION` 환경변수 가드 및 `AISS_PLAYBACK_RENDER_FPS_CAP` 프레임 레이트 캡 제한 정책 신설, 재생 자막 동기화 경계 인덱스(`PlaybackSubtitleSync`) 적용, 글로벌 캔버스 스크러빙 피드백 분리 로직 등의 최적화를 분석/검증했습니다.
  - 단위 테스트(`PlaybackSubtitleSyncTests` 및 `SubtitleGlobalCanvasSnapshotTests`)가 최종 통과됨을 입증했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_render_clock_isolation_smoothness_20260622.md`

## 🔍 16. 01.00.15 릴리즈 변경파일 / false-confidence 리뷰 요청 (2026-06-22)
- **내용**: `01.00.15 (50)` release closeout 직전, dirty worktree를 performance / project browser / source layout / agent harness 묶음으로 커밋/푸쉬/TestFlight 업로드하기 전에 잼민이 `서린` 관점의 release false-confidence 리뷰를 요청했습니다.
- **조치 결과**:
  - 덱스가 버전 truth, release note, `validate_version`, focused 11/13-inch tests, generic build, archive/export/upload를 직접 검증했습니다.
  - closeout 전 새 release-specific 물리 handoff는 도착하지 않았습니다. 이전 project-browser/agent-harness handoff는 이미 검토 반영했습니다.
  - TestFlight build `50`은 `VALID` / `INTERNAL_ONLY`, delivery UUID `e1cd0cb8-baa5-4f8a-9c8b-bc936c536d63`로 확인했습니다.

## 🔍 15. 구조 리팩터 감사 요청 및 덱스 closeout (2026-06-22)
- **내용**: 가로/세로/편집/일반 모드, Release/Beta/Common, UI/UX/Common-Core 기준의 구조 리팩터와 2,000줄 이하 파일 제한 달성 여부를 잼민이 `한결` 관점으로 감사 요청했습니다.
- **조치 결과**:
  - 물리 handoff `.agents/sentinel/handoffs/review_refactor_structure_audit_20260622.md`가 도착했고, 판정은 `ACCEPT (with caution on PBXProj Membership)`였습니다.
  - 덱스가 로컬 folder inventory, long-file audit, `git diff --check`, `validate_version`, 11-inch / 13-inch simulator tests, generic iOS build로 closeout했습니다.
  - 결과적으로 `UI/Release/Landscape/EditMode`, `UI/Release/EditMode`, `UI/Release/NormalMode`, `UI/Release/Mode`, `UX/Common/Orientation/{Landscape,Portrait}`, `UX/Common/Mode/EditMode` 구조가 생겼고 최장 파일은 1,957줄입니다.
  - 전체 `ContentViewModelTests` owner suite는 넓은 혼합 배치에서 suite-state 실패가 있었지만, 실패 목록의 import/recent-project 그룹과 monetization 그룹은 직접 실행 시 통과했습니다.

## 🔍 15. Metal default-candidate frame 900 hitch 리뷰 (2026-06-23)
- **내용**: Metal default-candidate 60초 playback metric에서 frame `900` 전후로 남는 drop outlier를 잼민이 `서린` / `한결` / `유진` 관점으로 검토했습니다.
- **조치 결과**:
  - `nearby_events` metric에서 `playback_active_subtitle_synced`와 `playback_performance_sample`이 frame `900` drop window 근처에 같이 나타나는 것을 덱스가 확인했습니다.
  - 잼민이가 지적한 `StyledSubtitleTextView` line-width `GeometryReader` preference feedback loop와 playback `selectedSubtitleID` publish cost를 `수정 채택`했습니다.
  - playback selection debouncing은 일반모드/편집모드의 선택, 하이라이트, 커서 싱크 동작을 바꿀 수 있어 첫 패치 후보에서 보류했습니다.
  - 다음 패치는 UI/UX 불변을 유지하면서 fit-to-text background measurement가 필요하지 않은 subtitle overlay 경로의 불필요한 line-width preference work를 줄이는 방향으로 잡았습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_frame_900_subtitle_entry_hitch_20260623.md`
  - 추가 handoff `.agents/sentinel/handoffs/review_playback_selected_subtitle_fastpath_risk_20260623.md`는 normal playback 중 `editorMode = .normal(selectedID:)` sync 제거를 `보류/기각`으로 권고했습니다. 덱스는 playback-to-edit target mismatch, shortcut navigation inconsistency, stop-focus restoration regression 위험을 채택해 sync 제거를 하지 않았습니다.

## 🔍 14. 01.00.14 이후 performance-only 최적화 리뷰 (2026-06-22)
- **내용**: 대표님 지시대로 UI/UX, 기능 추가/삭제, 동작 규칙 변경을 금지한 상태에서 playback timeline smoothness, touch latency, large media import, waveform/VAD extraction, subtitle boundary/diamond/overwrite gesture latency를 잼민이 `한결` / `서린` 관점으로 검토했습니다.
- **조치 결과**:
  - playhead snap candidate cache, VAD buffer capacity reservation, playback render-clock duplicate sync skip을 성능-only 변경으로 `ACCEPT` 판정했습니다.
  - tie-break 순서 보존, VAD 결과 불변, playback center 원칙 보존을 덱스 확인 포인트로 삼았고, focused tests와 11/13 simulator smoke로 확인했습니다.
  - 잼민이가 언급한 테스트 번들 로드 실패는 덱스 실제 실행에서는 재현되지 않았고, 11-inch / 13-inch focused test와 snapshot smoke가 통과했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_playback_timeline_smoothness_optimization_20260622.md`

## 🔍 13. 01.00.14 프로젝트 저장 / 릴리즈 리뷰 (2026-06-22)
- **내용**: `01.00.14 (49)` project-management closeout 직전, 잼민이 `한결` / `서린` 관점으로 local project save/load, Recent Projects 병합, Project 메뉴, 릴리즈 문서 누락, TestFlight false-confidence risk를 검토했습니다.
- **조치 결과**:
  - `RecentProjectStore.mergeManagedProjects`의 duplicate id 런타임 크래시 위험을 채택해 안전한 dictionary 병합으로 수정했습니다.
  - Save가 managed local project snapshot을 만드는 동작은 이번 owner 요청의 핵심 명세로 유지했습니다.
  - TestFlight `VALID`는 upload/package proof일 뿐 behavior proof가 아니라는 지적을 `implementation_plan.md`, `docs/test_result.md`, `docs/releases/RELEASE_v01.00.14.md`에 반영했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/review_project_save_load_release_01_00_14_20260622.md`

## 🔍 12. 01.00.13 개발문서 통합 리뷰 (2026-06-22)
- **내용**: `01.00.13 (48)` release 이후, 잼민이 `서린` 관점으로 active 개발 문서에 남은 stale truth와 과도한 dated notes를 검토했습니다.
- **조치 결과**:
  - `ACTION_ITEMS.md`는 완료된 stabilization 이력을 제거하고 남은 live queue 중심으로 줄여야 한다는 제안을 채택했습니다.
  - `test_result.md`는 최신 useful verification snapshot만 남기는 쪽으로 정리했습니다.
  - `lesson_n_learned.md`, `AUTOMATION_LOGGING.md`, `TAPTION_BRANDING.md`는 late-June edit-mode debugging과 live app-icon truth를 반영하도록 갱신했습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/20260621-233000-seorin-release-01-00-13-docs-consolidation-review.md`

## 🔍 11. 01.00.13 Build 48 changed-files 무결성 검증 (2026-06-21)
- **내용**: `01.00.13 (48)` release 직전, 잼민이 `서린` 관점으로 변경 파일과 release proof false-confidence risk를 검토했습니다.
- **조치 결과**:
  - 버전 truth, popup height double-subtract 방지, keyboard preservation/focus restoration, playhead navigation sync, 앱 아이콘 asset refresh 범위를 확인했습니다.
  - release-blocking issue 없음으로 `APPROVED` 판정을 받았습니다.
  - 덱스는 최종 commit/push/tag/TestFlight upload/device install을 직접 수행했고, 상세 proof는 `docs/releases/RELEASE_v01.00.13.md`와 `docs/test_result.md`에 남겼습니다.
  - 물리 산출물: `.agents/sentinel/handoffs/20260621-232000-seorin-release-01-00-13-changed-files-review.md`

## 🔍 10. 01.00.11 릴리즈 소스오브트루스 / 문서 closeout 리뷰 (2026-06-19)
- **내용**: `01.00.11 (46)` 버전업 직전, 잼민이 `서린` 관점으로 릴리즈 소스오브트루스와 문서 누락 위험을 좁게 재점검했습니다.
- **조치 결과**:
  - `AppVersion.swift`, `project.pbxproj`, `TaptionTests.swift`, `docs/releases/RELEASE_v01.00.11.md`를 같은 배치로 묶어야 한다는 closeout handoff를 회수했습니다.
  - `validate_version.sh`만으로는 `TaptionTests.swift`의 stale release assertion을 잡지 못하므로, release checkpoint test 실행을 필수 검증으로 채택했습니다.
  - App Store Connect duplicate build 방지를 위해 `CURRENT_PROJECT_VERSION`을 `46`으로 올리는 점, release note가 build/document/app version을 모두 포함해야 하는 점을 문서 truth에 반영했습니다.
  - frame-system 적용 범위는 `.landscapeEditing`만으로 서술하고, 나머지 3모드에 대한 과장 표현은 쓰지 않는다는 wording gate를 유지했습니다.

## 🔍 9. 01.00.09 릴리즈 단위 테스트 및 빌드 무결성 복구 (2026-06-16)
- **내용**: 01.00.09 빌드 스냅샷 변경에 따른 유닛 테스트 실패들을 해결하고, 시뮬레이터 빌드 시 발생한 `SubtitleFrameTrackView` 컴파일러 타입 체크 타임아웃 오류를 해소했습니다.
- **조치 결과**:
  - **버전 체크포인트 테스트**: `TaptionTests.swift` 내 하드코딩된 릴리즈 체크포인트 기대 버전을 현행 `01.00.09` 기준으로 업데이트하여 `versionMatchesCurrentReleaseCheckpoint` 테스트 실패를 교정했습니다.
  - **드래그 프리뷰 테스트**: `rightMoveInsertionCountsByEndFrame: true` 정책(오른쪽 드래그 시 end-frame 추월 판정) 적용에 맞추어 `bodyMovePreviewReordersNeighborBeforeCommit` 테스트의 `targetStartFrame`을 `75`에서 `95`로 변경, 이웃 재배열(reorder) 동작이 정상 유발되어 올바르게 검증되도록 교정했습니다.
  - **컴파일러 타임아웃**: `SubtitleFrameTrackView.swift` 내 `SegmentTimelineBlockView` 이니셜라이저 호출부에 인자로 들어가는 복잡한 서브 표현식들을 로컬 상수들로 각각 분해 정의하여, SwiftUI 타입 유추 복잡도로 인한 Swift 컴파일러 타임아웃 빌드 오류를 차단했습니다.
  - **최종 검증**: Main Target 빌드 성공 및 `TaptionTests` 전체 단위 테스트(150여 개)가 최종 100% 무결하게 통과(`TEST SUCCEEDED`)함을 입증했습니다.

## 🔍 8. 자막 이동 후 롤백 버그 수정 및 AV1 VLC Player 편집 모드 썸네일 구현 (2026-06-15)
- **내용**: (1) 자막 이동 후 무음 세그먼트(Gap) 네비게이션 시 롤백/플리커 현상을 수정하고, (2) AV1 VLC Player 편집모드(일시정지/탐색) 시 썸네일 미리보기를 구현했습니다.
- **조치 결과**:
  - **롤백 버그**: `beginSubtitleTextEditingCommon` 메소드 내에서 target `segmentID`가 Gap (무음) 세그먼트일 때 즉시 `completeSubtitleEditorTransferIfNeeded(focusedSegmentID:)`를 직접 호출하여 락을 조기 해제하여 비동기 unregister/blur 혼선에 의한 롤백 레이스를 해결했습니다.
  - **AV1 VLC 썸네일**: `requestAV1SoftwarePreviewThumbnail` 의 비동기 썸네일 생성 파이프라인을 복구하고, `VideoPlayerPanelView` 에 `isPlaying == false`일 때 `av1SoftwarePreviewImage` 를 Aspect Fit 형태로 오버레이하여 편집 시 썸네일 미리보기가 즉시 나오도록 구현했습니다.
  - 상세 내용은 `.agents/sentinel/handoffs/` 아래 물리 파일로 저장했습니다.

## 🔍 7. 자막 이동 가이드 및 무음 Overwrite 팝업 회귀 리뷰 (2026-06-14)
- **내용**: (1) 자막 오른쪽 이동 시 빨간 점선이 다음 세그먼트 내부에 침투하는 스냅 버그와 (2) 무음 세그먼트 1개 닫기 시 Overwrite 팝업이 다시 노출되는 회귀 현상을 분석했습니다.
- **분석 결과**:
  - **스냅 버그**: `constrainedSegmentMoveCursorFrame` 에서 오른쪽 스냅 예외 처리(`coveredSegmentMoveRowStartFrame`)가 빠져 있어 다음 자막 경계선을 타지 못하고 내부로 파고들었습니다.
  - **팝업 회귀**: (1) 제스처가 `singleEdgeMove`로 승격될 때 drag context 원본 rows가 현재 preview 상태로 잘못 갱신(re-capture)되어 판단 기준이 꼬였습니다. (2) 손가락 릴리즈(Release) 시 `frameSmoother` 에 오염된 smoothed frame을 그대로 써서, gap 경계선에 뗐음에도 1프레임 오버라이트된 상태로 판정되어 팝업이 유발되었습니다.
  - 관련 원인 및 시나리오 단위 테스트 설계를 `.agents/sentinel/handoffs/` 내 물리 파일로 저장했습니다.

## 🔍 6. AV1 편집 모드 진입/이탈 시 가시성 블랙아웃 근본 해결 리뷰 (2026-06-14)
- **내용**: AV1 소프트웨어 재생 상태에서 자막 편집 모드(키보드 팝업) 진입 후 화면이 검게 변하고, 종료 후 재생(play)을 눌러도 검은색 상태가 지속 복구되지 않는 중대한 라이프사이클 이슈의 근본 원인을 분석했습니다.
- **분석 결과**:
  - 자막 편집 모드(`.keyboardFocused` 레이아웃) 진입 시 레이아웃 스펙에서 `.videoPlayer` 가 배제되어 비디오 플레이어가 완전히 unmount 및 drawable이 파괴됩니다.
  - 편집 모드 종료 시 플레이어가 새로 마운트되지만, 활성 상태의 `av1SoftwarePlayer` 객체에 새로운 `VideoView` 가 재인스턴스화 없이 삽입되면서 drawable 포인터가 재바인딩되지 않고 유실되는 불일치가 발생합니다.
  - 따라서, 편집 모드 시에도 비디오 플레이어를 unmount 하지 않고 frame을 `.zero` 나 `opacity 0` 으로 유지(Preservation)하는 설계 구조와 검증 포인트를 `.agents/sentinel/handoffs/` 내 물리 파일로 정리했습니다.

## 🔍 5. 자막 이동 모드 오른쪽 이동 covered-row 패리티 리뷰 (2026-06-14)
- **내용**: 자막을 오른쪽으로 드래그 이동할 때 삽입 가이드(빨간 점선)가 다음 자막 세그먼트 내부 영역에 맺히는 스냅 오류를 분석했습니다.
- **분석 결과**:
  - `SubtitleFrameTrackGestureManager+Move.swift` 의 `constrainedSegmentMoveCursorFrame` 에서 왼쪽 이동(`direction == .left`) 시에만 인접 자막 `endFrame` 스냅(`coveredSegmentMoveRowEndFrame`)을 지원하고 있습니다.
  - 오른쪽 이동 시에는 이 대칭적인 락킹 규칙이 누락되어 인접 자막 내부로 침범 시 다음 자막 시작선(`startFrame`)에 정렬되지 못합니다.
  - 따라서 오른쪽 이동을 위한 `coveredSegmentMoveRowStartFrame` 헬퍼 함수를 신설 및 추가 분기 적용하는 대칭적 설계와 테스트 시나리오를 `.agents/sentinel/handoffs/` 내 물리 파일로 남겼습니다.

## 🔍 4. AV1 소프트웨어 재생 자막 편집 모드 진입 시 가시성 리뷰 (2026-06-14)
- **내용**: AV1 소프트웨어 재생(VLC) 상태에서 자막 편집 모드(키보드 팝업)로 진입할 때 화면이 검게 변하는(black screen) 가시성 장애의 근본 원인을 분석했습니다.
- **분석 결과**:
  - 키보드 상승에 따른 에디터 가용 프레임 축소로 `VideoPlayerPanelView` 및 `SwiftVLC.VideoView` 가 리사이즈되어 drawable 컨텍스트가 재조정됩니다.
  - 이 과정에서 비디오가 **일시정지(paused)** 상태일 경우, VLC 소프트웨어 디코더는 새 프레임을 자율 드로잉하지 않고 대기하여 화면이 갱신되지 못하고 검게 유실됩니다.
  - 리사이즈 완료 직후 `SwiftVLC.Player.nextFrame()` 을 명시적으로 호출하여 새로운 bounds의 버퍼를 갱신해 주어야 하며, 이에 대한 설계 계약을 `.agents/sentinel/handoffs/` 내 물리 파일로 저장했습니다.

## 🔍 3. 잼민이 일감 수신 알림 포맷 및 가시성 개선 (2026-06-14)
- **내용**: 잼민이(Antigravity)가 백그라운드 watchdog에 의해 일감을 위임받아 돌 때, 사용자가 이 채팅창에서 작업 진행 상황을 직관적으로 인지할 수 있도록 알림 포맷을 수정했습니다.
- **수정 사항**:
  - `ios/Scripts/jammini_delegate.sh` [jammini_delegate.sh](file:///Users/u_mo_c/Documents/taption/ios/Scripts/jammini_delegate.sh#L274) 내부의 `notify_msg` 변수 값을 봇 이모지와 체크리스트 클립 이모지가 포함된 가독성 있는 한글 정보 포맷인 `🤖 [Jammini Working] 역할: ${role} | 범위: ${scope:-작업 분석} | 📋 일감 수신: ${clean_request}` 로 수정했습니다.
- **검증 결과**:
  - 수동으로 bootstrap 명령어(`ios/Scripts/jammini_delegate.sh --bootstrap --conversation-id 67a9ac39-8ced-4435-9891-59650bb28e76`)를 수행하여 채널 바인딩 갱신 시, 이 활성 루트 대화방에 알림 메시지가 실시간으로 예쁘게 노출되는 것을 확인 및 검증하였습니다.

## 🔍 1. 잼민이 통신 ACK 재확인 및 review 산출물 기반 개발문서 보강 (2026-06-12)
- **내용**: 잼민이 통신 경로와 최근 review/audit 산출물을 다시 확인하고, 그 결과를 협업 운영 문서와 히스토리에 반영했습니다.
- **통신 확인 결과**:
  - 처음에는 helper가 root project conversation에 `DEX_TASK_PACKET`만 남기고 실제 worker를 깨우지 못하고 있음을 확인했습니다.
  - 이후 실제 Jammini 대상이 root의 child인 `Teamwork Multi-Agent Team` conversation이라는 점을 재확인했고, 그 대상에 직접 probe를 보내 root에 `ACK | 잼민이 | team route probe`가 올라오는 것을 확인했습니다.
  - 이 결과를 바탕으로 helper 기본 목적지를 팀 conversation 우선으로 수정하고, 새 채팅에서 통신 이상이 의심될 때는 `--status` 확인 후 실제 ACK probe까지 봐야 한다는 점을 [AGENTS.md](../AGENTS.md)와 [cooperation.md](cooperation.md)에 반영했습니다.
- **이번에 확인한 잼민이 산출물 핵심**:
  - `.agents/orchestrator_review/handoff.md`, `.agents/auditor_review/handoff.md`, `.agents/victory_auditor/handoff.md`, `.agents/sentinel/handoff.md` 기준으로, 이전 review batch에서 다음 다섯 축의 개선과 검증 완료 기록을 재확인했습니다.
  - `CADisplayLink` retain cycle 정리
  - `StoreKit` 비동기 task의 `[weak self]` capture 보강
  - `TimelineViewportState.followPlayheadCentered()`의 redundant update early return
  - `TimelineTrackpadUIView` 해제 시 pending `DispatchWorkItem` cancel
  - double-tap threshold 상수의 `TimelineTrackpadGesturePolicy` 중앙화
- **검증 이력 메모**:
  - 잼민이 handoff에는 generic iOS build 성공, focused simulator tests 성공, 그리고 별도 victory audit의 `TaptionTests` 전체 green 기록이 남아 있습니다.
  - 이 문서는 잼민이 산출물의 원문을 대체하지 않고, 어떤 결과를 개발 운영 규칙에 채택했는지 추적하기 위한 인수인계 레이어로 유지합니다.

## 🔍 2. 한-영 용어 매핑 사전(term_mapping.md) 보강 및 자동 업데이트 규칙 정비 (2026-06-12)
- **내용**: 사용자와 에이전트 간의 용어 소통 혼선을 방지하기 위해 용어 사전 파일([term_mapping.md](term_mapping.md))을 상세 보강하고 에이전트의 개발 지침([AGENTS.md](../AGENTS.md))을 수정했습니다.
- **주요 용어 정의 추가**:
  - **ㄴ 핸들 / 레이아웃 조절 핸들 / 코너 핸들**: `LShapeHandle` / `EditorLayoutSplitHandleLayer` (비디오 플레이어 좌하단 모서리에 그려지는 `ㄴ` 자 모양 드래그 핸들).
  - **덮치기 / 덮치기 동작**: `resolvedSingleEdgeOverwriteAdjustment` (좌우 화살표 핸들을 끌어서 인접 자막/무음을 침범해 덮어쓰고 늘리는 양방향 동작).
  - **덮치기 팝업**: `SubtitleMergeProposalPopupView` / `SubtitleSelectionActionPopupView` (덮치기 발생 시 터치 위젯 위에 뜨는 Overwrite 버튼 포함 2x2 팝업).
  - **자막 경계 / 세그먼트 경계**: `SubtitleBoundaryEdge` (`.start`/`.end`) / `SubtitleBoundaryFrameRange` (세그먼트의 시간적 범위선).
  - **자르기 / 슬라이스**: 플레이헤드 아래 빨콩(`redKnobCenterY`)을 하향 스와이프하여 자막을 쪼개는 제스처.
  - **밀기 / 밀기 동작**: 자막 경계 조절 시 뒤의 인접 자막들이 삭제되거나 덮어쓰이지 않고 뒤로 밀려나는 동작(Ripple Edit 형태).
  - **자동인식 / 자동음성인식 vs 받아쓰기 / 음성인식**: 비디오 음성 분석을 통한 자동 자막 생성(`autocaption`)과 마이크를 통한 사용자 목소리 텍스트 입력(`VoiceSegmentSpeechInput`)의 차이를 명확히 구분.
  - **세모 / 네모 (줌 Preset 버튼)**: 세모는 8초 구간 줌, 네모는 화면 맞춤 줌으로 용어 사전에 정식 등록.
- **에이전트 행동 규칙 추가**:
  - 개발 진행 중 정의나 보강이 필요한 용어(모호한 명칭, 기능 명칭 등)가 발견되면 에이전트가 사전에 자동으로 추가 기재하고, 이를 사용자에게 보고 및 피드백 요청하도록 `AGENTS.md` 유지 규칙에 명문화함.
