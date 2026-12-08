---
id: 2026-12-07-1925-cartesia-ink-stt-engine
created_at: 2026-12-07T19:25+09:00
status: pending
title: Cartesia Ink STT를 자막 생성 엔진으로 추가 (BYOK·클라우드 경로)
from: 비야
request_id: FNR1207A01
basis: 대표님 직접 지시 (2026-12-07 19:23 통화 "카테시아 음성 인식 모델 적용하는 것도 올려 줘")
---

## 배경

- 대표님이 보유한 **Cartesia `Scale` 플랜 12개월 무료** 그랜트(계정·조직 정보는 사내 노션 참조, ~2027-12-04까지)에 **Ink STT**가 포함돼 있다. 월 8,000,000 모델 크레딧을 TTS·STT가 함께 쓰고, STT는 오디오 1초당 3크레딧이면 월 약 740시간 규모다. 초과과금은 OFF다.
- 즉 **추가 비용 0원으로** FINALiER의 자막 생성 후보 엔진이 하나 늘어난다. ElevenLabs Scribe를 붙이지 못했을 때의 실질 대안이자, 지금은 아예 없는 클라우드 STT 경로다.
- FINALiER의 현재 주 엔진은 **온디바이스 WhisperKit**이고, 앱스토어 심사 메모·제품 문구가 "미디어가 기기를 떠나지 않는다(no upload)"를 전면에 세우고 있다. 클라우드 엔진을 넣는 일은 그 약속과 부딪히므로, **기본값은 온디바이스 그대로 두고 사용자가 명시적으로 고를 때만 클라우드를 쓰는 구조**로 만든다(아래 5번·6번).

## 먼저 확인할 것 (코딩 전)

1. Cartesia 공식 문서에서 **단어(word) 단위 타임스탬프를 실제로 주는 모델·파라미터**를 확인한다. `ink-whisper` 배치 인식 + `timestamp_granularities: ["word"]` 조합으로 알고 있으나, 문서로 확정하기 전에는 그렇게 단정하지 않는다. 스트리밍 계열 모델이 타임스탬프를 안 주면 배치 경로만 쓴다.
2. 배치 업로드 **파일 크기·길이·포맷 제한**과 지원 오디오 포맷(m4a/wav/mp3) 확인.
3. 응답에 **화자 분리(diarization)나 구두점 복원** 옵션이 있는지 확인 — 있으면 후처리 부담이 줄어든다.
4. 호출 단가가 정말 초당 3크레딧인지 대시보드 요율과 대조한다. 확인 못 하면 그 수치를 코드·주석·문서 어디에도 쓰지 않는다.

## 할 일

1. **백엔드 추가** — `ios/Taption/Core/Release/Speech/Whisper/WhisperRecognitionBackendCatalog.swift`
   - `WhisperRecognitionBackendID`에 `cartesiaInk`를 추가하고, descriptor를 넣는다(`supportsTimestamps: true`, `supportsStreaming: false`, `isPrimaryV1Candidate: false`).
   - `WhisperRecognitionNetworkPolicy`에 클라우드 런타임용 케이스가 없다. `networkRuntimeRequired` 같은 케이스를 새로 만들어 이 백엔드에 붙인다. 기존 `notAllowedForV1`을 재활용해 "못 쓰는 엔진"처럼 보이게 만들지 말 것.
2. **런타임** — `Core/Release/Speech/` 아래에 `CartesiaInkRecognitionRuntime.swift`를 만든다.
   - 입력: 기존 `WhisperRecognitionAudioExtractor`가 뽑은 오디오. **16kHz mono**로 맞춰 올린다.
   - 출력: 단어 타임스탬프 배열. 기존 `TranscriptSnapshotStore`·`SubtitleTimingPolicy`·`SubtitleTimingRefinementPipeline`이 먹는 형태로 변환해, 엔진이 바뀌어도 하류 파이프라인은 손대지 않게 한다.
   - 진행률 콜백과 취소(Task cancellation)를 기존 `WhisperRecognitionRuntimeActivity` 패턴에 맞춘다.
3. **키 관리(BYOK)** — API 키는 **저장소·Info.plist·빌드 스크립트에 절대 넣지 않는다.** 사용자가 앱 안에서 자기 키를 넣거나, 사업자 크레딧을 쓰는 키를 기기 키체인에 넣는 방식. 키가 없으면 이 엔진은 선택 목록에서 "키 필요"로 보이고 절대 크래시·빈 결과로 이어지지 않게 한다.
4. **실패 시 폴백** — 네트워크 없음·401·429·타임아웃·5xx 각각에 대해 사용자 문구를 따로 두고, 실패하면 **온디바이스 WhisperKit으로 자동 폴백**하고 그 사실을 조용히(토스트 한 줄) 알린다. 클라우드 실패가 자막 없는 결과로 끝나면 안 된다.
5. **선택 UI** — Auto Caption 설정 화면에서 엔진을 고를 때, 클라우드 엔진에는 **"오디오가 Cartesia 서버로 전송됩니다"를 한 번 명시적으로 확인**받는 단계를 둔다. 기본값은 절대 클라우드가 되지 않는다.
6. **프라이버시 문구 정합** — 이 엔진이 들어가면 "미디어가 기기를 떠나지 않는다"는 현재 문구와 앱스토어 개인정보 라벨이 어긋난다. **문구·라벨을 어떻게 바꿀지는 대표님 결정 사항**이므로, 코드에 손대기 전에 아래 세 안을 비교해 `ios/Reports/FNR1207A01/privacy-options.md`로 정리해 보고만 한다(임의로 고르지 말 것).
   - A안: 온디바이스 전용 유지, 클라우드는 이번에 넣지 않음
   - B안: 클라우드는 "베타·선택"으로 넣고 문구를 "기본은 온디바이스, 선택 시 전송"으로 수정
   - C안: 클라우드 기본 + 온디바이스 폴백 (권장하지 않음 — 현재 셀링 포인트를 잃는다)
7. **테스트** — `ios/TaptionTests`에 ① 키 없음 ② 정상 응답 → 타임스탬프 변환 정확성(고정 fixture JSON) ③ 401/429/타임아웃 폴백 ④ 기존 WhisperKit 경로 회귀 없음, 네 가지 케이스를 넣는다. 네트워크는 목(mock)으로만 두고 **실제 API를 때리는 테스트는 만들지 않는다**.

## 확인 기준

- `build_lock.sh` 규약과 외장 DerivedData 원칙을 지켜 빌드한다.
- 기존 Auto Caption 회귀 테스트(`AutoCaptionSettingsUITests`, `BatchCaptionQueueUITests`)가 그대로 통과한다.
- 키가 없는 신규 설치에서 Auto Caption이 지금과 완전히 동일하게 동작한다.
- 위 6번 `privacy-options.md`가 없으면 이 작업은 `blocked`로 두고 회신한다.

## 하지 말 것

- 실제 Cartesia API를 호출해 크레딧을 쓰는 수동 테스트(대표님 승인 전에는 금지). 문서 확인과 mock 테스트까지만.
- 홈페이지(`bokkiyaw-site`)·App Store Connect·TestFlight 업로드·심사 제출·가격 변경. 이 지시서의 범위 밖이다.
- 프라이버시 문구·개인정보 라벨을 마음대로 고치는 것(6번 참고, 대표님 결정).
- API 키를 어떤 파일에도 적는 것.

## 참고

- `docs/planning_queue/ACTION_ITEMS.md`, `docs/planning_queue/test.md`
- `pickle-bridge/README.md`의 규약(회신 형식·`done/` 보존)
- 관련 기존 코드: `Core/Release/Speech/Whisper/`(카탈로그·오디오 추출·타임아웃/진행률 패턴), `Core/Release/Speech/TranscriptSnapshotStore.swift`, `Core/Release/Speech/SubtitleTimingPolicy.swift`
- 대표님 보유 크레딧 출처는 사내 노션 `📊 BOKKIYAW 전체 API · 스타트업 크레딧 현황`의 Cartesia 항목이다(세부 값은 이 문서에만 적는다).

---

## 클로드 코드 중간 회신 (2026-12-08)

코딩하지 않았습니다. 실제 Cartesia API도 호출하지 않았습니다. 상세는
`ios/Reports/FNR1207A01/privacy-options.md`, 요약은 `ios/Reports/FNR1207A01/result.md`.

**먼저 확인할 것 (Cartesia 공식 문서, 2026-12-08 열람)**

1. 단어 타임스탬프: 배치 `/stt`는 `ink-whisper`만 받고 `timestamp_granularities`가
   `["word"]`일 때만 `words`를 줍니다. 가정과 같습니다. `ink-2`는 타임스탬프와
   한국어가 없고, `ink-preview`는 배치가 없습니다. 언어 기본값이 `en`이라 `ko`를
   명시해야 합니다. 시각은 모델 예측값(10 ms 반올림)이라고 문서가 밝힙니다.
2. 포맷: flac, m4a, mp3, mp4, mpeg, mpga, oga, ogg, wav, webm. 길이는 "any length"
   (서버가 분할). 파일 크기 상한 수치는 문서에서 찾지 못했습니다.
3. 화자 분리 옵션은 없습니다. 구두점은 옵션 없이 단어에 붙어서 옵니다.
4. 단가: 배치 `ink-whisper`는 오디오 2초당 1크레딧입니다(가격 문서). "초당
   3크레딧"은 `ink-2`·`ink-preview` 실시간 요율이라 이 경로에는 맞지 않습니다.
   대시보드 대조는 하지 않았습니다.

**추가로 알게 된 것**

- Cartesia 인증 문서는 클라이언트에 API 키를 넣지 말고 서버가 단기 토큰을
  발급하라고 합니다. "사업자 크레딧 키를 기기 키체인에"(할 일 3)는 이와
  어긋납니다. 사용자 본인 키(BYOK) 또는 `finalier-ai-relay` 토큰 발급이 맞습니다.
- Zero Data Retention은 Enterprise 요금제 전용입니다. 그 외 요금제의 보관·학습
  조건은 개발 문서에서 확인하지 못했습니다.
- 현재 정책(`EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`)은 릴레이의 Deepgram 경로
  외의 음성 전송을 금지합니다. B·C안은 이 정책과 감사 스크립트 변경이 필요합니다.

**6번 프라이버시 3안**: 비교표와 문구 위치를 문서로 정리했습니다. 권장은
"첫 공개 출시는 A안, 클라우드 인식은 다음 버전(Pro)에서 B안 형태로, Deepgram에
정한 동의 틀을 그대로 사용"입니다. 안은 고르지 않았습니다. 대표님 결정 대기.

**남은 것**: 대표님의 A·B·C 결정, Cartesia 약관의 보관 조건, 대시보드 요율 대조,
실제 호출 승인. 지시서는 inbox에 `status: pending`으로 둡니다.

### 추가 (2026-12-08, 대표님 결정 B안 "이번 버전에 베타·선택으로")

- 약관 확인: Enterprise 외 요금제는 입력·출력이 모델 학습에 쓰일 수 있고(양식으로
  제외 요청 가능), 보관 기간 명시 없음, 무보관(ZDR)은 Enterprise 전용.
- 1단계(엔진 핵심부) 구현·병합: 카탈로그 `cartesiaInk` + `networkRuntimeRequired`,
  런타임(배치 ink-whisper, 단어 타임스탬프, 언어 명시), 사용자 키(키체인, BYOK만,
  중계 서버 없음), 프로젝트별 동의, 경로·폴백 정책, 원인별 안내 문구.
  mock 테스트 129건 통과. 실제 API 호출 없음. 앱 동작은 아직 바뀌지 않음.
- 2단계(화면·실행 연결, 문구, ASC 초안)는 이어서 진행. 실제 호출 확인이 남아
  지시서는 inbox 유지.

### 추가 2 (2026-12-08, 2단계 병합)

- 설정 > AI > 제공자 "클라우드 음성 인식 (베타)"(키 입력, 선택 시 전송 확인), 자동
  자막 시작 전 요약 확인, 실행 연결, 실패 시 기기 내 인식으로 재시작과 한 줄 안내.
- 기본은 꺼짐. 선택 + 키 + 프로젝트 + 이번 전송 확인이 모두 있을 때만 전송하며,
  확인 1회는 실행 1회에만 유효. 대기열은 항상 기기 내 인식.
- 단위 192건 통과, 가드를 빼면 실패함을 확인. UI 회귀 18건 실패는 main 과 동일
  (환경·기존 실패)이라 통과를 확인하지는 못함.
- App Store Connect 변경 초안(영어·한국어, PostHog 와 합침):
  `ios/Reports/FNR1207A01/asc-changes.md`.
- 남은 것: 실제 호출(대표님 승인), 실기기, ASC·설명·처리방침 변경(대표님).
  지시서는 inbox 유지.
