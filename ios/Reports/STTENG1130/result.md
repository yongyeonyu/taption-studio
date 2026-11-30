# STTENG1130 — 음성 인식 엔진 선택(자동·Whisper·Deepgram) 구현

- 요청: 대표님 2026-11-30 20:00·20:02·20:04 통화. "휘스퍼 대용으로 붙여", "그냥 메뉴로 추가해서 사용자가 고르게", "파이널리어에 붙이는 걸로 뽑기 AI한테 던져놔".
- 기준 소스: `main` `fd89012` (00.03.73 / 379).
- 이번에 하지 않은 것: 중계 Worker 배포, 시크릿 입력, 실제 Deepgram 호출, 앱 빌드·시뮬레이터 실행, 실측 비교. 아래 "남은 게이트"에 이유와 조건을 적었다.

## 1. 확인한 현재 STT 구조 (추측 없음)

| 항목 | 확인 결과 | 근거 |
|---|---|---|
| 엔진 | 온디바이스 WhisperKit(주 경로) + Apple `SpeechTranscriber`(선택 가능한 대체 모델) | `WhisperKitRecognitionRuntime.swift`, `ContentViewModel+AppleSpeechTranscriberRecognition.swift`, `WhisperRecognitionModelCatalogStore.swift` |
| 모델 다운로드 | 예. 설치·업데이트·삭제·저장량 정리 UI가 있고, 선택은 모델 목록(`STT1`/`STT2` 슬롯)으로 한다 | `ContentViewModel+WhisperMenuModelStorage.swift`, `WhisperRecognitionModelCatalog.swift` |
| 언어 설정 | 프로젝트 언어(`voiceInputLocaleIdentifier`) 또는 자동 감지. 감지 언어는 학습 정책(LoRA/DL) 입력으로도 쓰인다 | `WhisperRecognitionLanguageResolver.swift`, `LearnedSubtitlePolicyResolution` |
| 타임코드 | 16 kHz 모노 PCM으로 뽑은 오디오의 초 단위 시각 → `SpeechAutoCaptionSegmentMapper.refinedSubtitleSegments`가 언어 패키징·프레임 양자화 후 자막 행으로 변환 | `Packages/TaptionSpeechRuntimeKit/.../WhisperRecognitionAudioExtractor.swift`, `AppleSpeechAutoCaptionPlan.swift` |
| 실행 진입 | 수동 시작(`onStartWhisperRecognition`)과 통합 자동 자막 단계(`runCombinedAutoCaptionMenuStage(.autoCaption)`) | `ContentView.swift`, `ContentViewModel+AutoCaptionMenuRun.swift` |
| 결과 반영 | `WhisperRecognitionProgressiveSnapshotPacket` → `applyWhisperProgressiveSnapshotPreparingOffMain` → 편집 가능한 자막 트랙. 엔진을 바꿔도 같은 경로 | `ContentViewModel+WhisperProgressiveRecognition.swift` |
| 서버 경유 | 없음. 앱에 외부 AI 전송 코드·키·SDK 없음(정책 감사 통과) | `audit_external_ai_subtitle_review_policy.py` |
| 기존 정책 | 외부 AI는 앱 소유 중계(`finalier-ai-relay`)만, Deepgram은 프로젝트 동의 + 전송 요약 후 추출 음성만, 자동 업로드 금지, 앱에 키·SDK 없음 | `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`, `ios/Reports/AIASST1128/result.md` |

## 2. 넣은 것

- 설정 → 음성(Speech) 맨 위에 "음성 인식 엔진" 카드: **자동 / Whisper / Deepgram** 세 항목과 각 한 줄 설명. 기존 행(파형 바닥·높이·녹음 품질·형식·마이크 게인)은 순서와 이름 그대로다. AssemblyAI는 어디에도 없다.
- 선택 저장: `EditorInterfaceSettings.SpeechRecognitionEngine`, 기본 `auto`. 기기 저장소(`editor_interface_settings`)에 함께 저장되고, 모르는 값(다른 빌드가 쓴 값)은 `auto`로만 떨어지고 나머지 설정은 유지된다.
- 라우팅: `STTEngineRoutingPolicy`
  - `자동` = Whisper 먼저, 실패하면 Deepgram.
  - `Whisper` 고정 = Whisper 먼저, 실패하면 화면에 알린 뒤 Deepgram.
  - `Deepgram` 고정 = Deepgram 먼저, 실패하면 화면에 알린 뒤 Whisper.
  - 이 빌드에 중계 URL이 없으면 Deepgram은 "사용할 수 없음"으로 표시되고, 고정했다면 그 사실을 알린 뒤 Whisper로 진행한다. 조용히 바꾸지 않는다.
- 실패 알림: `STTEngineNotice` 알림(대화상자) + 진단 로그. 취소는 폴백하지 않는다.
- Deepgram 경로: `ContentViewModel+DeepgramRecognition.swift` — Apple SpeechTranscriber 경로와 같은 구조(추출 → 매핑 → 단일 윈도 패킷 → 발행 → 정본 종료 신호). 업로드 전 **전송 요약 확인**(이 프로젝트의 오디오 길이·크기, 영상 미전송, 중계 미저장)을 받고, 거절하면 보내지 않고 실행을 끝낸다.
- 앱 측 클라이언트: `DeepgramSTTContracts.swift`(요청·응답·파서·문장 묶기), `DeepgramSTTClient.swift`(WAV 변환, 중계 업로드, App Attest 기기 토큰·어서션). 앱에는 호스트 이름이 한 파일(`STTEngineRelayConfiguration`)에만 있고, 빌드 설정 `FINALIER_AI_RELAY_BASE_URL`이 없으면 Deepgram은 unavailable.
- 중계 Worker: `server/finalier-ai-relay/` — `/v1/attest/challenge`, `/v1/attest`, `/v1/stt/transcribe`, `/v1/usage`. 순서: 크기 → 기기 토큰·어서션 → 기기별 일/분 → 월 예산 → Deepgram 호출 → 성공 시에만 과금. 본문·오디오 미저장, 오류 본문 미반환. 시크릿 이름은 기존 규칙대로 `DEEPGRAM_API_KEY`.

## 3. 비교표 (실측 아님 — 실측 불가 사유 포함)

실측을 하려면 (a) Deepgram 키가 중계에 주입되고 Worker가 배포되어 있어야 하고, (b) 앱을 시그널 있는 기기/시뮬레이터에서 빌드해 같은 영상 2편을 돌려야 한다. 이번 세션에는 키도, Xcode도, 실제 호출 권한도 없어 둘 다 못 했다. 아래 표는 **확인된 공개 수치**와 **미실측 항목**을 구분해 둔다.

| 항목 | Whisper(온디바이스) | Deepgram(nova-3, multi) | 상태 |
|---|---|---|---|
| 소요 시간(1분/20분) | — | — | 미실측 |
| 단어 수 | — | — | 미실측 |
| 타임코드 어긋남 | — | — | 미실측(수동 확인 필요) |
| 한국어·영어 혼용 정확도 | — | `language=multi` + `language_hint=ko,en`으로 한 번에 처리(문서 확인) | 정확도 수치는 미실측 |
| 한국어 오류율 | 3.3% | 5.8% | 지시서에 적힌 확인 수치(휘스퍼 우세) |
| 비용 | 추가 비용 없음(온디바이스) | 분당 $0.0043 (1분 ≈ $0.0043, 20분 ≈ $0.086) | 단가 확인, 실제 청구는 미확인 |
| 오프라인 | 가능 | 불가 | 확인 |

설정 메뉴 설명에는 속도·정확도 숫자를 넣지 않았다. 확인되지 않은 수치를 쓰지 말라는 지시에 따라, 검증된 사실(기기/서버, 오프라인 여부, 매 전송 확인 필요, 한·영 혼용 처리)만 적었다.

## 4. 검증한 것

- `python3 ios/Scripts/build_localization.py check` → pass (카탈로그·생성 리소스 일치, 새 변수 31개 포함).
- `python3 ios/Scripts/audit_external_ai_subtitle_review_policy.py --require-pass` → pass (호스트·SDK·키 리터럴 없음, 정책 플래그 유지).
- `python3 ios/Scripts/validate_documentation.py` → OK.
- 새 테스트 3개 파일: `STTEngineRoutingPolicyTests`(라우팅 8), `DeepgramSTTChunkBuilderTests`(파싱·묶기·오류 매핑 6), `EditorInterfaceSettingsSpeechRecognitionEngineTests`(기본값·저장·알 수 없는 값·다른 설정 불변 5). **실행하지 못했다** — 이 환경에 Swift/Xcode가 없다.

## 5. 남은 게이트

1. 앱 빌드·시뮬레이터/실기기 실행과 위 테스트 실행, 설정 화면 스크린샷.
2. 중계 Worker 배포, `DEEPGRAM_API_KEY` 주입, `FINALIER_AI_RELAY_BASE_URL` 빌드 설정 — 대표님 승인 필요.
3. App Attest 검증 모듈(`server/finalier-ai-relay/src/verify.js`)이 fail-closed 상태다. Apple 증명서 체인·nonce·rpIdHash·counter 검증을 완성·리뷰해야 토큰이 발급된다. 이번에 반쪽짜리 검증을 넣어 보호되는 것처럼 보이게 하지 않았다.
4. 실측 비교(1분·20분)와 메뉴 설명의 속도·정확도 문구 채우기.
5. Help 항목 추가(기능이 실제로 출시되는 배치에서).
6. 크레딧 잔액 변화: 호출이 없었으므로 0.
