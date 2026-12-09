---
id: 20261209-1010-elevenlabs-scribe-stt
created_at: 2026-12-09T10:10+09:00
status: pending
title: 자동 자막에 ElevenLabs Scribe를 두 번째 클라우드 엔진으로 연결 (BYOK·opt-in, 온디바이스 기본 유지)
from: 비야
request_id: ELB1209A01
basis: 대표님 직접 지시 (2026-12-09 09:28 KST, 음성 "일단 일레븐랩스는 finalier에 음성인식 연결부터 하자")
---

# ELB1209A01 — ElevenLabs Scribe를 FINALiER 자동 자막 엔진으로 붙인다

> **결론 먼저**: 이 작업은 **새 엔진을 하나 더 다는 일이 아니라, 이미 있는 클라우드 경로(FNR1207A01, Cartesia Ink)에 두 번째 제공자를 추가하는 일**입니다. 그래서 기본값·동의·키·폴백·문구의 뼈대는 그대로 두고 **제공자만 늘립니다**. 온디바이스 WhisperKit이 계속 기본이고, Scribe는 사용자가 직접 고르고 키를 넣고 전송을 확인했을 때만 돕니다.
>
> 지금 `main`(`6c357ca`, 2026-12-09 확인)에 Cartesia 경로가 **이미 구현·테스트까지 들어와 있습니다.** 이 지시서는 그 코드를 읽고 그 위에 얹는 것을 전제로 씁니다. 같은 일을 두 번 만들지 마세요.

## 0. 왜 지금인가 (대표님 결정의 근거)

- 대표님 워크스페이스에 **ElevenLabs Grant 플랜이 적용**됐습니다(2027-12-09 종료, 잔여 약 3,300만 크레딧 + 이미지·비디오용 100만 크레딧 별도. 2026-12-09 09:22 대표님 화면 실측, 계정·조직 정보는 사내 노션 `📊 BOKKIYAW 전체 API · 스타트업 크레딧 현황` 참조). Grant 종료 시 기본 정책상 Free($0)로 자동 전환됩니다.
- 대표님 지시는 **"TTS보다 음성인식(STT)을 먼저"** 입니다. 그래서 이 문서는 STT만 다루고, TTS 쪽 예산·제공자 전환은 손대지 않습니다(그건 탭다운 `taption-down` 저장소 몫).
- Scribe는 **단어(word) 타임스탬프를 API로 실제 제공**합니다. 이 앱에서 자막 품질은 곧 단어 시각이므로(컷·무음 컷·구간 정밀도), 시각을 못 내는 모델은 교체 후보가 될 수 없습니다. Cohere Transcribe 2.0을 보류한 이유(`CTR1208A03`)와 같은 기준입니다.

## 1. 지금 코드의 사실 (실측, `main` `6c357ca`)

| 항목 | 현재 상태 | 근거 파일 |
| --- | --- | --- |
| 기본 인식 | 온디바이스 **WhisperKit** (large-v3 turbo CoreML) | `ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift` |
| 엔진 목록 | `WhisperRecognitionBackendID`에 `.cartesiaInk`까지 존재, 클라우드는 `networkRuntimeRequired`로 분리 | `.../Whisper/WhisperRecognitionBackendCatalog.swift` |
| 클라우드 후보 노출 | `cloudOptInBackends` = `networkRuntimeRequired`만. 온디바이스 후보(`v1RuntimeCandidates`)에는 절대 안 섞임 | 〃 |
| 클라우드 런타임 | Cartesia 요청/응답/단어→자막 청크 변환/오류 원인/폴백 결정 | `.../Speech/CartesiaInkRecognitionRuntime.swift` |
| 키·동의·경로 | Keychain(BYOK), 선택/프로젝트 동의 저장, 4가지 온디바이스 사유, 전송 전 확인 | `.../Speech/CartesiaInkRoutePolicy.swift` |
| 실행 게이트 | 확인된 1회 실행만 클라우드로, 실패 시 같은 실행을 온디바이스로 재시작 | `ios/Taption/UI/Release/Features/CloudRecognition/CartesiaInkRunGate.swift` |
| 설정 화면 | 설정 > AI > Providers 안의 섹션 1개 | `.../CloudRecognition/CartesiaInkSettingsSectionView.swift`, `.../SettingsRelease/EditorSettingsPopupView+AISettings.swift:166` |
| 실행 진입점 | 자동 자막 결합 실행 1곳 + 인식 실행 1곳 | `ContentViewModel+WhisperRecognitionExecution.swift:210`, `ContentViewModel+AppleSpeechTranscriberRecognition.swift:325` |
| 백엔드 라벨 | `AppleSpeechAutoCaptionBackend.cartesiaInk` ("Cartesia Ink") | `.../Speech/AppleSpeechAutoCaptionPlan.swift:17` |
| 테스트 | `CartesiaInkRecognitionTests` + `AutoCaptionSettingsUITests` + `BatchCaptionQueueUITests` | `ios/TaptionTests/Core/Speech/`, `ios/TaptionUITests/` |

→ **바꿀 자리는 "제공자 1개 추가"이고, 하류(청크→자막→타이밍 보정→패키징)는 손대지 않는 것이 정답**입니다. Cartesia 런타임도 이미 `AppleSpeechTranscriberRecognitionOutput`으로 변환해 하류를 그대로 씁니다.

## 2. 설계 결정 — 제공자 중립 1겹을 올린다 (권장 A안)

### A안 (권장) — 공통 표면은 하나, 제공자는 구현체

- `CloudSTTProvider` 같은 열거형(`cartesiaInk`, `elevenLabsScribe`)을 하나 두고, **키·선택·프로젝트 동의·경로 판정·실행 게이트를 제공자별 값으로 일반화**한다.
  - Keychain service: `com.taption.studio.cloud-stt.<provider>-key`
  - UserDefaults: `finalier.cloudSTT.<provider>.selected.v1`, `finalier.cloudSTT.<provider>.projectConsent.v1`
  - 전송 확인 문구도 "오디오가 **<제공자>** 서버로 전송됩니다"로 제공자 이름을 주입.
- **Cartesia의 공개 타입 이름은 유지**한다. 기존 테스트가 `CartesiaInkRecognitionTests`로 고정돼 있고, 이 앱은 테스트가 소스 텍스트를 고정하는 곳이 많다. 공통 타입으로 옮기더라도 `CartesiaInk*`는 얇은 어댑터/타입별칭으로 남겨 **기존 테스트를 한 줄도 고치지 않고 통과**시키는 것이 이번 변경의 회귀 증거다.
- 왜: 지금 상태로 두 번째 제공자를 "파일 복사"로 넣으면 **동의 저장·키 저장·경로 판정·실행 게이트가 두 벌**이 된다. 프라이버시 판정이 두 곳으로 갈라지는 순간 한쪽만 고치는 사고가 난다. 릴레이 쪽에는 Deepgram도 있어 세 번째가 올 가능성도 있다.

### B안 (최소 변경, 차선)

- `ElevenLabsScribe*` 파일을 Cartesia 파일 구조 그대로 병렬 추가하고, 게이트만 두 벌 둔다.
- 이 경우에도 **동의 문구·키 삭제·폴백 알림은 반드시 공통 함수 하나**를 거치게 해라. 복사한 코드가 서로 다른 말을 하면 안 된다.

> 어느 쪽을 골라도 **온디바이스 기본·전송 전 확인·실패 시 폴백** 3가지는 그대로다. 이 3가지를 바꾸는 안은 이 지시서 범위 밖이다.

## 3. 붙이는 API (2026-12-09 공식 문서 확인)

| 항목 | 값 | 비고 |
| --- | --- | --- |
| 엔드포인트 | `POST https://api.elevenlabs.io/v1/speech-to-text` | multipart/form-data |
| 인증 | 헤더 `xi-api-key: <사용자 키>` | 앱에 키를 넣지 않는다(§5) |
| `model_id` | `scribe_v3` | 2026-11 공개된 배치 최신. **상수 1개로 두고**, 계정에서 거부되면 조용히 v2로 내리지 말고 오류로 드러내라(조용한 품질 저하 금지) |
| `timestamps_granularity` | `word` | 기본값도 word지만 **명시적으로 고정** |
| `language_code` | 프로젝트 로케일에서 뽑은 ISO-639-1(`ko`, `en`) | 모르면 보내지 않는다(자동 감지). 응답 `language_probability`를 기록 |
| `diarize` | 프로젝트가 화자 분리를 요구할 때만 `true` | `num_speakers`는 아는 경우에만. `diarization_threshold`는 기본값 유지 |
| `tag_audio_events` | **`false`** | 기본이 true다. 켜면 `(웃음)` 같은 태그가 자막 텍스트로 섞인다 |
| `no_verbatim` | **`true`** | 군말·거짓 시작·비언어음을 뺀다(scribe_v2/v3 지원). 자막에 유리 |
| 입력 | `file` < 5GB, ≥ 100ms, 표준 모드 최대 15시간 | 오디오만 보낸다(영상·파일명·프로젝트명 금지) |
| 입력 포맷 | `file_format=pcm_s16le_16` + **16kHz mono s16le raw** | 기존 추출기가 16k mono라 그대로 맞는다. 컨테이너 이슈를 없애려면 이 경로를 1순위, 안 되면 WAV(16-bit PCM) |
| 응답 | `text`, `language_code`(**ISO-639-3**, 예 `kor`), `language_probability`, `words[]`(`text`·`type`·`start`·`end`·`speaker_id`·`logprob`), `audio_duration_secs`, `transcription_id` | `words[].type`은 `word` / `spacing` / `audio_event` |
| 오류 | 401·403 인증/키, 429 레이트리밋, 408·504 타임아웃, 5xx 서버, 그 외 4xx(422 포함) 요청 거부 | 422의 `detail`은 로그 토큰으로만. 사용자 문구에 원문 노출 금지 |

### 쓰지 않는 파라미터 (대표님 결정 사항)

- `keyterms`(고유명사 보정): **+20% 할증**. 지금은 끈다. 필요하면 별도 승인 건으로.
- `enable_logging=false`(제로 리트ен션): **enterprise 전용**. 켤 수 없다 → "보관하지 않는다"는 문구를 쓰면 안 된다(§6).
- `entity_detection`/`entity_redaction`/`detect_speaker_roles`(+10%)/`infer_speaker_names`/`use_multi_channel`(채널 수만큼 과금): 이번 범위 아님.

### 한국어 품질 (근거 있는 것만)

- 독립 벤치 기준 Scribe v2/v3의 한국어는 **Whisper large-v3보다 낫습니다**: GigaSpeechBench in-the-wild 한국어 CER **11.81 vs 18.53**, FLEURS 한국어 WER 약 10.1~10.5(`koedesk` Track A, 2026-07·11 측정). 반면 이 앱의 현행 large-v3 turbo는 자체 측정 FLEURS CER 약 2.7(`CTR1208A03` 기록)로, **공개 수치만으로 우리 클립에서 더 낫다고 단정할 수 없다.**
- 그래서 판정은 **같은 클립 A/B**로만 한다(이 저장소 규칙: 같은 클립 증거 없이는 품질 gate를 닫지 않는다). A/B는 §11 승인 이후.

## 4. 런타임 설계

새 파일: `ios/Taption/Core/Release/Speech/ElevenLabsScribeRecognitionRuntime.swift` (Cartesia 파일과 같은 층·같은 모양).

1. **요청 본문은 디스크에 쓴다.** `multipart` 머리 + 오디오 파일 + 꼬리를 `FileHandle`로 이어 붙이고(`CartesiaInkRequestBuilder.writeBody` 패턴), `URLSession.upload(for:fromFile:)`로 보낸다. 긴 영상에서 본문을 메모리에 들지 않는다.
2. **타임아웃**: 요청 600초, 리소스 3600초. 진행률은 업로드 진행 콜백을 `WhisperRecognitionRuntimeActivity`에 매핑. 취소는 `Task` 취소 + `URLSessionTask.cancel`; 취소는 **폴백이 아니라 중단**(`CartesiaInkFallbackPolicy`와 동일 판정).
3. **응답 → 단어 배열**: `type == "word"`만 남기고 `spacing`은 버린다. `audio_event`는 버린다(자막 텍스트 오염 방지). `start`/`end`가 유한·비음수인 것만, 시작 시각 오름차순 정렬. 단어 시각은 **서비스가 준 값을 그대로** 쓰고, 문장부호·청크 분할은 기존 `CartesiaInkChunkMapper`와 같은 규칙(최대 6초/42자/0.6초 갭/문장부호)을 재사용한다(같은 함수를 쓰거나, 제공자 중립 이름으로 옮긴 뒤 양쪽이 같은 것을 쓰게 한다).
4. **로케일**: 응답 `language_code`가 ISO-639-3(`kor`)이므로 BCP-47(`ko-KR`)로 매핑해 `AppleSpeechTranscriptionChunk.localeIdentifier`에 넣는다. 매핑 실패 시 요청 로케일 유지.
5. **화자**: `speaker_id`는 **속성으로만** 붙인다. 기존 온디바이스 FluidAudio 화자 분리 결과를 덮어쓰지 않는다(`SpeakerDiarization`·`SpeakerDiarizationSubtitleAssembler` 계약 유지). 자막 정본 텍스트·타이밍을 클라우드가 바꾸지 않는다.
6. **출력 변환**: `CartesiaInkRunGate.recognitionOutput`과 같은 방식으로 `AppleSpeechTranscriberRecognitionOutput`을 만든다. `backend`는 새 케이스 `.elevenLabsScribe`. `SpeechAnalysisProvenance`에 제공자·모델·클라우드 표시를 남긴다.
7. **긴 영상**: 90분 이하는 1회 요청(한도 15시간/5GB보다 훨씬 아래). 90분 초과는 **무음 지점에서 90분 이하로 쪼개고**, 각 조각 앞뒤 0.75초를 겹쳐 보낸 뒤 단어 시각을 조각 시작만큼 오프셋, 겹침 구간 단어는 중간점 기준으로 중복 제거, 시각 단조 증가를 단정(assert). **한 조각이라도 실패하면 부분 자막을 붙이지 않고 전체를 온디바이스로 폴백**한다. 4시간 초과는 보내지 않고 이유를 보여준다.
8. **오류 원인 분리**: `missingKey`, `offline`, `unauthorized`, `rateLimited`, `timedOut`, `server(status)`, `rejected(status)`, `unreadableResponse`, `noWordTimestamps`, `tooLong`. 각각 다른 사용자 문구 + 로그 토큰. **자동 재시도 없음**(재시도는 곧 이중 과금이다).

## 5. 키·동의·0원 원칙

- **키는 BYOK다.** 저장소·Info.plist·빌드 스크립트·xcconfig·테스트 픽스처 어디에도 키를 쓰지 않는다. 이 저장소는 공개이고 `scripts/hooks/check_sensitive.sh`가 막는다. 계정 이메일·조직 ID·결제 정보도 문서에 쓰지 않는다("사내 노션 참조").
- **대표님 Grant 키를 앱에 넣지 않는다.** Grant는 대표님 워크스페이스의 크레딧이지, App Store 사용자에게 나눠 줄 한도가 아니다. 대표님 기기에서 시험할 때는 그 기기의 Keychain에만 넣는다. 배포본은 "사용자 자기 키" 또는 온디바이스다.
- 키가 없으면: 엔진 선택 목록에서 **"키 필요"**로 보이고, 선택 불가. 크래시·빈 자막·무한 대기 없음.
- 엔진 선택은 **키 입력 + "오디오가 ElevenLabs 서버로 전송됩니다" 1회 확인** 뒤에만 가능(`canSelect(hasKey:transferConfirmed:)` 그대로).
- 실행 전 확인 문구에 **분 단위 길이와 예상 크레딧**을 보여준다. 예상치는 공개 요율(분당 330크레딧) 기준이며 **"예상"이라고 표기**한다. 실제 차감 방식(플랜 크레딧 차감인지 API 달러 과금인지)은 문서가 확정해 주지 않으므로 단정하지 않는다.
- **로컬 사용량 계량기**: 보낸 오디오 초·실행 수를 `UserDefaults`에 기록하고 설정 화면에 "이번 달 보낸 오디오 N분 · 예상 N크레딧"을 표시. 서버 잔액을 읽는 API는 이번에 쓰지 않는다(키 권한·엔드포인트 미확인).
- **가드**: 120분 초과 실행은 한 번 더 명시 확인. 전송 실패 시 자동 재시도 금지. 과금 초과(overage)·플랜 변경·유료 파라미터는 코드에서 켤 수 없게 상수로 막는다.

## 6. 설정 화면·문구

- 설정 > AI > Providers 섹션(`EditorSettingsPopupView+AISettings.swift:166` 자리)에 제공자 행을 추가한다: 이름, 상태(키 필요/준비됨/사용 중), 키 입력·삭제, 사용량 계량, 마지막 오류 토큰.
- 전송 확인 시트: "이 프로젝트의 오디오 N분이 ElevenLabs 서버로 전송됩니다. 영상과 파일 이름은 전송되지 않습니다." / "온디바이스로 인식" / "취소". 기존 Cartesia 시트와 **같은 컴포넌트**를 쓰고 제공자 이름만 바꾼다.
- 실패 폴백 알림: 토스트 한 줄, 원인별 문구, 두 번 울리지 않게 1회.
- **문구 정합**: 클라우드 엔진이 늘어도 제품 문구는 "기본은 온디바이스, 선택한 클라우드 엔진 사용 시에만 전송"이라는 FNR1207A01 B안 틀을 유지한다. 문구·개인정보 라벨을 **임의로 새로 쓰지 말고**, 제공자 이름이 일반화("선택한 클라우드 엔진")돼야 하는 부분만 정리해 `ios/Reports/ELB1209A01/privacy-copy.md`로 보고한다(대표님 결정 없이 App Store 라벨을 바꾸지 않는다).
- `enable_logging=false`를 쓸 수 없으므로(enterprise 전용) "서버에 보관되지 않는다"는 표현은 어디에도 쓰지 않는다. 보관·학습 조건은 ElevenLabs 정책을 따르며, 필요하면 Help에 고지 문단을 둔다(문구는 대표님 확인 후).
- 모든 문자열은 `$taption-localize-ui` 규칙대로 로컬라이제이션 카탈로그 경유(영어 소스 + 한국어 저작). 코드에 한국어 하드코딩 금지.

## 7. 테스트 (`ios/TaptionTests/Core/Speech/ElevenLabsScribeRecognitionTests.swift`)

네트워크는 **주입한 transport 목으로만**. 실제 API를 때리는 테스트는 만들지 않는다(Cartesia와 동일 구조).

1. 키 없음 → `.missingKey`, 아무 것도 읽지 않고 전송하지 않음.
2. 고정 픽스처 JSON(200): `word`/`spacing`/`audio_event`/`speaker_id` 혼합 → 단어 필터·정렬·청크 분할·시각 보존.
3. `language_code: "kor"` → `ko-KR` 매핑, 실패 시 요청 로케일 유지.
4. 401/403/429/408/504/500/422 각각 → 오류 원인·문구·폴백 결정(취소는 `.stop`).
5. 본문 빌더: `pcm_s16le_16` 경로에서 헤더 파트 순서·boundary·총 길이·오디오 바이트 무변형.
6. 90분 초과 2조각: 오프셋·겹침 중복 제거·단조 증가, 1조각 실패 시 전체 폴백.
7. 계량기: 초/분/크레딧 계산, 120분 가드.
8. 선택·동의 저장이 제공자별로 섞이지 않음(Cartesia 동의가 Scribe로 새지 않음).

회귀(필수): `CartesiaInkRecognitionTests` 무수정 통과, `AutoCaptionSettingsUITests`, `BatchCaptionQueueUITests` 통과, 키 없는 신규 설치에서 자동 자막이 오늘과 완전히 동일.

## 8. 카탈로그·문서 반영

- `WhisperRecognitionBackendID`에 `elevenLabsScribe = "elevenlabs_scribe"` 추가, descriptor(`displayName: "ElevenLabs Scribe"`, `acceleration: .vendorSDK`, `networkPolicy: .networkRuntimeRequired`, `supportsTimestamps: true`, `supportsStreaming: false`, `isPrimaryV1Candidate: false`, `releaseGate: "user_key_consent_and_owner_approved_live_call"`).
- `WhisperRecognitionBackendSpikeCatalog.report`의 switch에 케이스 추가(빠뜨리면 컴파일이 깨진다). readiness는 `.requiresUserKeyAndConsent`.
- `AppleSpeechAutoCaptionBackend`에 `.elevenLabsScribe` + `sourceLabel "ElevenLabs Scribe"`.
- `python3 ios/Scripts/analyze_recognition_backend_alternatives.py` 실행 후 결과가 카탈로그와 어긋나지 않는지 확인(새 백엔드는 "증거 없음/not_run"으로 정직하게 남는다).
- `docs/project_reference/CODEMAP.md`의 클라우드 인식 행과 `docs/planning_queue/ACTION_ITEMS.md`의 미완 항목을 갱신(설계만 남은 것이 아니라 구현·시험 상태를 사실대로).

## 9. 확인 기준 (닫아야 할 gate)

- `ios/Scripts/build_lock.sh` 규약 + 외장 DerivedData로 빌드. 다른 세션의 dirty 파일은 건드리지 않고 내 경로만 스테이징.
- 위 테스트가 실제로 실행됐고 xcresult에 selector가 찍혀 있음(0건 실행은 통과가 아니다).
- 새 설치·키 없음·엔진 미선택: 동작·문구·성능이 오늘과 동일.
- Scribe 선택 → 확인 취소: 전송 0건, 온디바이스 실행.
- Scribe 선택 → 전송: 목 응답으로 자막 생성, 하류 파이프라인 무수정.
- 실패 주입: 온디바이스 폴백 완료 + 알림 1회.
- 저장소에 키·계정 식별자 0건(`check_sensitive.sh` 통과), 코드에 하드코딩 키 0건.
- §10의 실호출 스모크는 **승인 전까지 `blocked`로 두고**, 나머지 gate를 닫은 뒤 회신에 그 상태를 적는다.

## 10. 실제 API 호출 (대표님 승인 1건 필요)

이 저장소 규칙상 실호출은 승인 사항이다. 그래서 기본은 목 테스트까지.

- 승인 시 절차: 60초 클립 1개 → 1회 호출 → ① 응답 JSON 구조(단어 `type` 실제 값, `language_code` 표기) ② 실제 지연·본문 크기 ③ 계정 사용량 화면의 차감 전후(스크린샷) ④ 예상 비용(공개 요율 기준 60초 ≈ 330크레딧, Grant의 0.001% 수준) 확인 → `ios/Reports/ELB1209A01/live-smoke.md`에 기록.
- 금지: 여러 번 호출해 평균 내기, 실패 시 재호출, 유료 파라미터 켜기, 결제·플랜 변경.

## 11. 하지 말 것

- 위 승인 전 실제 ElevenLabs API 호출(크레딧 사용).
- 앱에 대표님 키·계정을 넣는 것, 키를 어떤 파일에도 적는 것.
- 기본 엔진을 클라우드로 바꾸는 것, 온디바이스 폴백을 없애는 것.
- 프라이버시 문구·App Store 개인정보 라벨을 임의로 고치는 것(§6 보고만).
- Cartesia 경로 삭제·이름 변경, `CartesiaInkRecognitionTests` 약화.
- App Store Connect·TestFlight 업로드·심사 제출·가격 변경.
- `sourceText(...)`로 고정된 테스트를 새 파일 경로로 옮기면서 갱신을 빠뜨리는 것 — 옮기면 그 테스트의 고정 경로도 같은 커밋에서 고친다.

## 12. 참고

- `pickle-bridge/README.md`(회신 형식·`done/` 보존), `AGENTS.md`(요청 ID·보고·빌드 규칙)
- 관련 기존 지시서: `pickle-bridge/inbox/2026-12-07-1925-cartesia-ink-stt-engine.md`(FNR1207A01, 이 경로의 원형), `pickle-bridge/inbox/20261208-2139-cohere-transcribe-2-finalier-stt.md`(CTR1208A03, 워드 타임스탬프 기준)
- 클라우드 자막 설계 대기 건: `taption-down/workbuddy-bridge/inbox/2026-12-07-finalier-cloud-subtitle-spec.md`(FNL1207A01) — **이 지시서와 합치지 말고 별건으로 둔다**
- 공식 문서: <https://elevenlabs.io/docs/api-reference/speech-to-text/convert> · <https://elevenlabs.io/docs/overview/capabilities/speech-to-text> · <https://elevenlabs.io/pricing/api>
- 한국어 근거: GigaSpeechBench(arXiv `2606.28884`, 한국어 CER 표) · koedesk STT Bench Track A(2026-07·11, FLEURS 한국어)
