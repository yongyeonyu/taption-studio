---
id: 20261208-2139-cohere-transcribe-2-finalier-stt
created_at: 2026-12-08T21:39:00+09:00
status: done
finished_at: 2026-12-10T20:45+09:00
commit: 1f8f1e3ca
title: FINALiER 온디바이스 STT 후보 — Cohere Transcribe 2.0 / Nano CoreML 대조 (워드 타임스탬프 미export가 결정적)
from: 비야
request_id: CTR1208A03
basis: 대표 지시(2026-12-08) 「Taption down. Bokki plan. Finalier」 세 브릿지 등록 — 저장소 `main`(e71a6e1) 실측 + FluidAudio·Cohere 공식 문서 2026-12-08 확인
---

# CTR1208A03 — FINALiER에 Cohere Transcribe 2.0을 넣을 값이 있는가

> 대표 지시(2026-12-08): `"Taption down. Bokki plan. Finalier"` — Cohere Transcribe 2.0(2B) / 2.0 Nano(450M)를 세 브릿지에 모두 올려. 이 문서는 **FINALiER(`yongyeonyu/taption-studio`) 몫**입니다.

> **결론 먼저**: 이 저장소의 자막 목표(단어 타임스탬프로 컷·대화 구간 정밀도 향상)에는 **지금 Cohere로 바꿀 값이 없습니다.** CoreML 변환본(`FluidInference/cohere-transcribe-2.0-coreml`)은 **워드 타임스탬프를 아직 export하지 않았습니다**(FluidAudio 문서 2026-12-08 명시). 2.0(2B)은 FP16 3.7GB·RSS 4.2GB로 iPad에서 위험하고, Nano는 한국어 CER이 Whisper large-v3보다 나쁩니다. **교체가 아니라 "워드 타임스탬프가 export된 뒤 재검토할 후보"로 남기는 것이 맞습니다.** 아래 §5에 그때 다시 볼 조건을 적었습니다.

---

## 1. 지금 이 저장소의 자막 경로 (실측, 2026-12-08 `main` e71a6e1)

| 항목 | 실측 상태 | 근거 |
| --- | --- | --- |
| 인식 엔진 | **WhisperKit** (Argmax `argmax-oss-swift` **exact 1.0.0**) | `ios/Packages/TaptionSpeechRuntimeKit/Package.swift`, `ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift` |
| 단어 타임스탬프 | **구현됨**(`supportsWordTimestamps()` 게이트, `wordTimestamps`·`wordBoundaryProvenance` 기록) | 동일 디렉터리 |
| 모델 | `openai_whisper-large-v3-v20240930_turbo_632MB` (CoreML) | `WhisperRecognitionModelCatalogStore.swift` |
| 화자 분리 | FluidAudio CoreML pyannote community-1 + 내장 `acousticWindowClusterV2` | `FluidAudioSpeakerDiarizer.swift`, `SpeakerDiarizationEngineCatalog.swift` |
| FluidAudio 핀 | **exactVersion 0.15.5** | `ios/taption.xcodeproj/project.pbxproj` |
| 그 밖 의존 | mlx-swift-lm 3.31.4, swift-transformers 1.3.0 | `TaptionSpeechRuntimeKit/Package.swift` |
| 배포 타깃 | **iOS/iPadOS 18.0** | `project.pbxproj` |
| 이미 내려진 판정 | `WhisperX + CTC alignment` **출하 제외**, TorchAudio CTC 정렬은 **연구용만**, WhisperKit attention 정렬이 활성 기준선 | `.agents/skills/taption-speech-ai/references/vad-word-boundary-candidate-matrix.md` |
| 진행 중 | 클라우드 고정밀 자막 모드 설계(`FNL1207A01`, Azure Speech + Azure OpenAI) — 대표 결정 대기 | `workbuddy-bridge/inbox/2026-12-07-finalier-cloud-subtitle-spec.md` |

→ **바꿀 자리는 WhisperKit 인식 런타임 한 곳**이고, 그 런타임이 내는 것은 텍스트 + 단어 시각입니다. 컷 정밀도는 이 단어 시각에 직결됩니다.

---

## 2. Cohere Transcribe 2.0 / Nano 스펙 (2026-12-08 확인)

| 항목 | Transcribe 2.0 | 2.0 Nano |
| --- | --- | --- |
| 라이선스 | Apache 2.0 | Apache 2.0 |
| 파라미터 | 2,147,302,279 (2B) | 456,018,823 (450M) |
| 원본 가중치 | 4.29GB (safetensors) | 912MB |
| 구조 | FastConformer 인코더 48층 폭1280 + GQA 디코더 8층 | 인코더 24층 폭768 + 디코더 4층 |
| 언어 | 14개(한국어 포함), 자동 감지 | 동일 |
| 단어 타임스탬프 | 10ms, 모델 자체 head | 동일 |
| 전사 모드 | verbatim / clean | 동일 |
| **CoreML 변환본** | `FluidInference/cohere-transcribe-2.0-coreml` — **FP16 전용**: 인코더 3.7GB + 디코더 289MB, iOS 17+ | `FluidInference/cohere-transcribe-2.0-nano-coreml` — INT8 인코더 **345MB** + FP16 디코더 **160MB**(iOS 18+), `f16/` 인코더 685MB |
| **CoreML 단어 타임스탬프** | **미export** | **미export** |
| 속도(M5 Pro ANE) | 35초 창 ~1.3초, 23.7초 클립 1.70초(14×), 147초 영어 6.6초(22×) | 35초 창 70~95ms, 23.7초 0.37~0.48초(49~64×), 147초 영어 1.7~2.3초(63~85×) |
| 실행 메모리(릴리스 CLI) | **RSS 4.2GB** | **RSS 80MB** |
| 한국어(FLEURS CER) | 3.05% | 5.54% |
| 강점 지표 | FA-Bench 정렬 F1 71.0·Nyra 83.1(둘 다 1위), 무음 환각 0.00% | 71.4·83.4, 0.61% |
| 제약 | 커스텀 어휘·키워드 프롬프트 없음, 화자 분리 없음, 35초 창·5초 겹침 | 동일 |
| 공개 벤치 | Open ASR LB 영어 4.39%, FLEURS 2.99% | 5.22% / 4.51% |

- 출처: <https://huggingface.co/CohereLabs/cohere-transcribe-2.0>, <https://github.com/FluidInference/FluidAudio/blob/main/Documentation/ASR/Cohere.md>, <https://huggingface.co/FluidInference/cohere-transcribe-2.0-coreml>, <https://huggingface.co/FluidInference/cohere-transcribe-2.0-nano-coreml>
- FluidAudio가 Cohere를 지원하는 릴리스는 **v0.18.6**(2026-12-08). 이 저장소 핀은 **0.15.5**이므로, 붙이려면 **정확 버전 3단계 상향**이 필요합니다.

---

## 3. 목표별 판정 — 무엇이 되고 무엇이 안 되는가

| 이 앱의 목표 | Cohere CoreML로 가능한가 | 판정 |
| --- | --- | --- |
| **단어 타임스탬프로 컷 경계·무음 컷 정밀도 향상** | **불가.** CoreML export에 정렬 head가 없음(문서 명시) | 지금은 **이득 0** |
| 대화 구간(발화 구간) 검출 정확도 | 텍스트 정확도는 오르지만 구간 시각은 WhisperKit/VAD가 계속 담당 → 하이브리드는 복잡도만 증가 | 보류 |
| 자막 텍스트 정확도(고유명사·오인) | Nano는 한국어 CER 5.54%로 **현행 large-v3(2.69%)보다 나쁨**. 2.0은 3.05%로 근접하나 **FP16 3.7GB** | 이득 작고 비용 큼 |
| 무음 구간 환각 제거 | **가능**(HushBench 0.00%). 다만 현행 VAD·`SubtitleTimingRefinementPipeline`이 이미 상당 부분 처리 | 부분 이득 |
| 다국어 받아쓰기(영·일·중 등 자막) | 영어·원거리·롱폼에서 강함. 단어 시각 미export라 자막엔 반쪽 | 후보 |
| 화자 분리 | Cohere에 없음. 기존 FluidAudio 경로 유지 필요 | 변화 없음 |

**핵심**: 이 앱은 "단어 시각이 곧 제품"입니다. 시각을 못 내는 교체는 목적을 달성하지 못합니다.

---

## 4. 붙인다면 생기는 비용·위험

1. **FluidAudio 0.15.5 → 0.18.6 정확 버전 상향.** 화자 분리·모델 수명주기 코드가 같은 패키지에 있어 **회귀 위험**이 있습니다(0.15.5는 화자 분리 산출물 매니페스트·실루엣 게이트와 함께 핀된 버전). `Package.resolved` 직접 수정은 금지 규칙.
2. **모델 용량**: 2.0 = 3.7GB+289MB, Nano = 345MB+160MB(온디맨드). 현행 Whisper turbo CoreML이 632MB인 것과 비교하면 2.0은 **6배**입니다. 앱 심사·다운로드 UX·저장공간 프리플라이트를 다시 설계해야 합니다.
3. **메모리**: 2.0 릴리스 CLI RSS 4.2GB. iPad에서 다른 편집 작업과 동시에 돌리기 어렵습니다. Nano는 80MB로 문제 없음.
4. **35초 창·5초 겹침 스티칭**: 자막 줄이 창 경계에서 끊기는지 별도 검증 필요. 현행 WhisperKit progressive 배치와 세그먼트 경계 규칙이 다릅니다.
5. **anti-loop 필터 없음**(2.0·Nano 모두 greedy 그대로). 03-2026에는 repetition penalty 1.1·no-repeat 3-gram이 있었는데 2.0 export에는 없습니다. 긴 회의에서 반복 루프 위험이 있어 `cappedWindows`·반복 검사를 따로 봐야 합니다.
6. **베타 API**: FluidAudio의 Cohere 지원은 Beta 표기. 파일명·API가 바뀔 수 있어 핀 관리가 필요합니다.
7. **이미 있는 MLX 경로로의 지름길은 없음**: 앱에 `mlx-swift-lm`이 있지만, Cohere ASR의 **Swift/MLX 구현체는 공개돼 있지 않습니다**(mlx-audio는 파이썬). 직접 포팅은 이번 검토 범위 밖입니다.

---

## 5. 다시 볼 조건 (이게 충족되면 그때 재검토)

1. FluidAudio CoreML export에 **워드 타임스탬프 head가 포함**되고, `TranscriptionResult`에 단어 시각이 실린다.
2. **Nano 기준 한국어 CER이 현행 WhisperKit large-v3-turbo 실측치 이하**로 나온다(우리 클립 기준).
3. 2.0을 쓰려면 **INT8 또는 1GB 이하 양자화**가 가능해진다(현재는 FP16 3.7GB만 동작).
4. 위 셋 중 하나라도 충족하면: 같은 클립 10편으로 아래를 재고 표로 보고한다.
   - 지표: CER(한국어), 고유명사 recall(차종·브랜드), 단어 경계 p50/p95 오차(현행 확정 타임코드 대비), `cappedWindows`, 반복 루프 건수, 처리 시간, 피크 RSS, 자막 줄 수 차이
   - 절차: 실기기 iPad, 온디맨드 다운로드 경로로만 모델 반입, 결과는 문서로만 보고(코드 커밋은 대표 결정 뒤)

---

## 6. 하지 말 것

- `AGENTS.md` 규칙 그대로: **요청 없는 패키지·모델·번들 추가 금지**, `SourcePackages`·`Package.resolved` 직접 수정 금지.
- **기각된 경로의 조용한 복원 금지**(`$taption-speech-ai` 규칙). WhisperX·CTC 정렬은 이미 "출하 제외" 판정.
- **텍스트를 바꾸는 후보는 탈락** — 기존 판정(단어 타임스탬프 비교는 동일 디코딩 텍스트에서만). Cohere는 텍스트 자체가 다른 엔진이라, 비교하려면 "엔진 교체"로 다뤄야 하고 A/B 규칙을 새로 정해야 합니다.
- 공개·업로드·App Store Connect 변경 금지. 유료 API 호출 금지(클라우드 모드는 `FNL1207A01` 결정 대기).
- 분석 중 런타임 모델 다운로드 금지 — 용량·라이선스는 저장소 핀과 HF 카드로 확인.

---

## 7. 대표 결정 대기 (객관식)

1. **지금 조치**: (A) 후보 기록만 남기고 현행 WhisperKit 유지 **(권고)** (B) Nano를 "두 번째 인식 엔진"으로 실험 구현(텍스트 정확도용, 단어 시각은 WhisperKit 유지) (C) FluidAudio 0.18.6 업그레이드까지 진행
2. **(B)·(C)라면 범위**: (A) 한국어 클립 10편 측정만 (B) 다국어(영·일) 포함 (C) 온디바이스 자막 전체 교체 검토
3. **유료 경로와의 순서**: (A) 클라우드 고정밀 모드(`FNL1207A01`) 결정을 먼저 (B) 온디바이스 엔진 교체를 먼저 (C) 둘 다 보류

기본 권고: **1-(A)**. 워드 타임스탬프가 export되지 않은 상태에서 3.7GB·패키지 상향·베타 API를 감수할 근거가 없습니다. 클라우드 모드 결정이 먼저 서면 그때 온디바이스 쪽은 "무료 기본값"으로 남기는 선에서 다시 비교하면 됩니다.

---

## 8. 참고 링크

- 모델: <https://huggingface.co/CohereLabs/cohere-transcribe-2.0> · <https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano>
- CoreML: <https://huggingface.co/FluidInference/cohere-transcribe-2.0-coreml> · <https://huggingface.co/FluidInference/cohere-transcribe-2.0-nano-coreml>
- FluidAudio: <https://github.com/FluidInference/FluidAudio/blob/main/Documentation/ASR/Cohere.md> · <https://github.com/FluidInference/FluidAudio/releases/tag/v0.18.6>
- 공식 문서·리더보드: <https://docs.cohere.com/docs/transcribe> · <https://www.olewave.com/en/leaderboard/fa-bench> · <https://github.com/nyrahealth/nyra_speech_timing_benchmark>

## 클로드 코드 회신

처리일: 2026-12-08 ~ 2026-12-10. 요청 ID `CTR1208A03`, PR 52(병합 커밋 `1f8f1e3ca`). 상세 기록은 `ios/Reports/CTR1208A03/result.md`, 측정표는 같은 폴더의 `measurement.md`입니다.

### 대표님 결정 (지시서 권고와 다르게 정하신 부분 포함)

- 2026-12-08: 권고(1-A, 기록만)가 아니라 **Nano와 2.0을 모두 선택형 엔진으로 구현**. 기본 엔진은 WhisperKit 그대로, 자막 시각은 음성 구간 기준이며 그 한계를 고르는 화면에 적을 것.
- 2026-12-08: 실제 모델 측정은 Nano와 2.0을 함께, 평가 세트(FLEURS 한·영·일)와 비교용 WhisperKit 기본 모델을 맥에 받아 진행.
- 2026-12-09: iPad가 없어 시뮬레이터로 확인. 기본 엔진 모델도 시뮬레이터에 받아 끝까지 확인.
- 2026-12-09: Cohere 선택 항목은 **음성인식 설정으로 옮겨 출시 빌드에 공개**. 설정의 AI 탭은 계속 닫음.

### 한 일

1. **FluidAudio 0.15.5 → 0.18.6**, `Diarizer` 트레이트만 사용(GPL 계열 TTS 데이터가 앱에 들어가지 않음을 확인). 화자 분리 결과는 같은 클립에서 이전 버전과 같은 행 배정.
2. **Cohere Transcribe를 선택형 기기 내 엔진(베타)으로 추가.** 모델 파일은 고정 리비전·파일별 SHA-256로 받아 검증하고, 2.0은 메모리 12GB 이상 기기에서만 고를 수 있습니다. 실패하면 기본 엔진으로 되돌아갑니다. WhisperX·CTC 정렬은 복원하지 않았습니다.
3. **실제 모델 측정(맥)** 과 그 과정에서 찾은 결함 1건 수정: 35초 창 이음매에서 문장이 끊길 때 마침표가 잘못 남던 문제.
4. **노출 위치 이동**: 자동 자막 메뉴 "자동 자막" 탭의 음성 인식 모델 목록 아래. 출시 빌드에서 보입니다.
5. **결함 1건 추가 수정**: 기본 엔진 모델이 없으면 Cohere를 골라도 자동 자막이 시작되지 않던 문제. Cohere로 예약된 실행은 기본 모델 없이 시작합니다.

### 측정 요약 (맥, FLEURS dev 언어별 50문장, 낮을수록 좋음)

| | Nano | 2.0 | WhisperKit turbo(엔진 단독) |
|---|---|---|---|
| 한국어 CER | 6.68% | 5.86% | 7.42% |
| 영어 WER | 4.65% | 3.70% | 5.79% |
| 일본어 CER | 3.00% | 1.72% | 9.99% |
| 최대 메모리 | 0.59GB | 4.28GB | 0.30GB |

- Nano 속도는 실시간의 약 0.024배. 2.0은 측정 당시 맥 메모리가 부족해 속도 수치가 불리하게 나왔습니다.
- 한계: 맥 측정이지 iPad가 아닙니다. WhisperKit 열은 앱의 전체 파이프라인이 아니라 엔진 단독입니다. FLEURS는 낭독 음성입니다.

### 테스트 결과

- Cohere 단위 스위트 31건 통과(이음매 수정과 실행 게이트는 수정 전 실패를 확인).
- iPad 시뮬레이터 UI 테스트: 섹션 표시, Nano 다운로드·취소·검증·선택(529,794,507바이트로 고정값 일치), 한국어 자동 자막 1회(26구간, 재시도 0, 자막 29줄, 메모리 경고 없음), 기본 엔진 복귀 이벤트, 삭제 모두 통과.
- 전체 단위 테스트(최신 main 병합본): Swift Testing 8,809건 중 1건 실패, XCTest 673건 실패 0(27건 건너뜀). 실패 1건은 이 맥에 없는 시스템 글꼴 파일을 픽스처로 쓰는 글꼴 테스트로, 이번 작업이 건드린 파일이 아닙니다.

### 남은 게이트 (실기기, 시뮬레이터로 닫지 않음)

- iPad에서 Nano 속도·최대 메모리·발열, 기기 저장 공간과 실제 네트워크에서의 다운로드·취소·삭제.
- 실제 촬영 영상(배경음, 여러 화자, 긴 연속 발화)으로 자동 자막 1회와 기본 엔진 복귀.
- 8GB와 12GB 이상 iPad에서 2.0 행 표시.
- 0.15.5 화자 모델이 설치된 앱을 업그레이드했을 때의 동작.
- Release 빌드와 메인 스택(기기 1MB) 게이트. 업로드 전에 확인합니다.
- 기기 밖 항목: 앱의 전체 Whisper 파이프라인과 같은 클립 비교, 35초 이음매를 넘는 문장이 두 줄로 나뉘는 한계, Cohere 실패 시 기본 모델이 없으면 복귀 실행이 사유만 표시하고 다운로드를 권하지 않는 점, 도움말 문장, App Store 설명·심사 노트(대표님 몫).

### 하지 않은 것

TestFlight 업로드, App Store Connect 변경, 유료 API 호출, 실기기 사용은 하지 않았습니다.

### 커밋

`c981068e8`(FluidAudio 0.18.6), `0fae6a780`(선택형 엔진), `1b8fc2230`(측정, 이음매 수정), `1d43fae18`(시뮬레이터 확인, UI 테스트), `93b714c05`(노출 위치 이동), `03a9359fd`(기본 모델 없이 시작, 기록).
