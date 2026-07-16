# Phase 14 — TTS 구현 핸드오프 (origin/phase14, build-unverified)

작성: 2026-07-16 (KPD). 기준: 최신 origin/main. 스코프: Phase 14(N1~N13)만.
전부 **build-unverified** — Dex 빌드/기기검증 대기. 불변(120Hz·undo·접근성) 훼손 없음
(신규 코드는 순수 엔진/모델 + 어댑터, 상호작용 경로·프레임그리드 무변경).

## 델리버드 (코드 + 테스트 동봉)

경로: `ios/Taption/Core/Release/Speech/TTS/`, 테스트 `ios/TaptionTests/Core/TTS/`.
xcodeproj는 synchronized folders라 신규 .swift 자동 컴파일(pbxproj 편집 불필요).

| 항목 | 파일 | 성격 |
|---|---|---|
| N1 보이스 소스 해석 | `TTSVoiceCatalog.swift` | 순수(테스트 완비) |
| N1 합성 엔진 프로토콜/모델 | `TTSSynthesisEngine.swift` | 순수 |
| N1 AVFoundation 어댑터 | `AVSpeechTTSEngine.swift` | **기기검증** |
| N8 길이추정+속도맞춤 | `TTSRateFitter.swift` | 순수(완비) |
| N11 문장부호 억양 | `TTSProsodyAnnotator.swift` | 순수(완비) |
| N10 발음사전 모델/스토어 | `PronunciationDictionary.swift` | 순수(완비) |
| N10 발음 적용기 | `PronunciationApplier.swift` | 순수(완비) |
| N7 화자 보이스 맵 | `SpeakerVoiceMap.swift` | 순수(완비) |
| N3/N4/N6 더빙 플래너 | `DubbingTrackPlanner.swift` | 순수(완비) |
| N4 번역 seam + 오케스트레이터 | `DubbingTrackBuilder.swift` | 순수(fake로 완비) |
| N13 타이밍 재보정 | `TTSTimingRecalibrator.swift` | 순수(완비) |
| N9 웨이브폼 provenance | `TTSWaveformProvenance.swift` | 순수(완비) |
| N12 배치 더빙 계획 | `BatchDubbingPlan.swift` | 순수(완비) |
| N5 프리뷰 요청빌더/컨트롤러 | `TTSPreviewController.swift` | 빌더 순수(완비)+컨트롤러 기기검증 |
| N2 온디바이스 조사 | `docs/.../phase14_N2_ondevice_tts_feasibility.md` | 오너 보고 문서 |

**엔진 추상화 핵심**: 모든 플래너/빌더/재보정은 `TTSSynthesizing` 프로토콜에만 의존.
→ 오픈모델(N2) 채택 시 어댑터만 교체하면 N3~N13 무수정 재사용.

## UI 배선 seam (Dex/후속 — 터치표면이라 기기검증 필요)

엔진은 준비됐고 아래 훅만 연결하면 된다. 상호작용 경로 편집이라 KPD는 미착수(오너
확정 트리거/기존 뷰 충돌 회피).

- **N1 권한/안내**: 설정 또는 온보딩에서 `AVSpeechTTSEngine.requestPersonalVoiceAccess()`;
  `TTSVoiceResolution.suggestsPersonalVoiceTraining`가 true면 "설정에서 15분 훈련" 안내.
- **N3 "나머지 채우기"**: 대본 모드 하단메뉴 원탭 → `DubbingTrackPlanner.jobs(coverage:.fillGaps(recorded))`
  → `DubbingTrackBuilder.build` → 빈 오디오 세그먼트 삽입 → `TTSTimingRecalibrator`.
- **N4/N6 더빙 트랙**: 메뉴 액션 → 플래너 `.full` (+ N4는 `TranslationProviding`로 번역
  텍스트 주입) → 빌더. (N4 번역 provider는 아래 이월.)
- **N5 프리뷰**: 세그먼트 롱프레스 → `TTSPreviewController.preview(TTSPreviewRequestBuilder.requests(...))`.
- **N7 화자 보이스 배정 UI**: 화자 패널에 `SpeakerVoiceMap`/`SpeakerVoiceAssigner` 노출.
- **N8 초과 빨강**: `DubbedSegment.overflowsLimit`(또는 `TTSRateFitter.Fit.overflowsLimit`) →
  에디터 행 빨강 표시(기존 행 컬러 정책 연동).
- **N9 웨이브폼 색**: `TTSWaveformProvenanceClassifier.regions` → `DetailedWaveformView`
  육성/합성 색 구분; 탭 → `reRecordTarget`로 재녹음.
- **N10 발음사전 편집기**: 단어교정노트 UI 패턴 재사용, `PronunciationDictionaryStore`로 영속.
- **N12 배치 더빙 체크박스**: Batch Studio 큐테이블(Phase 10) → `BatchDubbingOptions`/`BatchDubbingExpansion`.

## 교차 phase 의존 (main 미포함 — 이월)

- **N4 번역 provider**: 실제 `TranslationProviding` 구현(Apple Translation, iOS 17.4+,
  UI 세션 바운드)은 미탑재. 현재 `IdentityTranslationProvider`(no-op)로 동일언어 더빙만
  동작. 번역 기능 랜딩 시 어댑터 1개 추가로 N4 완성.
- **N7 화자분리(그룹 J)**: 화자 목록/색은 J 소관. `SpeakerVoiceMap`은 이미 정규화 화자ID
  키라 J 랜딩 시 그대로 호환.
- **N12 Batch Studio(Phase 10)**: 큐테이블 UI가 Phase 10 브랜치. 옵션/확장 모델만 선제 제공.
- **오디오 트랙 조립**: 빌더는 세그먼트별 오디오 파일 + 실측 타이밍을 산출. 이를 단일 더빙
  트랙으로 이어붙이거나 타임라인 오디오에 mux하는 `AVMutableComposition` 삽입은 미디어
  레이어 seam(기기). 세그먼트별 파일/타이밍 계약은 확정.
- **영속 디렉토리 배선**: `PronunciationDictionaryStore` 디렉토리 = Application Support,
  `SpeakerVoiceMap`은 `.taptionproj`(Phase 12 T1)에 프로젝트 스코프로 직렬화 — 기존
  프로젝트 스토어에 연결 필요.

## 알려진 단순화 (후속 정제 후보)
- 빌더는 세그먼트당 **단일 발화**로 합성(whole-utterance prosody). 문장 단위 분할 합성 +
  오디오 이어붙임은 정제 항목(프리뷰 N5는 이미 문장 분할 지원).
- `TTSDurationEstimator`는 사전(prior). 실측은 합성 후 `measuredDuration`이 정답(N13).

## 자체검증 (device-free)
- 순수 엔진/모델 전부 `@Test`(괄호) 동봉, `@testable import Taption`, `#expect`.
- 테스트 실행수 확인은 Dex 빌드 레인에서 `-only-testing:TaptionTests/…TTS…` (괄호 셀렉터)
  + xcresult 실제 실행수 대조 권장(0-test false pass 방지).
