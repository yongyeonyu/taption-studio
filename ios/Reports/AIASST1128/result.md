# AIASST1128 — AI 기능 연동 설계와 1단계 MVP (FEAT-031)

- 요청: 대표님, 2026-11-28 (세션 지시). 기준 소스 `d933748ed`(00.03.72 / 378) + 다른 세션의 저장 경로 미커밋 변경(손대지 않음).
- 범위: 4가지 AI 기능(① STT 문맥 교정·Scribble 후보, ② 화자 분리·톤 교정, ③ 펜 여백 메모 → AI 일괄 편집, ④ 하이라이트·무음·추임새 탐지)의 아키텍처, 크레딧 보호 설계, 1단계 MVP 1차 구현.
- 이번에 하지 않은 것: 실제 클라우드 호출, 키 생성, Worker 배포, 크레딧 사용, 앱 화면 연결(`ContentViewModel*`은 다른 세션 작업 중), 커밋.

## 0. 결론 요약

| 항목 | 상태 |
|---|---|
| 아키텍처 | 1단(온디바이스, 무료)이 항상 먼저 돌고, 2단(Bedrock/Deepgram)은 **`finalier-ai-relay` Cloudflare Worker**만 거칩니다. 앱에는 외부 AI 키가 없고, 앱은 App Attest 기기 토큰으로만 중계에 접근합니다 |
| 크레딧 보호 | 앱 관문(사전 차단) → 캐시(같은 요청은 다시 보내지 않음) → 사전 필터(의심 자막만 전송) → Worker 관문(BOKKI `ai-gate.js` 순서: 체험/권한 → 월 예산 → 일 한도 → 분당 → 동시 1건) → 실패는 과금 없이 온디바이스로 대체 |
| 1차 구현 | `TaptionSpeechPolicy/AIAssist/` 순수 정책 5개 파일: 추임새·무음 탐지(④ 온디바이스), 호출 관문, 응답 캐시, 실패 처리, 문맥 교정 사전 필터·검증·후보 병합(①). 네트워크 코드 없음 |
| 테스트 | 패키지 `swift test`(아래 "증거") |
| 대표님 결정 필요 | 기존 정책(BYOA, 앱 소유 중계 금지)을 바꿀지, Pro 크레딧 판매 방식, Deepgram 음성 전송 허용 여부 — 7절 |

## 1. 현재 코드 구조 확인 결과(근거)

| 영역 | 현재 소유자(파일) | AI 연동 관점 |
|---|---|---|
| STT | `Packages/TaptionSpeechRuntimeKit/Whisper/`, `ContentViewModel+WhisperRecognitionExecution.swift`, `+WhisperProgressiveRecognition.swift`; 결과는 `TranscriptSnapshotStore.swift`(세대 번호 있는 불변 스냅샷) | 클라우드 교정은 이 스냅샷 세대(revision)에 묶어야 오래된 결과를 거를 수 있음 |
| 화자 분리 | `Core/Release/Speech/SpeakerDiarization*.swift`(엔진 카탈로그·모델 설치·안정 ID), 병합 `ContentViewModel+SpeakerDiarization.swift`(타이밍·수동 화자 호환 시에만 병합) | Deepgram 결과도 같은 "음향 배정" 입력으로 넣으면 병합 규칙을 재사용 |
| 교정 | `Core/Release/Speech/SubtitleProofreadingRuntime.swift`(FoundationModels, `NSRange` 단어 후보, source enum), `Core/Release/AI/WordCorrectionAppleReviewRuntime.swift`, 단어 교정 학습 `Core/Common/SubtitleLearning/` | ①의 밑줄·후보는 이 후보 모델(UTF-16 범위)에 맞춰 설계 |
| AI 설정 | `Core/Release/AI/AIProviderCapabilityRegistry.swift`(능력: translation/proofreading/training, 원격 실행 fail-closed) | 중계 경로가 생기면 여기서 provider/능력을 선언 |
| VAD·파형 | `ContentViewModel+WhisperRecognitionVAD.swift`, `AISSProjectVADAssetStore.swift`, `Core/Engine/Waveform/` | ④ 무음 탐지 입력(프레임 단위 발화 구간) |
| AI 요약 | 소유자 없음(PENCIL1128 5.4: 올가미 액션 바에 자리만 예약) | ④의 Bedrock 하이라이트·챕터 단계에서 새 소유자로 정의 |
| 외부 AI 정책 | `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`, ADR `EXTERNAL_AI_CONNECTION_DESIGN.md`(FEAT-028) | **충돌**: 2026-11-25 결정은 사용자 키 직접 호출(A안)이고, "앱 소유 서버에서 받은 키/토큰"과 "검토 전 중계 서버"를 금지. 이번 지시(앱 크레딧 + Workers 중계)는 C안으로의 전환 → 7절 결정 1 |
| BOKKI Plan 중계 | `taption plan/server/trip-relay/src/`: `ai-gate.js`(체험→예산→한도→분당 6회→동시 1건, 성공 시에만 차감), `bedrock.js`(SigV4 Converse, 기본 `us.amazon.nova-lite-v1:0`), `ai-pricing.js`, `api-usage.js`, `voyage.js`(`VOYAGE_CAPS`), `app-store.js`(StoreKit JWS 검증) | 재사용 가능. **App Attest 코드는 없음**(검색 0건) → 새로 만들어야 함 |
| 펜 기획 | `ios/Reports/PENCIL1128/result.md` 3.3(지그재그 30% 겹침, 2초 Undo 토스트), 5.1(Scribble 400ms 정지 후 후보, 후보 원천 우선순위), 5.2(밑줄 스키마 없음) | ①③④의 펜 상호작용은 이 기준을 그대로 따름 |

## 2. 아키텍처 — 온디바이스 vs 클라우드 중계

```text
                  ┌──────────── iPad / iPhone (FINALiER) ─────────────┐
 Whisper·VAD·화자 │ 1단 온디바이스(항상, 무료, 오프라인)                 │
 (기존 소유자)    │  - Whisper STT, Apple Speech                        │
                  │  - SpeakerDiarization(1차 화자)                      │
                  │  - SubtitleProofreadingRuntime(FoundationModels)    │
                  │  - SpeechCleanupCandidateDetector(추임새·무음) ★    │
                  │  - ContextCorrectionPrefilter(의심 자막 선별) ★     │
                  │            │ (Pro + 프로젝트 동의 + 전송 요약 확인)  │
                  │  AIAssistCallGate ★ → AIAssistResponseCache ★       │
                  │            │ 캐시 미스만                              │
                  │  AIAssistRelayTransport(앱에서 유일하게 호스트 이름) │
                  │   App Attest 토큰 + 요청별 assertion               │
                  └────────────┼─────────────────────────────────────┘
                               │ HTTPS (자막 텍스트 / 동의 시 음성만)
                  ┌────────────▼──────── finalier-ai-relay (Worker) ───┐
                  │ /v1/attest   App Attest 검증 → 24h 기기 토큰       │
                  │ 관문: 권한(StoreKit JWS) → 월 예산 → 일 한도 →      │
                  │       분당 → 동시 1건 → 입력 크기 → KV 캐시(멱등)  │
                  │ /v1/subtitle/context-check ─┐                      │
                  │ /v1/subtitle/tone           ├─ Bedrock Converse     │
                  │ /v1/memo/interpret          │  (SigV4, 키는 secret) │
                  │ /v1/highlights              ┘                      │
                  │ /v1/stt/diarize ─────────── Deepgram (음성)         │
                  │ /v1/search/embed ───────── Voyage (선택)            │
                  │ 지출 장부(ai-pricing), 본문 미기록, 실패 무과금     │
                  └────────────────────────────────────────────────────┘
★ = 이번 1차 구현(`ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/`)
```

### 2.1 원칙

- **온디바이스 우선, 클라우드는 보강.** 클라우드 결과가 없거나 실패해도 기능은 1단 결과로 동작합니다. 클라우드는 "후보를 더 정확하게" 만들 뿐 필수 경로가 아닙니다.
- **제안만, 적용은 사용자.** 모든 AI 결과는 불변 스냅샷(세대 N)에 대한 제안이며, 사용자가 승인하면 기존 자막/타임라인 명령으로 Undo 1회에 반영합니다. 세대가 바뀌면 그 제안은 폐기(stale)합니다(ADR 규칙 유지).
- **보내는 것 최소화.** Bedrock에는 자막 텍스트와 cue ID만, Deepgram에는 동의 시 추출 음성(16 kHz 모노, 영상 없음)만 보냅니다. 영상·썸네일·프로젝트 파일은 절대 보내지 않습니다.
- **키는 Worker secret에만.** 앱 번들에는 외부 AI 키·중계 키가 없습니다. 앱이 가진 것은 App Attest로 발급받은 단기 기기 토큰뿐입니다.
- **원본 데이터·편집 의미 보존.** 프레임 경계·FPS·자막 타이밍은 정책 계층이 바꾸지 않습니다(④도 프레임 범위만 제안).

### 2.2 인증 — App Attest 가드(BOKKI에 없어 새로 설계)

1. 앱: `DCAppAttestService.generateKey()` → 서버 challenge의 SHA-256으로 `attestKey` → `POST /v1/attest {keyId, attestation, challenge}`.
2. Worker: Apple App Attest 루트 인증서 체인, `rpIdHash = SHA256(<TeamID>.<bundle ID>)`, counter 0, 운영 aaguid 확인 → 공개키·counter를 D1에 저장 → 24시간 기기 토큰 발급.
3. 과금 요청마다: 헤더에 기기 토큰 + `generateAssertion(SHA256(body ‖ nonce))`. Worker는 서명과 counter 증가를 확인합니다(재전송 차단).
4. 권한: Pro 여부는 StoreKit 2 서명 거래(JWS)를 `app-store.js` `verifySignedTransaction` 방식으로 검증(번들 ID·상품 ID만 FINALiER 값으로).
5. 시뮬레이터는 App Attest를 지원하지 않으므로 Worker **dev 환경에서만** 디버그 토큰을 허용합니다(운영 Worker는 거부).
6. 실패 시 401 → 앱은 한 번만 재인증 후 재시도(`AIAssistFailurePolicy` `.reattestThenRetry`), 두 번째는 중단.

### 2.3 기능별 설계

**① STT 오인식 문맥 교정 + Scribble 후보**

1. Whisper 완료(또는 사용자가 "AI 교정" 실행) → `ContextCorrectionPrefilter`가 의심 cue만 고릅니다: 용어집에 없는 영문·숫자 토큰, Whisper 저신뢰 단어, 사용자가 직접 선택한 행. 이미 검사한 같은 문장(지문 일치)은 다시 보내지 않습니다.
2. 12,000자 이하 묶음으로 `/v1/subtitle/context-check` 1회 호출(Bedrock 경량 모델). 요청에는 요청 ID·세대·언어·용어집·`{cueID, text}`만.
3. 응답은 `ContextCorrectionProposalValidator`가 검증: 스키마·요청 ID·세대 일치, 알려진 cue, UTF-16 범위가 실제 원문과 일치(틀리면 원문이 한 번만 나올 때 위치 보정, 아니면 거부), 글자(grapheme) 경계, 후보 정리(공백·중복·원문 제거, 최대 3개), 같은 cue 안 겹침 거부.
4. 통과한 제안 = 자막 편집기/타임라인 블록의 밑줄(점선, 발표 상태는 새 `UI/Release/Features/AIAssist/` 소유).
5. 펜 탭(밑줄 위) 또는 Scribble로 단어 교체 후 400ms 정지(PENCIL1128 5.1) → 팝오버 칩 2~3개. `ContextCorrectionCandidateMerger`가 우선순위대로 합칩니다: 프로젝트 용어집 → 온디바이스 교정(`SubtitleProofreadingRuntime`) → 사용자가 전에 고친 단어 → 클라우드 문맥 후보 → Scribble 원문. **팝오버 표시 시에는 새 클라우드 호출을 하지 않습니다**(미리 받은 결과만 사용 → 지연 0, 반복 과금 0).
6. 칩 선택 → 기존 `wordReplacement` 경로(Undo 1회, 진행 중 텍스트 편집에 fold). 선택 결과는 단어 교정 학습과 용어집 후보로 들어가 다음 Whisper 프롬프트(`vocabularyPromptTokens`)를 개선합니다.

**② 화자 자동 분리 + 톤 교정**

- 화자: 기본은 기존 온디바이스 `SpeakerDiarization`. Deepgram은 프로젝트별 명시 동의 + 전송 요약 확인 후에만, 추출 음성을 10분 이하 조각으로 `/v1/stt/diarize`에 보냅니다(Worker가 Deepgram에 스트리밍, 저장 안 함). 결과(단어·화자·시각)는 시간 겹침으로 기존 cue에 매핑해 **음향 배정 입력**으로만 넘기고, 병합은 기존 `ContentViewModel+SpeakerDiarization.swift` 규칙(수동 화자 보존)을 그대로 씁니다. 화자는 자막의 속성이며 텍스트·타이밍은 바꾸지 않습니다.
- 영어·고유명사 고정밀 STT: Deepgram을 STT2 후보 경로로만(현 STT2 계약: candidate-only) 붙입니다.
- 톤 교정: 화자별로 묶은 cue를 `/v1/subtitle/tone`(Bedrock)에 보내 말투 통일(존댓말/반말 선택), 추임새 제거, 줄바꿈을 받습니다. 검증은 "텍스트만 변경, 타이밍·화자·순서 불변, 길이 범위, 줄바꿈은 `LanguageSubtitlePolicy` 최대 글자 수 준수". 화자별 Before/After 목록 → 전체/개별 승인 → Undo 1회.

**③ 펜 '여백 메모' → AI 일괄 편집**

1. 타임라인 여백 스트립에 펜으로 쓴 메모를 PencilKit 획으로 받고, 덮은 x 범위를 프레임 앵커로 저장(`PackagedTimelineFrameXTransform`).
2. 글자 인식은 온디바이스(Vision 손글씨 인식 또는 Scribble 입력칸) → 인식 문장을 사용자에게 한 줄로 확인.
3. 해석: 먼저 온디바이스 규칙("줄여", "짧게", "강조", "삭제", "무음")으로 시도하고, 모호할 때만 `/v1/memo/interpret`(Bedrock)에 메모 문장 + 앵커 범위 ±2 cue 텍스트를 보냅니다.
4. 응답은 닫힌 작업 집합만 허용: `shortenText(cueID, text)`, `emphasize(cueID, utf16Range, style)`, `deleteCue(cueID)`, `cutRange(frames, 앵커 범위 안)`. 앵커 밖·미지 작업은 거부.
5. Before/After 프리뷰(자막 텍스트 diff + 컷 구간 빨간 줄무늬, PENCIL1128 3.3 표기) → 승인 → Undo 1회. `emphasize`는 세그먼트 단위 스타일 스키마가 아직 없어(PENCIL1128 5.2) 그 스키마가 생긴 뒤 켭니다.

**④ 하이라이트·무음·추임새 자동 탐지**

- 온디바이스(구현 완료, 무료): `SpeechCleanupCandidateDetector`
  - 추임새 cue(문장 전체가 추임새) / 추임새 단어(단어 타이밍이 있을 때, "음·어·um·uh" 같은 망설임만. "그·저·막·like"는 내용어일 수 있어 문장 전체가 추임새일 때만)
  - 긴 무음(기본 1.2초 이상, 양쪽 0.2초 남김). 발화 = VAD 구간 ∪ 추임새가 아닌 모든 자막 → VAD가 놓친 말도 절대 자르지 않음
  - 말이 드문 구간(8초 창에서 발화 25% 미만) = "지루한 구간" 표시만, 1탭 컷에서는 제외
  - 잠긴 cue·잠긴 구간은 제안·컷에서 제외
- 펜 문지르기: 지그재그가 덮은 범위와 30% 이상 겹친 후보만 선택(`candidates(_:coveredBy:)`, PENCIL1128 3.3).
- 1탭 컷: `cutPlan(for:excluding:)` → 병합·정렬된 프레임 범위 → 기존 범위 삭제 명령으로 Undo 1회 + 2초 Undo 토스트.
- 클라우드 보강(2단): `/v1/highlights`에 자막 텍스트 + 로컬 통계(구간별 CPS, 무음 비율, 화자 전환)만 보내 하이라이트·챕터·요약 점수를 받습니다. 음성은 보내지 않습니다. AI 요약 소유자(PENCIL1128 5.4)는 이 단계에서 정의.

### 2.4 앱 쪽 소유자(다음 단계, FEATURE_BOUNDARIES 규칙)

| 소유자(예정) | 위치 | 소유 |
|---|---|---|
| 순수 정책(이번 구현) | `Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/` | 탐지·관문·캐시 키/정책·실패 처리·①검증 |
| `AIAssistRelayTransport` | `Core/Release/AIAssist/` | 중계 HTTPS(ephemeral `URLSession`, 캐시·쿠키 없음), 앱에서 **유일하게** 중계 호스트를 아는 파일 |
| `AIAssistDeviceAttestation` | `Core/Release/AIAssist/` | App Attest 키 생성·attest·assertion, 키 ID는 Keychain |
| `AIAssistConsentStore` | `Core/Release/AIAssist/` | 프로젝트별 동의(기기 저장, `.finalier`에 넣지 않음) |
| `AIAssistResultStore` | `Core/Release/AIAssist/` | 캐시 영속화(앱 저장소, `TaptionTemporaryWorkspace` 정책), 검사 지문 |
| `AIAssistCoordinator`/State/Views | `UI/Release/Features/AIAssist/` | 밑줄·팝오버·Before/After·무음 표시 상태 |
| `ContentViewModel+AIAssist.swift` | 브리지 | 스냅샷 읽기와 승인 결과 전달만 |

FEAT-028(BYOA)의 `ExternalAI*` 소유자와는 transport 프로토콜 하나에 구현 두 개(사용자 키 직접 / 중계)로 합치는 것을 권합니다(7절 결정 1).

## 3. 크레딧 낭비 방지 — 호출 제한·캐싱·예외 처리

### 3.1 다섯 겹 방어(앞에서 걸리면 뒤로 가지 않음)

| 층 | 위치 | 하는 일 |
|---|---|---|
| ① 사전 필터 | 앱 `ContextCorrectionPrefilter` | 의심 cue만 전송(영문·숫자 미등록어, 저신뢰, 사용자 선택). 검사한 문장 지문은 다시 안 보냄. 크기 초과분은 다음 요청으로 이월 |
| ② 캐시 | 앱 `AIAssistResponseCache` + Worker KV | 키 = SHA-256(기능, 스키마, 모델 경로, 언어, 길이 접두 페이로드). 같은 요청은 전송 안 함. 30일 TTL, LRU 512. Worker도 같은 키로 7일 KV 캐시(재시도·재설치 중복 무료) |
| ③ 앱 관문 | 앱 `AIAssistCallGate` | 쿨다운 → 입력 크기 → 일 한도(진행 중 호출 포함 예약) → 분당 → 기능별 동시 1건. **성공 시에만 일 한도 차감**. 서버 한도는 앱 기본값을 낮출 수만 있음 |
| ④ Worker 관문 | `finalier-ai-relay`(BOKKI `ai-gate.js` 패턴) | 권한(StoreKit) → **월 전체 예산 차단 스위치** → 기기별 일 한도 → 분당 6회 → 동시 1건 → 입력 상한 → 출력 `maxTokens` 상한. 앞에서 막히면 모델 호출·차감 없음 |
| ⑤ 실패 처리 | 앱 `AIAssistFailurePolicy` | 한도·예산 거절은 재시도 금지 + 쿨다운 + 온디바이스 대체. 5xx는 1s·2s 두 번까지. 짧은 429(≤10s)만 재시도. 모델 출력 오류는 재시도 안 함(같은 비용·같은 실패). 취소는 즉시 중단 |

### 3.2 기본 한도(제안값, 대표님 조정 가능)

| 기능 | 기기·일 | 분당 | 1회 입력 상한 |
|---|---|---|---|
| ① 문맥 교정 | 60 | 6 | 12,000자 |
| ② 톤 교정 | 20 | 3 | 24,000자 |
| ③ 여백 메모 | 40 | 6 | 6,000자 |
| ④ 하이라이트 | 10 | 2 | 40,000자 |
| Deepgram 화자/STT | 6 | 1 | 1,800초(30분) 음성 |

- 월 예산 차단(제안): Bedrock 월 $150, Deepgram 월 $25. 도달하면 Worker가 503 `budget_paused` → 앱은 다음 날까지 쿨다운하고 온디바이스로 동작합니다. 이 값이면 Bedrock $1,100은 약 7개월, Deepgram $200은 약 8개월 갑니다(사용량이 상한에 닿는다고 가정한 최소치).
- 단가는 앱에 두지 않습니다. Worker `ai-pricing` 표에서 관리하고, 배포 전에 AWS·Deepgram 가격 페이지로 확정합니다(이번에 공식 단가를 조회하지 않았습니다).
- 모델 선택: ①③은 Bedrock 경량 모델(BOKKI 기본 Nova Lite 또는 경량 Claude 계열), ②④는 한 단계 위 모델. 모델 ID는 Worker env로만 지정하고 앱의 캐시 키 `route`에 들어가므로, 모델을 바꾸면 캐시가 자연히 갈립니다.

### 3.3 예외 처리와 데이터 안전

- 실패·취소 시 자막 트랙은 그대로입니다. 완료된 묶음은 부분 제안으로 남고, 세대가 바뀌면 폐기합니다.
- 진단에는 개수·해시·소요 시간·상태만 남깁니다. 자막 원문·키·토큰은 로그·분석·크래시 보고에 넣지 않습니다(Worker도 본문 미기록).
- 오프라인·예산 정지·권한 없음은 오류 화면 없이 온디바이스 결과로 이어 가고, 접근성 알림으로 "AI 보강을 쓸 수 없어 기기 결과를 표시" 정도만 알립니다(문구는 다음 단계에서 카탈로그에 추가).

## 4. 1단계 MVP 범위와 파일

### 4.1 이번 1차 구현(완료, 앱 동작 변화 없음)

| 파일 | 내용 |
|---|---|
| `ios/Packages/TaptionSpeechPolicy/Sources/TaptionSpeechPolicy/AIAssist/SpeechCleanupCandidateDetector.swift` | ④ 온디바이스 탐지: 추임새 cue/단어, 패딩된 긴 무음(자막 보호), 말이 드문 구간, 잠금 제외, 펜 문지르기 30% 선택, 1탭 컷 계획 |
| `.../AIAssist/AIAssistCallGate.swift` | 앱 관문: 기능별 일·분 한도, 동시 1건, 서버 쿨다운, 입력 상한, 성공 시에만 차감, 서버 한도로 하향만 |
| `.../AIAssist/AIAssistResponseCache.swift` | 캐시 키(길이 접두 SHA-256, 원문 미포함), cue 지문(NFC·공백 정규화), TTL+LRU 캐시 |
| `.../AIAssist/AIAssistFailurePolicy.swift` | 실패별 재시도/재인증/쿨다운/온디바이스 대체/중단 결정 |
| `.../AIAssist/ContextCorrectionProposal.swift` | ① 요청·응답 v1 계약, 사전 필터, 응답 검증(세대·범위·후보), 팝오버 후보 병합 |
| `ios/Packages/TaptionSpeechPolicy/Tests/TaptionSpeechPolicyTests/SpeechCleanupCandidateDetectorTests.swift` | 8개 동작 테스트 |
| `.../Tests/TaptionSpeechPolicyTests/AIAssistCreditGuardTests.swift` | 관문 6 + 캐시 3 + 실패 처리 4 |
| `.../Tests/TaptionSpeechPolicyTests/ContextCorrectionProposalTests.swift` | 9개 동작 테스트 |

위치를 이 패키지로 정한 이유: 의존성 없는 순수 정책 패키지이고 앱 세 타깃이 이미 링크합니다(pbxproj 변경 없음). 새 패키지를 만들지 않았고, ADR의 "Phase 1~5 새 패키지 없음"과도 맞습니다. 다른 세션 파일(`ContentViewModel*`, `FinalierPackage*`)은 건드리지 않았습니다.

### 4.2 다음 MVP 단계(1단계 나머지, 수정할 파일)

1. **④ 앱 연결(온디바이스만, 정책 변경 불필요 → 가장 먼저)**
   - 새: `UI/Release/Features/AIAssist/SpeechCleanupCoordinator.swift`, `SpeechCleanupState.swift`, 표시 레이어(타임라인 후보 줄무늬)
   - 새: `ContentViewModel+SpeechCleanup.swift`(VAD 구간·cue 스냅샷 읽기, 승인한 컷 계획을 기존 범위 삭제로 전달) — 저장 경로 세션이 끝난 뒤
   - 수정: 하단 메뉴/액션 바(아이콘 전용, 문구는 접근성 라벨·Help), `Language/` 카탈로그(영·한)
   - 펜: PENCIL1128 `PencilStrokeClassificationPolicy`의 `.zigzag`가 생기면 `candidates(_:coveredBy:)`에 연결
2. **① 온디바이스 부분**: 밑줄 표시와 팝오버를 기존 `SubtitleProofreadingRuntime` 후보로 먼저 출시하고, `ContextCorrectionCandidateMerger`로 원천 우선순위를 맞춤. 클라우드 후보는 결정 1 이후.
3. **중계 Worker(배포는 대표님 승인 후)**: `taption plan/server/trip-relay`의 `ai-gate.js`·`bedrock.js`·`ai-pricing.js`를 기준으로 `finalier-ai-relay` 작성 + App Attest 검증 모듈 신규 + 로컬 테스트(`npm test`)까지. 실제 `wrangler deploy`, secret 입력, 호출은 대표님 직접 승인.
4. **정책·문서**: 결정 1에 따라 `EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`, ADR, `audit_external_ai_subtitle_review_policy.py`(중계 transport 한 파일만 호스트 허용), 개인정보 답변, Help.

## 5. 수용 기준(이번 요청)

- [x] 현재 AI·화자·자막·Workers 구조 확인과 근거 경로(1절)
- [x] 온디바이스 vs 클라우드 중계 아키텍처(2절)
- [x] 호출 제한·캐싱·예외 처리 설계(3절)
- [x] MVP 범위와 파일 목록(4절)
- [x] 1차 구현과 동작 테스트, 각 테스트에 실패해야 하는 대조 사례 포함
- [x] `ACTION_ITEMS.md`에 `FEAT-031` 추가
- [x] 집중 테스트 통과(6절)

## 6. 증거

- 실행: `ios/Packages/TaptionSpeechPolicy`에서 `swift test --scratch-path /Volumes/QUEHDR1125/AIASST1128/spm`, `ios/Scripts/build_lock.sh` 잠금 아래, TMPDIR는 외장 볼륨.
- 1차(`swift-test-1.log`): 40개 중 2개 실패, 둘 다 **테스트 코드 오류**였습니다.
  - 캐시 키 테스트: SHA-256 16진 문자열에 우연히 "ab"가 들어 있어 단언이 의미 없었습니다. "64자 16진 문자열"을 확인하도록 고쳤습니다.
  - 일일 한도 테스트: 분당 한도 2(서버 값은 낮추기만 함)에 먼저 걸렸고, 이건 정책이 맞게 동작한 것입니다. 호출 간격을 61초로 벌렸습니다.
  - 제품 코드는 고치지 않았습니다.
- 2차(`swift-test-2.log`): **40개 테스트, 7개 묶음 모두 통과**(실패 0). 새 테스트 30개(SpeechCleanupCandidateDetectorTests 8, AIAssistCallGateTests 6, AIAssistResponseCacheTests 3, AIAssistFailurePolicyTests 4, ContextCorrectionProposalTests 9)와 기존 10개가 포함됩니다.
- 대조(실패해야 하는) 사례: 추임새가 아닌 내용 cue, 지시어 "그", 짧은 간격, 20% 겹침, 오래된 세대, 범위 모호, grapheme 분할, 같은 요청과 다른 payload 경계(["ab","c"]과 ["a","bc"]).
- 문서: `validate_documentation.py` OK, `git diff --check` 문제 없음, `audit_external_ai_subtitle_review_policy.py --require-pass` pass(네트워크 경로를 추가하지 않았음).
- 증명하지 않은 것: 앱 타깃 빌드(앱 코드는 아직 이 타입들을 쓰지 않음), 시뮬레이터·실기기, 실제 클라우드 호출.

## 7. 대표님 결정(네 가지 모두 2026-11-29 결정 완료)

1. **외부 AI 경로 정책 — 결정 완료(2026-11-29, 대표님: "중계 기본으로 변경")**: 앱 크레딧 중계가 기본 경로이고, 사용자 키(BYOA)는 같은 transport 프로토콜의 두 번째 구현으로 나중에 둡니다. 반영:
   - `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`: 플래그 `user_owned_provider_key_only=false`, `app_owned_relay_default=true`(신규). 허용·금지 목록을 중계 기준으로 다시 썼습니다. 영상·이미지·프로젝트 파일 전송 금지와 음성 전송 보류(결정 3 전까지)는 유지했습니다.
   - `docs/product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md`: "Superseding decision" 절을 추가했습니다(2026-11-25 기록은 이력으로 보존).
   - `ios/Scripts/audit_external_ai_subtitle_review_policy.py`: 필수 플래그를 갱신했습니다. 테스트 `test_superseded_user_key_only_policy_fails`를 추가했는데, 옛 BYOA 전용 플래그면 실패하는 동작 테스트입니다.
   - `ACTION_ITEMS.md`(FEAT-028·031), `boundaries/speech-analysis.md`.
   - 중계 배포, 실제 텍스트 전송, 크레딧 사용은 여전히 대표님 승인이 필요합니다.
2. **Pro 크레딧 판매 방식 — 결정 완료(2026-11-29, "다음 버전 구독")**: 첫 유료 출시(iPad 전용 $14.99)에는 2단 클라우드 AI를 넣지 않고, 다음 버전에서 월 구독 "Pro"로 추가합니다. 권한은 StoreKit 2 자동 갱신 구독 JWS를 중계가 검증합니다.
3. **Deepgram 음성 전송 — 결정 완료(2026-11-29, "동의 후 추출 음성만 허용")**: 프로젝트별 명시 동의와 전송 요약 확인을 거친 추출 음성(16 kHz 모노, 영상 제외)만 중계의 Deepgram 경로로 보냅니다. 기본은 온디바이스 화자 분리이고, 자동 업로드는 없습니다. 정책 문서의 허용·금지 목록에 반영했습니다.
4. **Worker 위치 — 결정 완료(2026-11-29, "전용 Worker 새로")**: FINALiER 전용 `finalier-ai-relay`를 새로 만들고, BOKKI `trip-relay`의 `ai-gate.js`·`bedrock.js`·`ai-pricing.js`·`app-store.js`는 복사해 고정합니다(공유 의존 없음).

## 8. 남은 게이트

- 정책은 중계 기본으로 바뀌었지만, 앱의 중계 transport는 아직 없습니다. 추가하는 배치에서 감사 스크립트가 그 파일 하나만 호스트를 쓰도록 허용을 넓혀야 합니다.
- Worker 배포, AWS/Deepgram 키 입력, App Attest 운영 검증, 실제 호출과 크레딧 사용: 대표님 직접 승인.
- AWS Bedrock·Deepgram의 데이터 보존·학습 사용 조건과 단가: 배포 전 공식 문서로 확인(이번에 조회하지 않음).
- 앱 연결 후: 시뮬레이터/실기기 UI, 펜 문지르기·Scribble 실기기 동작, 한국어 카피 작성은 별도 게이트.
- Part A는 매니저가 main `74a4cb35d`로 커밋했습니다.

## 9. Part B — 군말·무음 후보를 편집기에 연결(브랜치 `wired/spcleanup`)

### 9.1 원인/요청
Part A의 `SpeechCleanupCandidateDetector`는 패키지 안에만 있어 사용자가 쓸 수 없었습니다. 요청: 후보 표시, 30% 문지르기 선택, 선택 구간을 한 번에 자르기(실행 취소 한 번), 상태 소유자를 FEATURE_BOUNDARIES에 먼저 정의, 영어 원문과 직접 쓴 한국어, 아이콘 전용 버튼.

### 9.2 해결
- 진입: 프로젝트 메뉴(iPad)와 더보기 메뉴(iPhone)의 "군말·무음 정리" 줄 → `.taptionPresentSpeechCleanup` 알림 → ContentView 오버레이.
- 상태 소유자: `UI/Release/Features/AIAssist/SpeechCleanupCoordinator.swift`(+`State`, `View`, `Strings`). 감지는 메인 액터 밖, 세대 번호로 늦은 결과를 버립니다. 자르기 후보만 미리 선택하고, 드문 발화(검토용)는 선택에 들어가지 않습니다.
- 다리: `ContentViewModel+SpeechCleanup.swift`. 스냅샷은 VAD 완료·숨긴 클립/전환 없음일 때만 만들고, 적용은 기존 무음 자르기 경로(`SilenceCutEditPlanner` → rebuild → 자막 trim → `registerNLETimelineEdit`)를 그대로 써서 실행 취소 한 번이 됩니다. 자막·음성·타임라인 리비전이 바뀌면 적용을 거부합니다(`.stale`).
- 타임라인 위 줄무늬 대신 팝업 안 후보 줄(드래그)로 표시: `TimelineViewportCanvas.swift` 등 다른 세션 파일을 건드리지 않기 위해서입니다.
- 문구: `Language/screens/speech_cleanup.json` 25개(영어 원문, 한국어 직접 작성), `build_localization.py write/check` 통과.
- 문서: `boundaries/speech-analysis.md` 소유자 줄, `FEATURE_BOUNDARIES.md`, `CODEMAP.md`, `ACTION_ITEMS.md`(FEAT-031).

### 9.3 수용 기준
- [x] 후보 표시와 자르기 후보 미리 선택
- [x] 30% 이상 덮은 후보만 문지르기로 선택(10% 조각은 선택 안 됨)
- [x] 한 번에 자르기 = 실행 취소 한 번, 실행 취소로 원래 프레임·자막 시간 복원
- [x] 문서가 바뀐 뒤 계획은 적용하지 않음
- [x] VAD 없으면 이유 표시, 감지 안 함
- [x] 실기기(iPad) 메뉴 → 후보 → 문지르기 선택 → 자르기 → 실행 취소 — 9.7(run5 통과)

### 9.4 증거(시뮬레이터, 실기기와 별개)
- `ios/Reports/AIASST1128/run.sh`, 시뮬레이터 AIASST1128-iPad(iOS 27.0), DerivedData `/Volumes/QUEHDR1125/dd-spcleanup`, 빌드 잠금 아래.
- 1차(`sim1-build-fail.log`): 실패 두 가지. ① `/Volumes/QUEHDR1125/wt/finalier-kit` 링크가 11:26에 다른 쪽에서 지워져 패키지 해석 실패 → `/Users/u_mo_c/Documents/finalier-kit`로 심볼릭 링크를 다시 만들었습니다. ② `ObservableObject`에 `import Combine` 누락 → 추가.
- 2차(`sim2.log`, `sim2.xcresult`): **41개 실행, 41개 통과, 실패·건너뜀 0**. 요청한 선택자 모두 xcresult에 있음: `SpeechCleanupCoordinatorTests`(7), `ContentViewModelTests`의 `speechCleanupCutsTheFillerLineInOneUndoStep()` 외 3개, `ProjectMenuPopupPlacementTests`, `TaptionArchitectureBoundaryTests`, `TaptionEngineImportBoundaryTests`, 메뉴 스타일 일관성, `PopupMenuLayoutTests`.
- 실패해야 하는 대조: 10% 조각 문지르기, 리비전 변경 후 적용, VAD 없는 스냅샷, 거부된 적용, 닫은 뒤 늦은 감지 결과.

### 9.5 남은 게이트
- 문구 수정(9.7) 뒤의 iPad 화면 재확인: 시뮬레이터 테스트로만 확인했습니다. 외장 볼륨 여유가 16 GB라 기기 빌드를 다시 하지 않았습니다.
- Help 항목 없음(리뷰 패키지와 같은 상태) — 별도 작업.
- ContentView에 오버레이가 하나 늘었으므로 업로드 전 Release 메인 스택 확인 필요.
- 펜 지그재그 인식(PENCIL1128), 타임라인 위 후보 줄무늬, 2초 실행 취소 토스트는 다음 단계.

### 9.6 iPad 실기기(시뮬레이터와 별개, 2026-11-29)

- 기기: iPad Pro 12.9 `00008112-000964980E45401E`. `/tmp/device-queue.md`에 시작 줄(04:49:56Z)과 종료 줄을 남겼습니다.
- 빌드: `device.sh build`, `TaptionPhysicalUITests`, Debug, `SWIFT_OPTIMIZATION_LEVEL=-O`, 컴파일 캐시 끔, DerivedData `/Volumes/QUEHDR1125/dd-spcleanup-dev`, 빌드 잠금 아래. **TEST BUILD SUCCEEDED**.
- 설치·읽기: `Taption Tests`(`com.taption.studio.tests`)만 설치되고 실행됐습니다. 로그에 "Launch com.taption.studio.tests"가 있고, 대표님 앱(`com.taption.studio`)은 실행되지 않았습니다. 화면 읽기: Build tag `wired/spcleanup@44ace4a1fd06`, 앱 버전 00.03.72 (378).
- 새 UI 테스트: `TaptionUITests/SpeechCleanupUITests/testSpeechCleanupCutsAndUndoesFromTheProjectMenu`. 기기에서 `UI_TEST_HOST_BUNDLE_ID`가 없으면 대표님 앱을 띄우지 않고 건너뜁니다.
- 실행 기록(모두 제품 판정 아님):
  1. run1: `TAPTION_XCUI_EDITOR_HOST=1` 누락으로 테스트 앱 콘솔 화면에 머묾 → 하네스 오류. 환경 변수를 추가했습니다.
  2. run2: 편집기와 start-ch2 예제 프로젝트(자막·파형)는 열렸지만, Help 준비 신호를 기다리는 조건이 이 호스트에서 오지 않아 실패 → 하네스 오류. 프로젝트 메뉴 버튼과 팝업 상태를 기다리도록 바꿨습니다.
  3. run3·run4: "Timed out while enabling automation mode". iPad에 'XCTest 앱을 사용하려면 iPad 암호 입력 — Enable UI Automation' 창이 떠 있었습니다. 암호 입력은 제가 할 수 없어 중단했습니다(이때 iPad는 메시지 앱을 보여 주고 있어, 확인용 스크린샷은 개인 메시지가 담겨 바로 지웠습니다).
- 대표님 데이터: 실행 전후 `com.taption.studio` Documents 목록 4,244개, 추가·삭제·변경 0(`device/owner-files-before.json`, `owner-files-after.json`).
- 판정: 팝업·자르기·실행 취소의 실기기 동작은 **증명 안 됨(전제 조건 미충족)**. 다시 실행: iPad에서 암호 창을 승인한 뒤 `ios/Reports/AIASST1128/device.sh test`.

### 9.7 iPad run5 통과와 실기기에서 찾은 문구 결함(2026-11-29)

- 대표님이 iPad에서 Enable UI Automation 암호 창을 승인하신 뒤 다시 실행했습니다. 대기열 시작 07:28Z, 종료 줄 남김.
- `SpeechCleanupUITests/testSpeechCleanupCutsAndUndoesFromTheProjectMenu`: **1개 실행, 1개 통과, 실패·건너뜀 0**(`device/ui.xcresult`). "Launch com.taption.studio.tests"만 있었습니다. 스크린샷 4장: candidates, scrubbed, applied, undone(`device/run5-att/`).
  - start-ch2 예제 프로젝트에서 긴 무음 후보 2개(0:21, 1:09, 각 2.0 s)를 찾았습니다.
  - 지우기 뒤에는 자르기 버튼이 꺼지고, 후보 줄을 끝까지 문지르면 다시 켜졌습니다.
  - 자르기 뒤 결과 줄과 실행 취소 버튼이 나왔고, 하단 실행 취소에 배지 1이 붙었습니다. 실행 취소 뒤 후보가 다시 나왔습니다.
  - 실행 전후 대표님 앱 Documents 4,244개 변경 0.
- **결함(실기기에서 발견)**: 요약 줄이 "(2) of (2) 2 · (4.0) s to cut", 결과 줄이 "Cut {2} ranges ({4.0}) s."로 보였습니다.
  - 원인: `AppUILocalization.text(_:replacements:)`는 키에 중괄호가 있어야 하는데(`"{count}"`), 중괄호 없는 키를 넘겼습니다.
  - 수정: `SpeechCleanupView.summaryText`·`appliedText`가 중괄호 키로 채웁니다. UI 테스트에도 남은 중괄호를 검사하는 단언을 넣었습니다.
  - 동작 테스트 `summaryAndAppliedCopyFillEveryPlaceholder()`(영어·한국어): 수정을 되돌리면 실패하고(`sim3-neg`: 42개 중 41개 통과, 1개 실패), 수정을 넣으면 통과합니다(`sim4`: 42/42).
