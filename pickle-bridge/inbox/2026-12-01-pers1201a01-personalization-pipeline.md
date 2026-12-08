---
id: 2026-12-01-pers1201a01-personalization-pipeline
created_at: 2026-12-01T19:20+09:00
status: pending
title: FINALiER 개인화 AI 파이프라인 설계 v2 — 코드 대조·구현 명세·승인/미승인 이중 경로
from: 비야
request_id: PERS1201A01
basis: 대표님 직접 지시 (2026-12-01, PERS1201A01 + 추가 지시 #77140)
---

# PERS1201A01 — FINALiER 개인화 AI 파이프라인 설계 v2

작성: 2026-12-01 비야 · 상태: **대표 확정 설계, 구현 착수는 대표 승인 후.** 이 문서는 ① 코드 현황 대조 결과, ② 구현 착수 가능한 수준의 명세, ③ 로켓런처 승인/미승인 두 경로의 실행 설계다.

v1(2026-12-01 18:55 커밋 `206855c`)은 개념·흐름·헛점 10건까지였다. v2는 **0절의 "검색 미확인"을 실제 코드 대조로 교체**하고, 모델·어댑터 형식, 학습 쌍 스키마, 암호화 정합성, 비용·스토리지 상한, 중계 재사용 지점, 승인/미승인 이중 경로를 채웠다. 대표님 지시 #77140(로켓런처 승인·미승인 양쪽 설계)은 7절이다.

대조 기준 커밋: `taption-studio` main `206855c`(2026-12-01 18:55), `Ai-Subtitle-Studio` `8301cd9`, `taption-plan` `server/trip-relay` 현재 작업 사본.

---

## 0. 코드 현황 대조 (v1의 "검색 미확인" 해소)

**결론부터: 학습 루프는 미구현이 아니다.** 두 저장소에 나뉘어 이미 상당 부분 구현돼 있고, 빠진 것은 ① 자동 수집, ② 서버·계정, ③ 암호화, ④ 두 저장소의 모델 기준 통일이다.

### 0.1 영역별 실측

| 영역 | 상태 | 근거 (파일·심볼) | 남은 것 |
|---|---|---|---|
| Whisper / STT | **구현** | `ios/Packages/TaptionSpeechRuntimeKit/`(WhisperKit·Core ML, `SpeechRuntimeModelCatalog`, `SpeechRuntimeWhisperModelLifecycle`, `WhisperRecognitionAudioExtractor`), `TaptionSpeechPolicy/WhisperRecognitionSTT2SelectionPlanner.swift`(자동/Whisper/Deepgram 선택, 커밋 `d52d05a` STTENG1130), `TaptionVADRuntime` | 없음(온디바이스 Whisper는 이미 축) |
| 자막 편집 모델 | **구현** | 편집은 자막 트랙(`SubtitleSegment`)·명령·undo 단위로 처리. 학습용 모델은 `SubtitleTrainingPair.swift`의 `TimedText`/`SubtitleTrainingPair(rawText,targetText,targetStart,targetEnd)` + `SubtitleTrainingPairExtractor`(시간 겹침 병합, 순수 함수) | 편집 저장 시 **자동 쌍 적재 없음** — 지금은 사용자가 설정에서 Export Dataset을 눌러야 쌍이 생긴다 |
| 학습 루프 (iPad) | **부분 구현** | `ios/Packages/TaptionSubtitleLearningKit/`(20파일): `SubtitleLearningDatasetManifest`(`taption.subtitle_learning_dataset.v1`), `SubtitleLearningLLMAdapterContracts`(`taption.subtitle_learning_llm_adapter.v1`, `mlx_lora_peft`), `SubtitleLearningArtifactImport`(trust receipt `…manifest_trust_receipt.v1`), `SubtitleLearningArtifactStore`, `SubtitleLearningFeatureState`(기본 `isEnabled=false`, 최소 학습 20예), `SubtitleLearningJobState`, `SplitMergeLearner`, `CustomSubtitlePolicyBundle/Store`. 실행은 `ios/Taption/Core/Common/SubtitleLearning/SubtitleLearningArtifactProposalRuntime.swift`가 `LocalLLMRuntime.generate(adapterDirectory:)`로 어댑터를 얹어 제안 생성 → 사용자 수락 | **수동 3단계 루프**(내보내기→맥 학습→가져오기)만 존재. 자동 축적·자동 반영·서버 전송 없음. iPad 자체 학습은 `stylePolicy`만(`SubtitleLearningTrainingCapability.isAvailableOnIPad`) |
| Mac 학습 파이프라인 | **구현** | `tools/subtitle_learning_trainer/`(2,847줄): `catalog.py`(qwen3-1.7b/4b 리비전 고정, Apache-2.0), `pipeline.py`(prepare→style/boundary fit→mlx_lm.lora 학습→held-out 2회 평가→OpenSSL 서명 manifest→ZIP 봉투), `jobs.py`(job 상태기계·취소·재개·원자 발행, `create_job_request`/`run_job`/`cancel_job`/`resume_job`) | 서버·GPU 워커 연결 없음(로컬 전용, 네트워크 차단 `HF_HUB_OFFLINE=1`) |
| Mac 개인화(Ai-Subtitle-Studio) | **구현** | `core/personalization/`(21,807줄): `text_lora_runner.py`(mlx_lm.lora), `stt1_whisper_adapter_runner.py`(Whisper LoRA), `deferred_editor_learning.py`(편집 저장→학습 큐→유휴 트레이너), `text_lora_dataset.py`(프로젝트 편집·교정 사전·스타일 프로필에서 코퍼스), `golden_regression.py`, `lora_retention.py`, `lora_trial_scoring.py`, `lora_quality_buckets.py`, `lora_gpu_acceleration.py`(MLX Metal / torch MPS·CUDA) | iPad 계약과 불일치(0.2 G1) |
| BYOA(외부 AI) | **설계만** | `docs/product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md`(ADR `AIX1125P00`, 2026-11-29 대표 결정으로 앱 소유 중계 기본), `EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`(플래그 `app_owned_relay_default=true`) | 앱에 전송 코드 0. `URLSession`은 모델 내려받기(`AIModelInstaller`·`SpeakerDiarizationEngineModelInstaller`)와 버그리포트(`BugReportPostHogSender`) 3곳뿐, 학습·개인화 데이터 전송 없음. Keychain 미사용 |
| 클라우드·인증·저장 | **미구현** | `ios/Reports/AIASST1128/result.md`(FEAT-031 설계: `finalier-ai-relay` Worker, App Attest, D1/KV)만 존재. 앱 소스에 App Attest 검색 0건 | 전부 신규 |
| 암호화 | **미구현** | `CryptoKit` 사용은 SHA-256 다이제스트뿐. `ios/` 전체에 `AES.GCM`/`ChaChaPoly`/`SymmetricKey` 0건 | 6절 전체가 신규 |
| App Store 2.5.2 대응 구조 | **이미 코드에 반영** | 어댑터는 `.safetensors`+`adapter_config.json` 데이터만, 실행은 앱 내 MLX 런타임, ZIP 검증(`ZIP_STORED`만·심볼릭/중복/경로이탈 거부·파일별 SHA-256), `trustReceipt.isReleaseEligible`(서명 `verified_signed` + `promotionEligible`만 통과) | 심사 노트·개인정보 문구 작성 |

### 0.2 대조에서 드러난 실제 결함 6건 (구현 착수 전에 반드시 닫는다)

**G1. 베이스 모델 기준이 두 저장소에서 다르다 — 어댑터가 iPad에서 거부된다.**
- `Ai-Subtitle-Studio/core/personalization/text_lora_runner.py` 기본값: `mlx-community/Meta-Llama-3.1-8B-Instruct-4bit`.
- iPad는 `AIModelCatalogStore`에 바인딩된 `qwen3_1.7b_4bit`/`qwen3_4b_4bit`만 받고, `SubtitleLearningArtifactProposalRuntime`이 `adapter.baseModel.id/revision`과 `mlxSwiftVersion 0.31.6`/`mlxSwiftLMVersion 3.31.4`를 **정확히 일치**시켜야 통과시킨다(`isCompatible`).
- 즉 지금 Mac 스튜디오 기본값으로 학습한 어댑터는 iPad에서 `incompatibleModel`로 반드시 실패한다. 게다가 `subtitle-learning-model-matrix.json`(AL8R4M2Q7V)은 GPL/AGPL 금지 + Apache-2.0 Qwen만 등재했고, Llama 3.1 Community License는 등재돼 있지 않다.
- **조치: Mac 스튜디오 기본 베이스를 `qwen3-1.7b-4bit`(고메모리 `qwen3-4b-4bit`)로 바꾼다. 두 저장소의 모델 id·리비전·라이선스는 한 파일(`catalog.py` ≡ `AIModelCatalogStore`)에서만 정의한다.**

**G2. 학습 쌍에 편집 이력이 없다.**
`SubtitleLearningDatasetExample`의 필드는 `id, sourceID, rawText, targetText, startFrame, endFrame, originalStartFrame, originalEndFrame, groundTruth, split` 10개뿐. 편집 횟수·undo·화자·도메인·STT 엔진·단어 타임스탬프가 없어 "반복 수정"을 판정할 수 없다. → 4절 v2 스키마.

**G3. 반복 수정 판정이 파이프라인에 없다.**
`pipeline.prepare_dataset()`은 `human_reviewed=true`만 거르고(`weak_ground_truth` → `rejected.jsonl`), 중복·순서·FPS만 본다. 한 번만 나온 수정도 그대로 학습된다. → 4.3 필터.

**G4. 6절 암호화가 코드에 한 줄도 없다.**
개인화 산출물은 현재 기기 Documents에 평문 ZIP으로 남는다.

**G5. 서버·계정 축이 없다.**
중계는 `taption-plan/server/trip-relay`에 일반 기능으로만 존재. 개인화용은 테이블·라우트·쿼터 전부 신규(13절 재사용 지점).

**G6. Mac 스튜디오에는 "올린다"는 개념이 없다.**
코퍼스·교정 사전·학습 큐가 프로젝트 폴더에 평문으로 쌓이고, 공용 데이터 수집 경로가 설계돼 있지 않다. 서버를 붙일 때 이 경계를 먼저 정하지 않으면 개인 자막이 그대로 올라간다.

---

## 1. 핵심 개념 (v1 유지 + 확정 사항)

FINALiER 차별화의 핵심은 **개인화 AI**다. 쓸수록 본인 말투·습관에 맞게 자막이 다듬어진다. 두 층이다.

- **공용 베이스 모델**: 전 사용자 공통. **Qwen3 1.7B 4bit(기본) / 4B 4bit(고메모리), mlx-community 리비전 고정, Apache-2.0.** 언어별 분리.
- **개인 LoRA 어댑터**: 사용자별 말투·고유명사·습관. PEFT/MLX LoRA, 1.7B rank 8 기준 **8~24MB**(추정), 4B 16~48MB. 베이스 위에 얹는다.

확정 사항 두 개:
1. **베이스는 하나로 못 박는다.** 두 저장소가 다른 베이스를 쓰면 어댑터 계약이 성립하지 않는다(G1).
2. **어댑터는 "코드"가 아니라 "데이터"다.** 이 판단이 App Store 심사의 근거이고, 5절에서 형식으로 강제한다.

---

## 2. 학습 루프

- 기준점은 **최초 생성된 자동 자막**(Whisper/Deepgram 원출력)이다.
- 사용자의 편집(텍스트 수정·세그먼트 조정·줄바꿈)을 세션 단위로 기록해 `(최초 자동 자막, 최종 편집본)` 쌍을 만든다.
- 지금의 Export Dataset은 **1회성 수동 내보내기**다. v2는 편집 저장 시 `deferred_editor_learning`(맥)과 같은 방식으로 **쌍 후보를 기기에 적재**하고, 학습 요청 시점에만 정제·확정한다. 서버로는 확정 쌍만 간다(동의 시).
- 사용자는 평소처럼 편집만 하면 된다. 요청은 설정에서 한 번.

생애주기: `수집(기기)` → `정제·필터(4절)` → `쌍 확정` → `학습(7절 워커)` → `검증(이전 모델 대비)` → `배포(어댑터)` → `되돌리기(이전 어댑터)`.

---

## 3. 파이프라인 전체 흐름 (기존 코드에 붙는 지점 표시)

1. **수집** — 앱이 쌍 후보를 기록. 기본은 기기 로컬. `SubtitleLearningDatasetManifest` v2(4절).
2. **접수** — Cloudflare 중계(`finalier-ai-relay`, 전용 Worker 신설·복사 고정)가 요청·쌍을 받아 대기열에 넣는다. 앱은 중계와만 통신하고 외부 AI 키를 갖지 않는다(App Attest 기기 토큰, AIASST1128 설계 계승).
3. **운영 화면** — 별도 대시보드를 만들지 않고 **기존 뽀끼 플랜 대시보드에 FINALiER 섹션**을 붙인다(수집 현황·대기열·GPU 작업 상태·배포 버전·베이스-어댑터 쌍 관리·워커 선택).
4. **실행** — 대시보드가 작업을 밀어 넣는다. 실행 주체는 **워커 계약 하나**로 추상화한다(7.1). 지금 그 계약은 `tools/subtitle_learning_trainer/jobs.py`의 job request JSON에 이미 있다.
5. **정제** — 공용 가능한 부분(일반 오인식·공통 띄어쓰기·구두점)은 공용 베이스로, 개인 부분(말투·고유명사·선호 표현)은 개인 어댑터로 나눈다. 고유명사는 기본 개인.
6. **학습** — 공용 베이스는 모인 쌍으로, 개인 어댑터는 본인 쌍으로만 LoRA.
7. **검증** — `pipeline.py`가 이미 하는 방식 그대로: source-disjoint `test.jsonl`에 베이스/어댑터 두 번 돌려 `adapter_loss ≤ base_loss`일 때만 `promotion_eligible=true`. 아니면 실패로 닫는다(fail closed).
8. **배포** — 어댑터는 데이터 파일(ZIP 봉투)로 앱에 내려온다. 실행 로직은 앱 고정. 베이스와 어댑터를 따로 받는다. App Store 심사는 거치지 않는다(2.5.2 대응, 5.4).

---

## 4. 학습 쌍 스키마 v2와 노이즈 필터

### 4.1 현행 (v1) — 코드 그대로

`taption.subtitle_learning_dataset.v1` / `SubtitleLearningDatasetExample`

| 필드 | 형 | 비고 |
|---|---|---|
| `id` | UUID | 행 식별 |
| `sourceID` | String | 프로젝트/미디어 식별자. **split 누설 방지 단위** |
| `rawText` / `targetText` | String | STT 원출력 / 검수 완료본 |
| `startFrame` / `endFrame` | Int | 검수본 기준 (프레임) |
| `originalStartFrame` / `originalEndFrame` | Int? | 검수 전 구간(provenance) |
| `groundTruth` | `reviewed` / `weak` | weak는 학습 split 진입 금지 |
| `split` | `train`/`validation`/`test`/`rejected` | source 단위 분리 |
| 제약 | 예 50,000행, 텍스트 20,000자, source-disjoint, test/val은 source 3개 이상 | `SubtitleLearningDatasetManifest` |

### 4.2 v2 추가 필드 (이름 고정, 서버·워커 공용)

| 필드 | 형 | 목적 |
|---|---|---|
| `schema` | `taption.subtitle_learning_dataset.v2` | 하위호환 판별 |
| `pairID` | UUID | 쌍 단위 추적(같은 쌍의 재학습 중복 방지) |
| `projectID` | SHA-256(프로젝트 UUID + 사용자 salt) | 서버에서 원본 프로젝트를 역추적할 수 없게 |
| `language` | BCP-47 | `kor`, `eng`, `jpn` |
| `sttEngine` | `whisper` / `deepgram` / `auto` | 엔진별 오류 성향 분리 학습 |
| `sttModelVersion` | String | 모델 교체 시 오염 차단 |
| `avgLogprob` | Double? | Whisper 신뢰도(저신뢰 구간 필터) |
| `rawWords` | `[{text,start,end,prob?}]` | 단어 타임스탬프. 겹침 정렬을 문장 단위에서 단어 단위로 올린다 |
| `editCount` | Int | 세션 내 커밋된 편집 수 |
| `undoCount` | Int | 되돌린 편집 수 |
| `reverted` | Bool | 편집 후 원상복구(자동 자막과 최종본이 같음) |
| `editDistance` / `editRatio` | Int / Double | 정규화 레벤슈타인 / max(len) |
| `speakerTag` | String? | 화자(있으면). 화자별 어휘 학습 |
| `domainTag` | String? | `news`,`vlog`,`interview`,`lecture`,`auto` 등 사용자 선택 |
| `glossaryHits` | [String] | 교정 사전이 실제로 적용된 항목(사전-RAG 연결) |
| `reviewState` | `reviewed`/`weak`/`rejected` | `groundTruth` 상위 호환 |
| `rejectReason` | String? | 필터 사유 기록(관측용) |

- 전송 단위는 **정규화 텍스트 + 위 메타데이터**뿐. 음성·파형·썸네일·프로젝트 파일 없음(현행 방침 유지).
- 상한: 작업당 5,000쌍 / 4MB(서버), 전체 예시 50,000행(현행 계약 유지).

### 4.3 노이즈 필터 — 하드 제외(학습 진입 불가)

| 조건 | 판정 | 이유 |
|---|---|---|
| `undoCount>0` 이고 `reverted=true` | 제외 | 사용자가 되돌린 것은 정답이 아니다 |
| `editDistance == 0` | 제외 | 학습 신호 0 |
| `editRatio > 0.6` | 제외 | 재작성이지 교정이 아니다(원문 보존 원칙 위반) |
| `editCount > 20` 또는 세션 30분 초과 | 제외 | 다른 작업이 섞였다 |
| `avgLogprob < -1.0` (Whisper) | 제외 | 저신뢰 → 정답 자체가 흔들린다 |
| 언어 불일치(`language` ≠ 행 문자 언어 휴리스틱) | 제외 | 오염 |
| 같은 `pairID` 재전송 | 제외 | 중복 |
| `reviewState=weak` | 학습 split 제외(통계 전용) | 현행 계약 |
| 숫자·기호만 바뀐 1회성 수정 | **어댑터 학습 제외 → 개인 사전으로** | LoRA로 배울 것이 아니라 치환표 |
| 고유명사만 바뀐 1회성 수정 | **개인 사전 후보로** | 공용 누출 방지(12.1-2) |

### 4.4 "반복 수정" 판정 기준 (구체 수치)

정규화 키 = `(language, 정규화(오인식어), 정규화(수정어))` (공백·조사 어미 정리 후).

- **사전 승격**: 같은 키가 **서로 다른 프로젝트 2개 이상** 또는 **같은 프로젝트의 다른 구간 3회 이상** → 개인 교정 사전 후보(`candidate`).
- **어댑터 학습 대상**: 다음을 모두 만족하는 쌍만.
  1. `reviewState=reviewed` 2. 4.3 제외 아님 3. `editRatio ≤ 0.45` 4. 해당 언어에서 **반복 패턴이 1개 이상 확인**(위 사전 승격을 만족한 키가 그 프로젝트에 존재) 5. 누적 **20쌍 이상**(현행 `minimumTrainingExamples=20`).
- **1회성 수정**은 어댑터에 넣지 않는다. 사전 후보로만 두고, 같은 수정이 두 번째 나오면 그때 승격한다.
- **split**: `sourceID`(프로젝트/미디어) 단위 분리 유지. 시간 순 **마지막 10%** 프로젝트를 `test`로 두고, `test`에 최소 3 source가 없으면 학습을 거부한다(현행 `sourceSplitLeak`·3-source 규칙 계승).

---

## 5. 모델·어댑터 형식과 온디바이스 실행

### 5.1 베이스 (못 박음)

| 항목 | 값 |
|---|---|
| 기본 | `qwen3-1.7b-4bit` — `mlx-community/Qwen3-1.7B-4bit` @ `3b1b1768f8f8cf8351c712464f906e86c2b8269e`, Apache-2.0, 최소 4GiB |
| 고메모리 | `qwen3-4b-4bit` — `mlx-community/Qwen3-4B-4bit` @ `4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25`, Apache-2.0, 최소 8GiB |
| 런타임 | MLX Swift `0.31.6` / mlx-swift-lm `3.31.4` (앱 바인딩 값) |
| 단일 소스 | Mac `catalog.py`와 iPad `AIModelCatalogStore`가 같은 표를 갖는다. 한쪽만 바꾸면 빌드 게이트에서 실패시킨다 |

Mac 스튜디오 기본값(Llama-3.1-8B)은 이 표로 교체한다(G1).

### 5.2 어댑터 파일 형식 (이미 코드가 강제하는 계약)

- **형식**: PEFT/MLX LoRA. `adapter_format = "mlx_lora_peft"`, `adapter_config.json`(또는 `config.json`) + `*.safetensors`. `fine_tune_type`는 반드시 `lora`(다른 값은 `descriptorInvalid`).
- **아카이브**: ZIP `STORE`만(무압축). 파일 수 ≤256, 파일당 ≤256MB, 합계 ≤512MB. 심볼릭·중복 경로·경로 이탈 거부. 파일별 `sha256`+`size` 전수 대조 후에만 풀린다.
- **크기(추정)**: 1.7B rank 8 target 4모듈 ≈ 8~24MB, rank 16 ≈ 16~48MB. 4B는 그 2~3배. 512MB 상한은 여유지만, 상한을 올리지 않는다(공격면).
- **호환 필드**: `base_model.id/revision`, `runtime.name/mlx_swift_version/mlx_swift_lm_version`이 iPad와 정확히 같아야 한다. 이 5개가 어댑터의 "지문"이다.

### 5.3 무결성·서명 (3중)

1. **manifest 서명** — Mac이 `openssl dgst -sha256 -sign`(RSA/ECDSA)으로 canonical SHA-256 payload에 서명. 공개키는 앱 번들에 고정, 개인키는 Mac `~/.config/taption/trainer-signing.pem`에만. 개인키는 저장소에 넣지 않는다.
2. **trust receipt** — `signature_status ∈ {verified_signed, development_hmac, development_unsigned}`. iPad 릴리스 게이트는 `verified_signed` + `promotion_eligible`만 통과(`isReleaseEligible`).
3. **payload/파일 해시** — 봉투 전체 SHA-256 + 파일별 SHA-256. 서명은 "누가 만들었나", 해시는 "무엇이 왔나"를 보증한다.

체크섬/서명 기준을 한 줄로: **서명되지 않았거나, held-out에서 베이스보다 나쁘거나, 파일 해시가 하나라도 다르면 적용하지 않는다.**

### 5.4 App Store 심사 (Guideline 2.5.2)

조항 원문(developer.apple.com/app-store/review/guidelines, 2026-12-01 확인):

> 2.5.2 Apps should be self-contained in their bundles, and may not read or write data outside the designated container area, nor may they download, install, or execute code which introduces or changes features or functionality of the app, including other apps.

우리 구조가 걸리지 않는 이유와, 걸리지 않게 **형식으로 강제하는** 방법:

| 심사가 보는 것 | 우리 구조 |
|---|---|
| 실행 코드 다운로드 | 없다. 내려오는 것은 `.safetensors`(가중치)와 `.json`(설정·정책)뿐. 스크립트·플러그인·동적 라이브러리·JS 없음 |
| 기능 추가/변경 | 없다. 자막 보정이라는 **이미 있는 기능의 파라미터**가 바뀐다. 새 화면·새 기능이 생기지 않는다 |
| 실행 위치 | 앱에 링크된 MLX 런타임이 기기에서 실행. 원격 실행 없음(추론 API 호출 아님) |
| 검증 | 서명 + SHA-256 + held-out 비교 통과분만. 변조 파일은 적용 전에 거부 |
| 사용자 통제 | 끄면 아무것도 받지 않는다. 이전 어댑터로 언제든 되돌린다 |

**금지 목록(형식으로 차단)**: Core ML `.mlpackage`(실행 그래프 포함 → "코드" 논란 소지), 커스텀 연산자, 컴파일된 Metal 라이브러리 동봉, WASM, ZIP 안의 실행 파일. 어댑터는 항상 safetensors+json.

심사 노트에 넣을 5줄(제출 시): ① 다운로드물은 ML 가중치·설정 데이터 ② 코드·플러그인·스크립트 없음 ③ 실행은 앱 내 런타임 ④ 서명·해시 검증 후에만 적용 ⑤ 사용자 끄기·되돌리기 가능.

함께 걸리는 조항: 2.4.2(발열·배터리 — 7.3② 야간 학습 제한), 5.1.1(개인정보 수집 목적·동의), 3.1.1(1회 결제만, 구독 없음).

### 5.5 기기 실행 비용(실측 기준값)

- 청크 24 cue, `maxTokens = max(512, cues*64+128)` (현행 코드). 1.7B 4bit에서 청크당 수 초, 24cue 기준 1분 내외(대표 iPad Pro M2 추정).
- 메모리: 1.7B 4bit 4GiB 바인딩, 4B 8GiB. 아이패드 8GB 기기에서 4B는 동시 작업 주의.
- 어댑터 로딩: `materializeAdapter` → 임시 디렉터리 → `LocalLLMRuntime.generate(adapterDirectory:)`. 임시 디렉터리는 `defer`로 삭제(현행).

---

## 6. 암호화·복구 키 — 구현 정합성

### 6.1 키 계층 (PIN은 키가 아니라 "여는 열쇠")

```
PIN(6자리) ──Argon2id/PBKDF2──▶ KEK (로컬 wrapping key, 256-bit)
                                 │ AES-256-GCM wrap
                                 ▼
                       MK (기기 랜덤 256-bit master key)
                                 │ AES-256-GCM
                                 ▼
                 모든 개인 데이터(쌍·사전·어댑터·프로필)
복구 키(32바이트 랜덤) ──KDF(salt 분리)──▶ RK ──wrap──▶ MK  (별도 봉인)
```

- **PIN 변경 = MK 재래핑만.** KEK만 다시 파생하고 MK 봉인 blob만 갈아 끼운다. 대용량 재암호화가 없다. 이게 이 구조를 쓰는 이유다.
- **복구 키 = MK의 별도 백업 래핑.** 복구 키로 RK를 파생해 MK를 연다. PIN과 독립이라 PIN 분실과 복구 키 분실이 서로를 막지 않는다.
- 서버는 MK·KEK·PIN을 절대 모른다. 복구도 서버가 못 한다(가입 화면 명시, 12.1-4).

### 6.2 구체 파라미터

| 항목 | 값 |
|---|---|
| KDF | Argon2id 권장: m=64MiB, t=3, p=4 (기기에서 100~300ms 목표). 미지원 시 PBKDF2-HMAC-SHA256 600,000회(OWASP 2023 권고) |
| salt | 16바이트 랜덤, 기기 로컬 저장(백업 시 함께) |
| wrap | AES-256-GCM, AAD = `taption-pers-v1|wrap|pin` / `…|recovery` |
| MK | 256-bit `SecRandomCopyBytes` |
| PIN 시도 제한 | 기기 로컬 실패 카운터. 5회 후 1초 지연 누적, 10회 후 PIN 잠금 → 복구 키만 허용. 서버 검증 없음(오프라인 동작) |
| 복구 키 표기 | 32바이트 → Crockford Base32 26자 또는 24단어 니모닉. 인쇄/암호 관리자 보관 |
| 저장 위치 | KDF 파라미터·salt·wrap blob은 앱 컨테이너 파일. PIN·MK는 Keychain에도 평문 저장하지 않는다. 생체인증(LocalAuthentication)은 PIN 입력을 대체하는 게이트로만 |
| 파일 암호화 | AES-256-GCM, 파일별 nonce, AAD = `taption-pers-v1|data|{userID}|{kind}|{id}` |

6자리 PIN의 엔트로피는 약 20bit다. 그래서 **KDF 강도 + 시도 제한**이 실질 방어선이고, Argon2id 파라미터를 낮추면 안 된다. 이 문장을 구현 주석에 남긴다.

### 6.3 서버 학습과 E2E의 정합 (v1의 모순 해소)

v1의 7절은 "복호화는 앱이 한다"였는데 4절은 "서버 GPU가 학습한다"였다. 서버가 평문을 봐야 학습이 되므로 둘은 충돌한다. 해소 방식:

1. **기기 학습(아이패드/맥)**: MK는 기기를 떠나지 않는다. 완전 E2E.
2. **서버 학습(GPU) — 위임 봉투**: 사용자가 그 작업에 한해 동의하면, 앱이 **일회성 작업 키 EK(256-bit 랜덤)** 를 만든다.
   - 학습 데이터는 EK로 AES-256-GCM 암호화해 업로드.
   - EK는 **워커 공개키**(워커별 고정 EC/RSA, 대시보드에 공개)로 봉인해 함께 보낸다.
   - 워커는 자기 개인키로만 EK를 열 수 있고, 작업 종료 시 EK·평문을 파기한다.
   - 반환되는 어댑터는 사용자 공개키로 봉인하고, 앱이 MK로 다시 감싼다.
   - **MK와 PIN은 어떤 경로로도 나가지 않는다.** 서버가 갖는 것은 그 작업의 데이터뿐이고, 작업 단위로만 열린다.
3. 서버 저장: 봉투만 남기고 원본 쌍은 학습 완료 후 삭제(v1 4절 방침 계승). 남은 봉투도 서버가 못 연다.

### 6.4 구현 파일(신규) 위치 제안

`ios/Taption/Core/Release/Security/` 아래: `PersonalizationKeyVault.swift`(KDF·wrap·unwrap), `PersonalizationRecoveryKey.swift`, `PersonalizationEnvelopeCrypto.swift`(파일 암복호), `PersonalizationDelegationSeal.swift`(EK·워커 공개키). 경계 문서(`boundaries/architecture.md`)에 소유자 등록을 같은 배치에서 한다.

---

## 7. 실행 경로 — 로켓런처 승인(A) / 미승인·크레딧 소진(B) 이중 설계

대표님 지시 #77140. **두 경우 모두 파이프라인이 돌아야 하고, 코드는 하나여야 한다.** 그래서 먼저 워커 계약을 고정하고, 그 아래에서 워커만 교체한다.

### 7.1 워커 계약 (이미 존재하는 것을 그대로 쓴다)

`tools/subtitle_learning_trainer/jobs.py`의 job request JSON이 곧 워커 인터페이스다.

```json
{
  "paths": {"job_dir": "...", "input": "...", "model_dir": "...",
            "prepared_dir": "...", "output_dir": "...", "cancel_marker": "..."},
  "config": {"iterations": 1200, "batch_size": 1}
}
```
- 상태: `state.json`에 `queued → running(preparing→training) → completed|failed|cancelled`, `phase`, `completed_stages`, `failure_code`.
- 취소: `cancel.marker` 파일 생성(워커는 0.1초 폴링으로 프로세스 종료).
- 재개: `resume`(취소 마커 삭제 후 이어서). 상한: `iterations ≤ 1,000,000`, `batch_size ≤ 1024`, 샘플 ≤ 50,000.
- **추가 필드 하나만 넣는다**: `"worker": "mac_mlx" | "kakao_gpu" | "aws_gpu" | "ipad_local"`. 나머지 계약은 동일. 이 필드가 7.2/7.3을 가른다.

### 7.2 Case A — 로켓런처 승인 (카카오 GPU 워커)

- **인스턴스**: `p2i.6xlarge` (NVIDIA A100 80GB ×1, 24 vCPU, 192GiB). **5,334원/시간, 분 단위 과금, VAT 별도**(kakaocloud.com Virtual Machine 요금, 2026-12-01 확인).
- **예산 환산**: Launch 500만 원(1년) → **약 937 A100-시간**(5,000,000 ÷ 5,334). 스팟 항목은 공식 요금표에 없다 → 콘솔에서 확인하고, 있으면 스팟을 우선한다(중단 대비 30분 체크포인트).
- **비용 상한(기본값)**: 작업당 **GPU 2시간(≈10,668원)**, 일 8시간, 월 40시간(≈213,360원). 잔액 10% 도달 시 워커 중지.
- **자동 종료(타임아웃) 5중**: ① 학습 정상 완료 ② `iters` 소진 ③ **110분 경과** ④ `cancel.marker` ⑤ 예산 임계 이하 → `shutdown -h now` + 인스턴스 종료 API 호출 + 종료 로그를 D1에 기록. 워커는 시작 시 `trap`으로 어떤 종료에도 인스턴스 종료를 걸어 둔다(요금 누수 방지).
- **속도(추정)**: 1.7B LoRA 1,000~3,000 iters, A100 단일 — **5~15분**. 같은 작업 M시리즈 MLX — **20~60분**. (추정치, 첫 실측으로 대체)
- **제약**: 결제 카드는 크레딧 소진 후 자동 과금이 기본이다. **크레딧 소진 시 자동 과금을 막는 설정을 콘솔에서 확인하고 켠 뒤에만 워커를 배포한다**(대표 승인 항목).
- **워커 코드**: `taption-studio/tools/subtitle_learning_trainer/`를 그대로 받아 `python -m tools.subtitle_learning_trainer.cli` 회수 루프만 감싼다. 학습 로직은 새로 쓰지 않는다(중복 구현 금지).

### 7.3 Case B — 로켓런처 미승인/크레딧 소진 (100% 자립, 0원)

세 워커를 같은 계약으로 돌린다. 우선순위는 대시보드 설정 `worker_order` 하나로 바꾼다.

1. **맥북 (`mac_mlx`)** — 기본 경로이자 이미 동작하는 경로. Apple Silicon MLX Metal, `HF_HUB_OFFLINE=1`·`TRANSFORMERS_OFFLINE=1`·`HF_DATASETS_OFFLINE=1`. 1.7B(4GiB)/4B(8GiB) 메모리 조건 확인. 맥이 꺼져 있으면 대기열에 쌓고 켜지면 이어서 처리(현행 `resume`).
2. **아이패드 (`ipad_local`)** — 야간 온디바이스. **신규 구현**이며 조건을 못 박는다.
   - 실행 조건: 충전 중 + 배터리 > 50% + `ProcessInfo.thermalState` < `.serious` + 화면 잠금 + `BGProcessingTask` 20분 슬라이스. 조건이 깨지면 일시정지하고 다음 야간에 이어서.
   - 대상: 1.7B rank 8, 200쌍 기준 1야간 1잡(수십 분~수 시간 추정). 4B는 아이패드 학습 대상에서 제외.
   - 필요 작업: MLX Swift LoRA 학습 경로 추가(현재 앱은 추론만 링크). 실패·발열 시 맥 워커로 자동 이관.
3. **AWS 크레딧 (`aws_gpu`)** — 0원 크레딧 워커.
   - **확인된 크레딧**: AWS Activate 승인 메일 2026-11-19 07:52($1,000 티어), 그리고 2026-11-24 23:03 UTC(=11-25 08:03 KST) 대표 계정 앞 "Credits are approved/issued"(11-23 Portfolio $10,000 신청의 후속). 구조상 **총 $10,000(차액 $9,000 포함)**. 11-29 보고서의 "Bedrock $1,100" 표기와 액수가 어긋나므로 **실잔액은 Billing 콘솔에서 확인 후 상한을 확정**한다.
   - 상한: 월 **$200**(Bedrock용 배정과 별도 계정 항목으로 기록). GPU 인스턴스 단가는 콘솔에서 확인해 넣는다(예: $1/hr 가정 시 월 200시간).
   - 둘 다 0원이므로 **케이스 A가 막혀도 사용자 경험이 달라지지 않는다**(느려질 뿐).

### 7.4 두 경우의 차이 (실제로 달라지는 것)

| | Case A (승인) | Case B (미승인·소진) |
|---|---|---|
| 학습 시간(1.7B 1,200 iters) | 5~15분 (추정) | 맥 20~60분 / 아이패드 야간 1잡 (추정) |
| 비용 | 크레딧 5,334원/hr, 상한 월 40시간 | 0원(전기·기기만) |
| 사용자 대기 | 요청 후 30분 내 어댑터 수신 | "오늘 밤 또는 맥이 켜질 때" 안내 |
| 실패 시 | D1 기록 후 아래 단계로 자동 강등 | 맥→AWS→아이패드 순 |
| 공용 베이스 학습 | 가능(모인 쌍 전체) | 대표 본인 데이터 + 합성 데이터만 |
| 운영 부담 | 인스턴스 수명·예산 알림 | 맥 가동 시간 의존 |

### 7.5 전환 규칙 (자동)

```
요청 접수
 ├─ worker_order[0]=kakao_gpu & 로켓런처 잔액 ≥ 작업 최소비용 → Case A
 ├─ 아니면 mac_mlx 온라인 → Case B-1
 ├─ 아니면 aws_gpu 크레딧 > 0 → Case B-2
 └─ 아니면 ipad_local (야간 예약) → Case B-3
```
강등은 자동, 승격은 수동(대시보드 버튼)만. 크레딧이 돌아왔다고 이미 야간 예약된 작업을 깨우지 않는다.

---

## 8. 비용·스토리지 상한 (구체 수치)

**0원/구독 없음 정책 아래의 숫자 상한.** 초기에는 사용 제한 없이 시작하되(10절), 아래는 "비용 폭증만 막는" 값이다.

### 8.1 Cloudflare

| 자원 | 무료 한도 | 우리 상한 | 계산 |
|---|---|---|---|
| D1 쓰기 | 100,000행/일 | **80,000행/일**(현행 relay 캡 계승, 429 반환) | 작업 1건 ≈ 요청1+상태6+결과2 = 10행 → 8,000건/일 여유 |
| D1 저장 | 5GB | 1GB | 메타·큐만. 본문 없음 |
| R2 저장 | 10GB | **8GB**(90%에서 신규 업로드 거부) | 어댑터 1.7B rank8 ≈ 24MB, 개인당 최대 4개(현행+이전 3개) = 96MB → 약 85명. 4B는 개인당 최대 2개(96MB) |
| R2 Class A | 1M/월 | 200k/월 | 업로드 1,000건/일 상당 |
| R2 Class B | 10M/월 | 2M/월 | 다운로드 20건/사용자/일 상당 |
| Rate limit | — | POST 20회/분/IP, 전체 120회/분, 학습 요청 6회/분/사용자 | 현행 trip-relay 바인딩 계승 |

**개인당 어댑터 보관 상한 100MB(현행 1개 + 이전 3개 = 최대 4개, 4B는 현행 + 이전 1개), 전체 8GB.** 넘으면 새 학습 요청을 거부하고 이전 버전 정리를 요구한다.

### 8.2 학습 워커

| 항목 | 값 |
|---|---|
| 전역 동시 학습 | **1건**(10절 방침 계승) |
| 대기열 깊이 | 50건(넘으면 429 `queue_full`) |
| 사용자당 대기 | 1건, 요청 간격 10분 |
| 작업당 쌍 수 | ≤ 5,000(서버 경유), ≤ 50,000(로컬) |
| 작업당 payload | ≤ 4MB(서버), ≤ 64MB(로컬 manifest) |
| `iterations` | ≤ 1,000,000, 기본 `max(100, 쌍수×3)`(현행 공식) |
| `batch_size` | ≤ 1024, 기본 1 |
| 하트비트 | 60초, 3회 미수신(180초) → `failed` |
| 임차(lease) | 30분 후 재배정(relay `claim_lease_minutes` 계승) |
| GPU 타임아웃 | 110분 강제 종료(7.2) |
| 출력 토큰(검증 리포트) | 2,048 |

### 8.3 보관

- 마지막 접속 후 **1년**(현행). 만료 30일 전 고지 → 삭제.
- 어댑터 이전 버전 **3개**까지(4B 베이스는 1개). 4개를 넘으면 오래된 것부터 지운다.
- 서버 원본 쌍: 학습 완료 즉시 삭제(봉투만 남기면 서버도 못 연다).

---

## 9. 단계 (Case 순서 반영)

- **0단계 — 대표 본인 환경만.** 맥북(기존 `subtitle_learning_trainer`)으로 학습, 아이패드로 검증. **G1(베이스 통일)을 여기서 닫는다.** 서버 없음.
- **1단계 — 명세 확정·암호화.** 쌍 스키마 v2(4절), 필터(4.3), 키 계층(6절), 워커 `worker` 필드(7.1). 앱·맥 동시 작업.
- **2단계 — 중계·계정.** `finalier-ai-relay` 신설(App Attest·쿼터·R2 라우트), 대시보드 FINALiER 섹션. **배포는 대표 승인 후.**
- **3단계 — 워커 이중화.** Case A(카카오 GPU) 붙이고, Case B(맥·아이패드·AWS)는 이미 있거나 병행. 전환 규칙(7.5) 검증.
- **4단계 — 사용자 대상 수집("모델 개선 참여").** 공용 베이스 개선. 참여 데이터는 보너스, 기본은 대표 데이터 + 합성.

카카오클라우드 로켓런처는 학습 계산 자리에만 끼는 **교체 가능한 부품**이다. 붙여도 되고 안 붙여도 파이프라인은 돈다(기본 경로는 맥북).

---

## 10. 과금·저장·계정 (대표 결정, v1 유지)

- **1회 결제 유지. 구독 없음.**
- **서버 저장은 개인화만**: 자막 쌍·개인 사전·개인화 프로필·LoRA 어댑터. **영상·프로젝트 원본은 저장하지 않는다**(기기만).
- **초기에는 사용 제한 없음**. 단 8절의 최소 남용 방지선(동시 1건·간격·상한)은 처음부터. 사용량은 대시보드에서 관측하고, 튀면 그때 1인당 상한을 건다.
- **개인화 기능은 로그인 필요**(구글 + 애플). 기본 편집은 로그인 없이.
- **보관 1년**, 접속 시 갱신, 만료 전 고지 후 삭제. 앱 내 계정·데이터 삭제 병행(애플 심사 요구).

---

## 11. BYOA 연결 (v1 유지)

- 기기에 쌓인 개인 사전·수정 예시를 외부 AI 호출 시 함께 실어 보낸다(전체 수십 KB, 토큰 1만 개 안쪽. 지금 자막과 비슷한 예시만 골라).
- 역할 분담: 일상 다듬기는 로컬 개인화 모델, 어려운 문맥은 BYOA AI + 개인 프로필.
- 개인 프로필 전송은 프로젝트별 동의(기존 외부 AI 정책).
- **주의(코드 대조 결과)**: 앱에 Keychain·전송 계층이 아직 없다(`EXTERNAL_AI_CONNECTION_DESIGN.md` 결론 그대로). BYOA를 켜는 배치에서 `ExternalAICredentialStore`·`ExternalAITransport`를 함께 만든다. 개인 사전 전송은 그 계층 위에 얹는다.

---

## 12. 헛점과 보완책

### 12.1 v1의 10건 (전부 반영, 유지)

**데이터**
1. 최종 편집본이 항상 정답은 아니다 → 정답 인정 기준: 수정이 적은 쌍 + 반복 패턴만 학습, 1회성 수정은 버린다(4.4에서 수치 확정).
2. 공용/개인 분리 판정이 어렵다 → 고유명사는 기본 개인, 공용 승격만 확인 단계.
3. 옵트인 참여율이 낮다 → 공용 개선은 대표 데이터 + 합성 데이터 기본.

**보안**
4. 6자리 암호 분실 시 복구 불가 ↔ 복구 수단이 약점 → 복구 키 방식(6.1).
5. 어댑터가 말투 덩어리 → 암호화 보관 + 다운로드 시 본인 인증.

**운영**
6. 무제한 + 1회 결제는 GPU 비용 폭증에 약하다 → 최소 남용 방지선(8절).
7. 처리자가 맥 한 대라 꺼지면 정지 → 대기열 + 재개 + 대기 상태 표시(7.3).
8. 동의 철회 후 학습된 공용 모델에서 개인 쌍 제거 불가 → 동의 화면 명시.

**정책·품질**
9. 모델 다운로드를 코드로 볼 소지 → 데이터만, 실행 로직 고정, 심사 자료(5.4).
10. 개인화 품질이 기대 이하 → 적용 전 비교 화면, 이전 어댑터 보관·되돌리기.

### 12.2 이번 대조에서 새로 드러난 6건

11. **베이스 모델 불일치**(G1) — 지금 구조로는 어댑터가 iPad에서 100% 거부된다. 0단계 필수 수정.
12. **편집 이력 부재**(G2) — "반복 수정"을 판정할 수 없다. v2 필드 없이는 4.4가 동작하지 않는다.
13. **자동 수집 부재** — Export Dataset 수동 경로뿐. 사용자가 누르지 않으면 학습 데이터가 없다. → 편집 저장 시 쌍 후보 적재.
14. **E2E와 서버 학습의 모순**(6.3) — 위임 봉투로 해소. 이 결정 없이 서버 학습을 붙이면 6.1의 E2E 방침이 깨진다.
15. **중계 학습 로직의 키 모델이 다르다** — `trip-relay/src/ai-learning.js`는 **서버 비밀값(AI_LEARNING_KEY)** 으로 봉인하고 운영자 맥 야간 배치가 푼다. 개인화에 그대로 복사하면 서버가 평문을 본다. **복사 후 키 모델을 위임 봉투로 바꾸는 것이 필수**(13절).
16. **크레딧 액수 불일치** — AWS Activate 승인은 확인됐으나(AWS 승인 메일 2건), 11-29 보고의 "Bedrock $1,100"과 총액 표기가 어긋난다. 워커 상한을 정하기 전에 Billing 콘솔 실잔액을 읽는다(7.3).

---

## 13. 구현 전 확인 체크리스트

### 13.1 `taption-studio`에서 그대로 쓰는 것

| 쓰는 것 | 위치 | 용도 |
|---|---|---|
| job request/state 계약 | `tools/subtitle_learning_trainer/jobs.py` | **워커 인터페이스**. `worker` 필드만 추가 |
| prepare/train/verify/package | `pipeline.py`, `cli.py`, `catalog.py` | 워커 본체. 재작성 금지 |
| 데이터셋 manifest | `SubtitleLearningDatasetManifest` | v2로 확장(4.2) |
| 어댑터 계약·아카이브 검증 | `SubtitleLearningLLMAdapterContracts.swift` | 그대로. 크기·경로·해시 규칙 유지 |
| trust receipt·store | `SubtitleLearningArtifactImport/Store.swift` | 그대로. 릴리스 게이트 |
| 런타임 | `SubtitleLearningArtifactProposalRuntime.swift` + `LocalLLMRuntime` | 그대로 |
| 검증기 | `SubtitleLintEngine`(15종: `tooLong`,`tooFast`,`truncatedEnding`,`possibleRecognitionError` 등) | 제안 적용 전 결정적 검증 |
| 내보내기 UI | `SubtitleLearningViewModel.datasetExportData()`, 설정 `Export Dataset` | 자동 적재로 확장 |
| 모델 표 | `AIModelCatalogStore` ≡ `catalog.py` | **단일 소스화**(G1) |

### 13.2 `taption-plan/server/trip-relay`에서 복사해 쓰는 것 (신설 Worker, DB 분리)

| 파일 | 재사용 | 개인화에서 바꿔야 하는 것 |
|---|---|---|
| `src/ai-core.js` | 쿼터 표(`user_ai_quotas`)·`ai_tasks` 선점(조건부 UPDATE + version)·`system_ai_config` 레버·`claim_lease_minutes` | 학습 작업용 `finalier_jobs`로 명칭·필드만 |
| `src/crypto.js` | HKDF→AES-256-GCM `seal/open`, AAD 규칙, DEK 래핑 | **키 출처를 서버 비밀이 아니라 '사용자 위임 봉투'로**(6.3) |
| `src/ai-learning.js` | 동의 플래그·숫자 마스킹(`maskDigits`)·학습 전용 해시·후보→승인 상태기계·야간 배치 패턴 | **서버 복호화 금지**. 봉인 그대로 보관, 승인만 |
| `src/app-store.js` | StoreKit 2 JWS 검증(Apple Root CA G3 지문 핀, 상품 id, App Store Connect 키 불필요) | 상품 id를 FINALiER 것으로 |
| `src/d1kv.js`, `src/http.js`, `src/validate.js` | KV/D1 어댑터, JSON 응답·바디 상한, 검증 헬퍼 | 그대로 |
| `wrangler.toml` | D1 바인딩·R2 공개 버킷·rate limit 3종·D1 80k/일 캡 | D1은 **별도 인스턴스**(`finalier-relay`), R2는 비공개 버킷(어댑터는 서명 URL) |
| `migrations/0004_ai_core.sql` | 표 설계 패턴(주인 키 해시·`usr_` ID·일/월 키) | 신규 마이그레이션으로 |
| — | **없음 → 신규 작성** | **App Attest 검증**(앱·Worker 양쪽 0건), 어댑터 업로드·서명 URL 라우트, 개인화 쿼터 |

### 13.3 경계 원칙

- **코드는 복사해 고정, DB는 분리**(대표 결정 2026-11-29 "전용 Worker 새로" 계승). trip-relay D1에 FINALiER 표를 만들지 않는다.
- 앱에서 중계 호스트를 아는 파일은 **하나**(`ExternalAITransport` 계열)뿐이어야 한다. 개인화 동기화도 같은 파일을 쓴다.
- 로그·분석에 자막 원문·키 금지. 해시·건수·상태만.
- 앱 소스에 외부 AI 호스트 문자열 금지 규칙(`audit_external_ai_subtitle_review_policy.py`)은 그대로 두고, 중계 호스트만 예외 등록한다.

---

## 14. 하지 않는 것 / 승인 받을 것

**하지 않는 것**
- 영상 클라우드 저장, 범용 개인 클라우드 프로젝트 폴더
- 구독 과금
- 카카오 전제 설계(교체 가능한 계산 부품일 뿐)
- 실행 코드·플러그인·Core ML 실행 그래프 배포
- 서버 평문 저장, 서버 주도 복호화

**대표 승인 후에만 (이 문서만으로는 실행하지 않는다)**
1. `finalier-ai-relay` 실제 `wrangler deploy`·secret 입력
2. 카카오 GPU 인스턴스 생성·과금 설정 확인(크레딧 소진 후 자동 과금 차단 포함)
3. AWS/카카오 키 입력과 실제 크레딧 사용
4. 실제 자막 쌍 전송(대표 본인 데이터부터)
5. App Store 심사 제출, 심사 노트 문구 확정

**구현 착수 신호**: 대표님이 "PERS1201A01 착수"라고 하면 0단계(G1 베이스 통일)부터 연다. 그 전까지 이 문서는 설계로만 둔다.

---

## 클로드 코드 중간 회신

### 2026-12-08: 0~1단계 착수 (대표 승인 "0~1단계 착수")

- 계획과 진행: `ios/Reports/PERS1201A01/plan.md`, `result.md`. 단위별 PR로 병합합니다.
- 범위 밖으로 둔 것: 14절 "대표 승인 후에만" 5개 항목, 2단계 이후, 자동 수집 켜기, iPad 온디바이스 학습.
- U1 (0단계, G1 중 이 저장소 몫): 모델 표가 이 저장소 안에서도 세 곳(`subtitle-learning-model-matrix.json`, `tools/subtitle_learning_trainer/catalog.py`, `AIModelCatalogStore.swift`)에 따로 있었습니다. 값은 같았고, 일치를 강제하는 `ios/Scripts/audit_subtitle_learning_model_table.py` 를 추가해 TestFlight 사전 점검에 걸었습니다(게이트 `learning_model_table`).
- **다른 저장소에 필요한 변경 (여기서는 하지 않음)**: `Ai-Subtitle-Studio/core/personalization/text_lora_runner.py` 의 기본 베이스를 `mlx-community/Meta-Llama-3.1-8B-Instruct-4bit` 에서 `mlx-community/Qwen3-1.7B-4bit` @ `3b1b1768f8f8cf8351c712464f906e86c2b8269e` (고메모리 `mlx-community/Qwen3-4B-4bit` @ `4dcb3d101c2a062e5c1d4bb173588c54ea6c4d25`)로 바꾸고, 어댑터 manifest 의 `base_model.id` 를 `qwen3-1.7b-4bit` / `qwen3-4b-4bit`, 런타임 버전을 MLX Swift `0.31.6` / mlx-swift-lm `3.31.4` 로 적어야 iPad 가 받습니다. 그 저장소가 이 표를 직접 읽게 하려면 위 매트릭스 JSON 을 기준으로 삼으면 됩니다.
- KDF: Argon2id 는 Apple 시스템 API 에 없고 새 패키지를 넣지 않으므로 6.2 의 대체안 PBKDF2-HMAC-SHA256 600,000회로 구현합니다. KDF 종류와 파라미터는 봉투에 기록해 나중에 바꿀 수 있게 합니다.

### 2026-12-08: 0~1단계 구현 완료 (PR 45~49)

- U1 모델 표 게이트(PR 45), U2 워커 필드와 U3 맥 도구 노이즈 필터(PR 46), U4 앱 패키지 쌍 스키마 v2와 필터(PR 47), U5 키 금고와 파일 암호화(PR 48), U6 위임 봉투 형식(PR 49). 근거와 남은 것: `ios/Reports/PERS1201A01/result.md`.
- 전부 꺼져 있습니다. 화면, 자동 수집, 전송 코드가 없고 출시 빌드 동작은 그대로입니다.
- 지시서와 다르게 한 것: (1) KDF 는 PBKDF2 (Argon2id 는 시스템 API 에 없음). (2) 복구 키 표기는 Base32 52자 (26자는 16바이트만 담음). (3) 4.3 의 "세션 30분 초과"를 담을 필드가 4.2 표에 없어 `editSessionSeconds` 를 추가. (4) "고유명사만 바뀐 수정" 판정은 태거가 필요해 공용 필터에 넣지 않고, 앱이 쌍을 쓸 때 `rejectReason` 으로 남기면 맥 도구가 그대로 따르게 함 (태거 연결은 수집 단계에서). (5) 위임 봉투의 워커 공개키 봉인은 HPKE (X25519, HKDF-SHA256, ChaCha20-Poly1305). 워커를 만들 때 같은 묶음을 써야 합니다.
- 다른 저장소 몫은 위 2026-12-08 첫 회신의 `Ai-Subtitle-Studio` 기본 베이스 교체 하나입니다.
