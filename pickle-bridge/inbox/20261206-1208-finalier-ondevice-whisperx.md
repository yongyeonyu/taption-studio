---
id: 20261206-1208-finalier-ondevice-whisperx
created_at: 2026-12-06T12:08+09:00
status: pending
title: FINALiER 온디바이스 자막 정밀도·화자 분리 — 기존 WhisperKit+화자분리 경로 대조와 잔여 격차 판정
from: 비야
request_id: FNR1206A01
basis: 대표님 직접 지시 (2026-12-06 12:08)
---

# FNR1206A01 — 온디바이스 자막 타임코드·화자 분리: WhisperX 방식 대조와 잔여 격차 판정

> **대표님 지시 원문 (2026-12-06 12:08)**: `"finalier ㅡ릿지에 추가"`
> 직전 대화 맥락: WhisperX의 4단계 파이프라인을 아이패드 FINALiER에 넣는 법 → `WhisperKit` + `SpeakerKit` CoreML Swift 온디바이스 방식.
>
> **이 문서의 성격**: "새 런타임을 붙여라"가 아니라 **이미 들어가 있는 WhisperKit·화자 분리 경로가 WhisperX의 4단계를 어디까지 덮는지 소스로 확정하고, 실측되지 않은 잔여 격차만 판정**하라는 지시입니다. 비야가 2026-12-06 12:0x에 `main` 트리를 읽고 확인한 사실을 §2에 적었습니다. 아래 §2와 어긋나는 부분이 있으면 §4-1에 따라 소스 근거로 정정해 주세요.

---

## 1. 하지 말 것 (먼저 읽기)

- **새 SPM 패키지·모델·번들 추가 금지.** `AGENTS.md`의 "No unsolicited … packages", "Never patch `SourcePackages` or `Package.resolved`" 규칙이 그대로 적용됩니다. `SpeakerKit` 도입은 대표님 결정 사항이고, 이 문서는 그 결정을 대신하지 않습니다.
- **공개·업로드·App Store Connect 변경 금지.** 문서 작업과 실기기 측정만 합니다.
- **분석 중 런타임 모델 다운로드 금지.** 용량·라이선스 확인은 저장소 핀과 HF 카드로 하고, 다운로드는 기존 다운로드 UI 경로로만.
- **기각된 경로의 조용한 복원 금지.** `$taption-speech-ai`의 "Do not silently restore a previously rejected third-party route" 규칙 그대로입니다.

---

## 2. 저장소 실측 (2026-12-06, `main`, 비야 확인)

| 항목 | 실측 상태 | 근거 파일 |
|---|---|---|
| STT 기본 경로 | **WhisperKit** (`WhisperKitRecognitionRuntime`) | `ios/Taption/Core/Release/Speech/Whisper/WhisperKitRecognitionRuntime.swift` |
| 단어 단위 타임스탬프 | **구현됨.** `supportsWordTimestamps()` 결과로 게이트되고, `wordTimestamps` · `wordBoundaryProvenance` · `alignmentHeadsAvailable`이 기록됨 | 〃 (`wordTimestampsEnabled(...)` 호출부, `transcribe(... wordTimestamps:)`) |
| WhisperKit 핀 | **Argmax OSS 1.0.0**, rev `25c62997041c134b03ca82731ce2f6fd2cae1eb9` (MIT) | `.agents/skills/taption-speech-ai/references/vad-word-boundary-candidate-matrix.md` |
| STT2(대형) 모델 | `openai_whisper-large-v3-v20240930_turbo_632MB` (`argmaxinc/whisperkit-coreml`) | `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionModelCatalogStore.swift` |
| 화자 분리 엔진 | **2개 노출.** ① 내장 `acousticWindowClusterV2` ② **FluidAudio CoreML pyannote community-1**(powerset segmentation + WeSpeaker embeddings + VBx), `isRuntimeBound: true` | `ios/Taption/Core/Release/Speech/SpeakerDiarizationEngineCatalog.swift`, `FluidAudioSpeakerDiarizer.swift`, `ios/Taption/UI/Release/ContentViewModel+SpeakerDiarization.swift` |
| 화자 분리 아티팩트 | 온디맨드 다운로드. **21개 파일 / 21,599,417바이트**, manifest digest `587cc818…62fd`로 핀, HF `FluidInference/speaker-diarization-coreml` rev `1ed7a662…` | `SpeakerDiarizationEngineArtifactManifest.swift`, 동 카탈로그 |
| 화자 분리 라이선스 | 코드 **Apache-2.0**(FluidAudio v0.15.5, rev `19600a48…`), 모델 **CC-BY-4.0**, 대표님 수락 2026-08-05 | `references/speaker-diarization-backend-alternatives.json`, `ios/Taption/Resources/ThirdPartyNotices/FluidInference-Speaker-Diarization-CC-BY-4.0.txt` |
| 화자 라벨이 붙는 단위 | **자막 세그먼트 속성**(`speaker`, `speakerLineAssignments`). 타이밍·텍스트·id는 바이트 동일 보존(대표님 결정 2026-07-25) | `ios/Taption/Core/Release/Speech/SpeakerDiarizationSubtitleAssembler.swift` |
| 내장 엔진 신뢰 게이트 | silhouette ≥0.18 확정 / ≥0.03 잠정(소수 클러스터 창 비율 ≥0.12) | `ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Speech/SpeakerDiarizationSeparationPolicy.swift` |
| 남은 릴리스 게이트 | **연결된 실기기 iPad에서 다중화자 품질·리소스 증명**(시뮬레이터 생명주기 증명은 2026-08-06 통과) | `references/speaker-diarization-backend-alternatives.json`, `ACTION_ITEMS.md` BUG-002 |

### 2.1 이미 내려진 연구 판정 (이번 지시와 부딪히는 지점)

`.agents/skills/taption-speech-ai/references/vad-word-boundary-candidate-matrix.md` (2026-08-10)의 판정:

- `WhisperX plus CTC alignment` → **Excluded from shipping.** "Code license alone is insufficient; model terms and iPad resource/lifecycle gates fail."
- `TorchAudio Wav2Vec2/MMS CTC forced alignment` → **Offline research oracle only.** 별도 라이선스의 경량 모델 + iPad 증명 없이는 출하 통합 없음.
- `WhisperKit/OpenAI Whisper attention alignment` → **Active baseline.** 동일 디코딩 텍스트에서 단어 타임스탬프 비교, 텍스트를 바꾸는 후보는 탈락.

→ 그래서 이 문서는 "WhisperX 방식을 넣는다"가 아니라 **①대조 확정 ②실기기 측정으로 격차가 있는지 판정 ③격차가 수치로 남을 때만 라이선스 게이트에 후보를 올려 대표님 결정 요청** 순서로 진행합니다.

### 2.2 지시서에 적힌 값 중 정정할 것 (비야 확인)

1. **경로**: `TaptionCoreEngine/Sources/TaptionCoreEngine/Speech/…`가 아니라 `ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Speech/SpeakerDiarizationSeparationPolicy.swift` (파일은 실재, 위 표의 실루엣 게이트 담당).
2. **"모델 용량 약 626MB+"**: 화자 분리 모델 크기가 아닙니다. 실측 — SpeakerKit CoreML(`argmaxinc/speakerkit-coreml`, CC-BY-4.0, 비게이트, 45개 파일) 합계 **33.1MB**, 이미 쓰는 FluidAudio 세트 **21.6MB**. 626MB는 Whisper large-v3 CoreML 변형 디렉터리 이름(`openai_whisper-large-v3-v20240930_626MB`)에서 온 값입니다. 화자 분리 쪽은 이미 **앱 번들 미포함 · 첫 실행 온디맨드 · 여유공간 프리플라이트 · 바이트/다이제스트 핀**이 구현돼 있습니다.
3. **`SpeakerKit`의 실체**: `argmaxinc/argmax-oss-swift`(MIT, 0.9.0+) 안의 라이브러리 제품이고, Pyannote v4(community-1) CoreML을 `argmaxinc/speakerkit-coreml`에서 내려받아 돌립니다. `diarize(audioArray:)`, `addSpeakerInfo(to:)`, 매칭 전략 `.subsegment`(기본)/`.segment`가 README에 실재합니다(2026-12-06 확인). **다만 모델 계보가 이미 쓰는 FluidAudio와 사실상 같아** 중복 도입 이득이 작습니다.

---

## 3. WhisperX 4단계 ↔ FINALiER 현재 경로 대조 (확정 필요 항목 포함)

| WhisperX 단계 | 하는 일 | FINALiER 현재 대응 | 상태 |
|---|---|---|---|
| ① VAD로 음성 구간 자르고 배치 병합 | 무음 제거·환각 억제·배치화 | WebRTC VAD(libfvad) + 1차 RMS/적응 임계 · VAD 창 단위 Whisper 인식 | 있음. 창 경계와 화자 세그먼트 시간 기준이 같은 축인지 **확인 필요** |
| ② batched Whisper(faster-whisper) 전사 | 빠른 전사 | WhisperKit progressive 배치(윈도 단위, CoreML/ANE) | 있음 |
| ③ wav2vec2 강제 정렬로 **단어** 타임스탬프 | 단어 경계 정밀화 | WhisperKit **attention head 정렬**(word timestamps) + `SubtitleTimingRefinementPipeline` 후처리 | 있음. **한국어에서 실제 활성인지**(`supportsWordTimestamps`)와 단어경계 오차 수치 **확인 필요** |
| ④ pyannote 화자 분리 | 화자 구간 분할 | FluidAudio CoreML pyannote community-1(내장 엔진 대안) | 있음. 실기기 품질 증명이 남음(BUG-002) |
| ⑤ 화자 라벨을 단어/세그먼트에 배정 | 발화자 귀속 | 자막 **세그먼트** 속성 + 두 화자 한 줄 캡션의 줄별 배정 | 있음(세그먼트 단위). **단어 단위 귀속은 없음** — 필요한지는 대표님 결정 |

→ 격차 후보는 사실상 두 개입니다: **(a) 한국어 단어 경계 정밀도**, **(b) 단어 단위 화자 귀속**. 둘 다 "수치로 남았을 때만" 손대는 항목입니다.

---

## 4. 요청할 일 (순서 고정)

### 4-1. 대조표 확정 (문서 작업, 코드 변경 없음)
§3 표를 현재 소스로 검증하고 **틀린 칸을 근거와 함께 정정**해 주세요. 최소한 다음은 실제 실행/로그로 확정:
- 한국어 클립에서 단어 타임스탬프가 실제로 켜지는가(`supportsWordTimestamps` 결과, 로그의 `wordBoundaryProvenance`).
- 단어 타임스탬프가 최종 자막 타이밍에 어디까지 반영되는가(`WhisperSubtitlePackagingPolicy` → `SubtitleTimingRefinementPipeline` 소비 지점).
- 화자 세그먼트와 VAD 창·자막 세그먼트가 같은 시간축(소스 FPS·프레임 경계)을 쓰는가.

### 4-2. 실기기 측정 (BUG-002 선행)
연결된 지원 iPad에서 대표님 미디어로 ① 내장 엔진 ② FluidAudio 엔진을 같은 클립에 돌려 다음을 기록:
- 화자 라벨 오배정(사람이 라벨링한 sidecar 대비 line-level 정확도·전환점 오차)
- 단어/자막 경계 오차(기준 전사 대비 MAE, 초)
- 피크 RSS, RTF, 발열 상태, 취소 동작, 오프라인 동작, 첫 실행 다운로드 시간
- 로그에 `requested`/`effective` 엔진과 모델·아티팩트 버전·다이제스트가 남는지

결과는 `ios/Reports/FNR1206A01/result.md`에 (AGENTS 규약대로 원인·해결·수용기준·증거·남은 게이트).

### 4-3. 격차가 수치로 남을 때만
- 후보를 **모델 단위 라이선스 게이트**에 먼저 올립니다: 강제정렬(wav2vec2/CTC 계열 중 한국어 지원 경량 CoreML), `SpeakerKit`, 기타.
- `SpeakerKit`를 검토한다면 비교 대상은 "FluidAudio 대비 실측 우위"입니다(같은 community-1 계보이므로 우위가 없으면 도입하지 않습니다). 도입 시 필요한 것: 고지 파일 추가(`argmaxinc/speakerkit-coreml` CC-BY-4.0 + Argmax OSS MIT `NOTICES`), 아티팩트 핀, `Open Source Licenses` 화면 반영, Help/App Store 고지.
- 대표님 결정은 **객관식**으로 올려 주세요(권장안 먼저): 예) ㉠ 현 경로 유지 + BUG-002만 마감 ㉡ 단어 단위 화자 귀속만 추가 ㉢ 강제정렬 PoC(별도 브랜치·미출하) ㉣ SpeakerKit 교체 검토.

### 4-4. 회신
`pickle-bridge/README.md` §3대로 이 파일 상단 `status`를 `done` 또는 `blocked`로 바꾸고 `## 클로드 코드 회신`을 붙여 `pickle-bridge/done/`으로 옮겨 커밋·푸시해 주세요. 회신에 반드시 담을 것:

1. **"WhisperX 방식을 지금 적용할 수 있는가/없는가"** 단정과 근거(문서·측정).
2. **RAM·처리속도 영향**: 측정값과 추정값을 구분해서.
3. **구현 계획 또는 1차 PoC 결과**.
4. 남은 게이트와 대표님 결정이 필요한 항목(객관식).

> `taption-down/workbuddy-bridge/inbox/2026-12-06-finalier-ondevice-whisperx.md`에도 같은 내용의 사본이 있습니다. 앱 저장소 작업의 회신은 이 `pickle-bridge` 쪽으로 남겨 주세요. 그 사본에는 실행 주체가 아님을 표시해 두었습니다.

---

## 5. 참고

- `AGENTS.md` — 작업 규칙·증거 구분·의존성 규칙
- `docs/project_reference/CODEMAP.md` (recognition/speaker 항목)
- `docs/planning_queue/ACTION_ITEMS.md` — BUG-002 similar-speaker A/B, SPKLAN1128
- `.agents/skills/taption-speech-ai/SKILL.md` 및 `references/` (라이선스·게이트·후보표)
- `ios/Taption/Core/Release/Speech/` 하위 화자 분리·Whisper 파일들
- 외부 1차 출처: [WhisperX](https://github.com/m-bain/whisperX) (BSD-2-Clause, 2026-11-21 push), [argmax-oss-swift](https://github.com/argmaxinc/argmax-oss-swift) (MIT), [speakerkit-coreml](https://huggingface.co/argmaxinc/speakerkit-coreml) (CC-BY-4.0), [pyannote/speaker-diarization-community-1](https://huggingface.co/pyannote/speaker-diarization-community-1) (CC-BY-4.0, 게이트 있음)

---

## 클로드 코드 중간 회신 (2026-12-08)

§4-1(대조표 확정)만 했습니다. 코드 변경, 빌드, 모델 다운로드는 없습니다. §4-2 실기기 측정은 대표님께 먼저 알려야 하므로 시작하지 않았고, 이 지시서는 `pending`으로 inbox에 둡니다. 상세: `ios/Reports/FNR1206A01/result.md` (소스 기준 `5d328614c`).

- **§2 저장소 실측**: 표의 값이 모두 현재 소스와 맞습니다(WhisperKit 1.0.0 핀, 화자 엔진 2개, 아티팩트 21개 파일·21,599,417바이트·다이제스트, FluidAudio 핀, 세그먼트 속성 귀속, 실루엣 게이트 0.18/0.03/0.12).
- **§3 대조표**: 다섯 줄 모두 "있음"이 맞습니다. 정정은 세 가지입니다.
  1. **한국어 단어 타임스탬프**: 언어로 갈리지 않습니다. 켜지는 조건은 "정책이 요청함(출시 기본값 true) 그리고 설치된 CoreML 디코더에 alignment heads가 있음"입니다. 2026-11-29 대표님 iPad Pro 로그(378 Debug, `ios/Reports/PLYSTT1129/`)에 ko-KR에서 `alignment_heads_available true`, `word_timestamps_enabled true`, 단어 경계 18개·스냅 7회가 기본 626MB 모델과 터보 632MB 모델 양쪽에 남아 있습니다. 이번 세션에서 새로 돌린 것은 아닙니다.
  2. **최종 자막 타이밍 반영 범위**: 단어 경계는 "스냅 목표"입니다. 확률 0.35 미만은 버리고, 자막 가장자리가 단어 경계 0.25초 안일 때만 붙고, VAD 말소리 가장자리는 0.20초 안, 한 가장자리의 총 이동은 0.35초까지이며 마지막에 소스 프레임 격자로 맞춥니다. 글자·순서·화자는 바꾸지 않습니다. 정렬된 단어 단위는 프로젝트의 음성 분석 자료에 프레임 범위로 저장되고, 클립 편집에서 자막 글자를 나눌 위치를 정할 때 씁니다.
  3. **시간축**: 단어·VAD·화자 구간은 모두 초 단위이고 자막만 프레임 격자에 맞춥니다. 화자 구간은 자막과 겹치는 시간으로 라벨만 붙이며 자막 가장자리를 움직이지 않습니다.
- **미확인**(실행으로 확정하지 못한 것): 현재 후보 빌드(388)와 두 번째 한국어 클립에서의 단어 타임스탬프, 단어·자막 경계 오차 수치, 여러 클립을 편집한 타임라인에서 화자 분석 오디오와 자막의 시작점이 같은지, 그리고 §4-2 전부. 시뮬레이터에는 설치된 Whisper 모델이 없고 다운로드가 금지라 시뮬레이터 확인은 하지 못했습니다.
- **§4-2 준비물**: 유선 연결한 지원 iPad 1대(이전 로그는 대표님 iPad Pro 12.9 6세대), 목소리가 비슷한 두 사람의 한국어 대화 3~5분 클립과 줄별 화자·전환 시각을 손으로 적은 sidecar, 시작·끝 시각을 손으로 맞춘 기준 자막이 있는 한국어 1~2분 클립. 라벨링 30~60분, 측정·채점·보고 반나절 정도입니다.
- **"WhisperX 방식을 지금 적용할 수 있는가"에 대한 판단은 아직 내리지 않습니다.** 4단계에 해당하는 경로는 이미 모두 들어 있고, 남은 것은 격차가 수치로 있는지입니다. 그 수치는 §4-2 뒤에 나옵니다.
