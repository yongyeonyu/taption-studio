DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T005310Z-cpd
TIMESTAMP=2026-07-06T00:56:51Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T005310Z-cpd.json

역할: 크피디 (KPD)
범위: refactor longest Swift files over 3000 lines — split 후보/리스크 제안 (직접 수정 없음, handoff only)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md (계약 확인)
- ios/TaptionTests/UI/ContentViewModelTests+Import.swift (~4490줄, test target)
- ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift (~4290줄, PRODUCTION)
- ios/TaptionTests/UI/ContentViewModelTests.swift (3252줄, test target)

결론:
- 세 파일 모두 기능 변경 없이 물리 분리가 가능하나, 컴파일 영향 등급이 다르다. **가장 안전한 순서**는 (1) Whisper 프로덕션 파일에서 self-contained 캐시 타입 추출 → (2) 두 test 파일의 공용 fixture를 internal 지원 파일로 먼저 뽑고 → (3) 그 다음에 @Test 그룹을 extension 파일로 이동. 세 파일 공통 핵심 리스크는 Swift `private`/`fileprivate`가 **파일 스코프**라서, 같은 type을 여러 파일 extension으로 쪼개면 cross-file private 호출이 전부 깨진다는 점이다. 프로덕션 파일의 두 `extension ContentViewModel` 분리는 private-usage 감사 전에는 착수 금지 권고.
- 모든 신규 .swift는 `taption.xcodeproj` target membership 등록이 필요(순수 텍스트 이동만으로 컴파일 안 됨) — 이건 덱스 프로젝트파일 작업이다.

findings:

[F1] ContentViewModelTests+Import.swift (test) — 구조: imports(1-8) / 독립 struct `ContentViewModelClearCacheTests`(10-42) / `extension ContentViewModelTests` 80× @Test(44-4224) / file-private fixtures(4225-4490: makeNLESaveClip, makeNLEPhotoClip, appendNLEMetadataClip, waitForAutomationEvent×2, actor BurnedExportProgressRecorder, temporaryNLEVideoURL, makeTinyNLEVideo, makeNLEPixelBuffer, enum ContentViewModelNLEVideoError).
  - 최우선(리스크 최저): `ContentViewModelClearCacheTests` struct(10-42)를 `ContentViewModelClearCacheTests.swift`로 이동. 독립 struct, 공용 helper 미사용 → 컴파일 커플링 0.
  - 그다음(리스크 낮음): @Test를 이름 기준 그룹으로 `extension ContentViewModelTests {}` 파일 분할 — (a) import/companion pairing(≈44-1200), (b) NLE clip ops delete/move/split/gap/merge/join(≈1322-3690), (c) multisource composition/waveform(≈2629-3600), (d) project save/reopen/autosave(≈3693-4224).
  - 리스크: fixtures(4225-4490)가 `private`(파일스코프). 이동된 @Test가 makeTinyNLEVideo/makeNLESaveClip/waitForAutomationEvent/BurnedExportProgressRecorder 등을 호출하면 접근 불가로 깨짐. → 완화: fixtures를 `ContentViewModelNLETestFixtures.swift`로 먼저 추출하고 `private` 제거(internal화). test target이라 앱 노출 영향 없음.

[F2] ContentViewModel+WhisperProgressiveRecognition.swift (PRODUCTION) — 구조: imports(1-3) / private struct ×2(WhisperMenuRecognitionMediaSource:5, WhisperProgressiveSnapshotApplyPlan:13) / internal struct ×4(WhisperRecognitionVADWindowPlan:55, SharedClipAudioCache:76, Lease:81, ReleaseResult:89) / actor WhisperRecognitionSharedClipAudioCacheStore(96-241) / `extension ContentViewModel` #1(243-1633: progressive snapshot apply·playback coalescing·protected ranges·cleanup·placeholder timeline·runtime fields) / `extension ContentViewModel` #2(1635-~4290: menu model select/download/update/delete·startWhisperRecognition·stopWhisperRecognition·performWhisperMenuRecognition·VAD window plan·prewarm·menu state).
  - 최우선(리스크 최저, free win): shared clip-audio-cache 묶음 = internal struct(55-95) + actor(96-241)를 `WhisperRecognitionSharedClipAudioCache.swift`로 추출(≈190줄). 전부 `internal`+`nonisolated`+self-contained 저장 타입, ContentViewModel private 미참조. 참조측은 module-visible라 접근자 변경 불필요.
    (검증 필요: 이 actor/struct 본문이 파일스코프 private 심볼을 참조하지 않음을 덱스가 grep 재확인.)
  - 리스크 높음(감사 전 보류): 두 `extension ContentViewModel` 분리. 현재 한 파일이라 양 extension의 ~40개 `private func`가 상호 가시. 두 파일로 쪼개면 cross-extension private 호출이 전부 컴파일 에러. + top의 두 `private struct`도 파일스코프라 각 소비 extension과 함께 옮기거나 internal 승격 필요. → **선행 조건**: private/fileprivate 심볼의 cross-extension 사용 전수 감사 후 필요한 것만 internal 승격.

[F3] ContentViewModelTests.swift (test) — 구조: imports(1-7) / `@MainActor struct ContentViewModelTests`(10) init(11-15) / private helper withInternalAdminMode(17)·createCompleteWhisperMenuModelFixture(29) / ~85× @Test(46-3190) / trailing private helper makeNLERecognitionClip(3191)·makeWhisperProgressiveSnapshotPacket(3228). 단일 struct, trailing top-level 타입 없음, 3252줄 종료.
  - 그룹(이름 기준): playback publish/projection(46-680) / progressive snapshot + boundary-drag deferral(684-1520) / proof·runtime fields(1489-1730) / whisper menu model hydrate·download·delete(1837-3190) / VAD·auto-caption start(2391-2700).
  - 후보: 위 그룹을 `extension ContentViewModelTests {}` 파일로 분할(예: +WhisperMenu, +ProgressiveSnapshot, +PlaybackPublish).
  - 리스크: 4개 private helper(withInternalAdminMode, createCompleteWhisperMenuModelFixture, makeNLERecognitionClip, makeWhisperProgressiveSnapshotPacket)가 struct 멤버 `private`=파일스코프. 이동된 @Test가 이를 호출하면 깨짐(특히 menu 그룹이 createCompleteWhisperMenuModelFixture/makeNLERecognitionClip 의존). → 완화: 이 helper들을 지원 파일로 추출·`private` 제거 선행.
  - 중요: F1(+Import)과 F3은 **같은 `struct ContentViewModelTests`를 확장**. 두 파일의 fixture를 각자 분리하면 중복/충돌 위험. → 두 파일 공용 fixture를 단일 `ContentViewModelTestSupport.swift`(internal, `@MainActor extension ContentViewModelTests`)로 통합 권고.

defer:
- Whisper 프로덕션의 두 `extension ContentViewModel` 분리는 private cross-reference 전수 감사 완료 전까지 보류. 우선 F2 캐시 추출만 착수.
- taption.xcodeproj target membership 등록/`@MainActor` extension 표기/`#if DEBUG` 프루프 게이트가 helper span에 걸쳐 있는지 확인은 덱스 실적용 단계로 이관.
- 실제 파일 이동/치환·빌드·테스트 실행은 하지 않음(KPD 범위 밖, 덱스 owner).

덱스 확인 포인트:
1. 신규 .swift 각 파일의 target membership(Taption / TaptionTests) 등록 방식 — 가장 큰 non-텍스트 리스크.
2. F2: 캐시 타입 추출(안전 win) 먼저 → 이후 두 extension 분리 전 `private`/`fileprivate` cross-extension 사용 감사.
3. 두 test 파일: 이동 전 공용 private fixture를 단일 internal 지원 파일로 통합하고 `private` 제거.
4. 이동 대상 span에 `@MainActor`/`#if DEBUG`/proof-only 컴파일 가드가 걸려 파일 경계로 동작이 바뀌지 않는지 확인.
5. dirty worktree(WaveformPanelView.swift, 기존 handoff 파일 등) 보존 — 이번 제안은 그 변경과 무관.
