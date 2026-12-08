# FNR1207A01 — Cartesia Ink 클라우드 STT: 문서 확인과 프라이버시 3안 비교

작성 2026-12-08. 코드 변경 없음, 실제 Cartesia API 호출 없음. 근거는 Cartesia
공식 문서(`docs.cartesia.ai`, 2026-12-08 열람, API 버전 표기 `2026-08-14`)와
이 저장소의 현재 소스(`origin/main` `ea2018a54`)입니다. 안을 고르지 않았고,
권장안과 이유만 적었습니다. 결정은 대표님 몫입니다.

## 1. "먼저 확인할 것" 1~4 — 공식 문서 확인 결과

| # | 질문 | 확인 결과 | 출처(문서 경로) |
| --- | --- | --- | --- |
| 1 | 단어 타임스탬프를 주는 모델·파라미터 | 배치(`POST /stt`)는 `ink-whisper`만 받고, `timestamp_granularities`를 `["word"]`로 줄 때만 `words[{word,start,end}]`가 옵니다. `ink-whisper`는 실시간 수동 엔드포인트에서는 항상 줍니다. `ink-preview`는 실시간 두 엔드포인트에서 항상 주지만 배치는 지원하지 않습니다. `ink-2`는 "아직 없음"입니다. 시각은 10 ms 단위로 반올림된 **모델 예측값**이라 "가깝지만 항상 정확하지는 않다"고 적혀 있습니다. | `/use-the-api/stt/word-timestamps`, `/use-the-api/stt/compare-endpoints`, `/api-reference/stt/transcribe` |
| 2 | 배치 파일 크기·길이·포맷 | 포맷: flac, m4a, mp3, mp4, mpeg, mpga, oga, ogg, wav, webm. 길이: "any length", 긴 파일은 서버가 나눠 처리하므로 직접 자를 필요가 없다고 적혀 있습니다. **파일 크기 상한 수치는 문서에서 찾지 못했습니다**(확인 못 함). 원시 PCM은 `encoding`과 `sample_rate`(8000~48000) 쿼리를 따로 줍니다. | `/api-reference/stt/transcribe` |
| 3 | 화자 분리·구두점 복원 옵션 | 배치 요청·응답에 **화자 분리 항목이 없습니다**(응답은 `type`, `text`, `request_id`, `language`, `duration`, `words`). 구두점은 별도 옵션이 아니라 단어에 붙어서 옵니다(예: `away,`). 띄어쓰기가 있는 언어는 항목 하나가 한 단어입니다. | `/api-reference/stt/transcribe`, `/use-the-api/stt/word-timestamps` |
| 4 | 단가가 초당 3크레딧인가 | **배치에는 맞지 않습니다.** 가격 문서 표: `/stt`(배치) + `ink-whisper` = 오디오 2초당 1크레딧. 초당 3크레딧은 `ink-2`·`ink-preview`의 실시간 요율이고, 이 두 모델은 배치가 "아직 없음"입니다. 무음 구간도 과금되고, 실패한 요청은 크레딧을 쓰지 않습니다. 대시보드 요율과의 대조는 하지 않았습니다(계정 로그인은 대표님 몫). | `/pricing` |

함께 확인된, 설계에 영향을 주는 사실:

- **언어 기본값이 `en`** 입니다. `language`를 생략하면 다른 언어가 영어로
  번역돼 돌아올 수 있다고 적혀 있습니다. 한국어는 `ko`를 명시해야 합니다
  (`ink-whisper` 스냅샷 `ink-whisper-2025-06-04`의 언어 목록에 `ko` 있음).
- `ink-whisper`는 문서에서 **"Older Models"** 로 분류돼 있고, 권장 모델은
  `ink-2`입니다. 그런데 `ink-2`는 영어·프랑스어·힌디어·일본어·스페인어만
  지원하고 단어 타임스탬프가 없습니다. 한국어 + 단어 타임스탬프 + 파일
  업로드를 만족하는 조합은 현재 `ink-whisper` 배치 하나뿐입니다. 이 모델의
  지원 종료 일정은 문서에서 확인하지 못했습니다.
- **키를 앱에 넣는 방식은 문서가 금지합니다.** "클라이언트 코드에 API 키를
  넣지 말라, 서버에서 단기 액세스 토큰을 발급하라"고 적혀 있고, 액세스
  토큰의 `stt` 권한은 `/stt` 배치를 포함합니다. 지시서 3번의 "사업자
  크레딧을 쓰는 키를 기기 키체인에" 방식은 이 지침과 어긋납니다. 사업자
  크레딧을 쓰려면 서버(예: 이미 있는 `finalier-ai-relay`)가 토큰을 발급하는
  구조가 필요합니다. 사용자가 **자기 키**를 넣는 BYOK는 BYOA와 같은 형태라
  가능합니다.
- **보관(retention).** Zero Data Retention은 Enterprise 요금제에서만 켤 수
  있다고 적혀 있습니다(오디오 입력·전사 결과 미보관, 운영 메타데이터는
  보관). Enterprise가 아닐 때의 보관 기간·학습 사용 여부는 개발 문서에서
  확인하지 못했습니다. 약관·Trust Center 확인이 문구를 쓰기 전에 필요합니다.
- 화자 분리가 없으므로 클라우드 인식 뒤에도 화자는 지금처럼 온디바이스
  경로가 맡아야 합니다.

## 2. 지금 "기기 밖으로 나가지 않는다"고 말하는 곳

### App Store·심사 (소스: `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`)

| 위치 | 현재 문구(요지) |
| --- | --- |
| `privacyLabel` (13행) | `Data Not Collected`. 실제 라벨은 `BGXPOS1126` 이후 "진단 정보, 수집함, 신원과 연결 안 함"이 맞고, 입력은 대표님이 웹에서 합니다(`MONETIZATION_AND_HELP_POLICY.md`). 소스 문자열은 아직 옛 값입니다. |
| `promotionalText` (31행) | "create on-device Auto Caption drafts" |
| 설명문 (41행) | "Create automatic subtitle drafts with on-device Auto Caption. **Media stays on the device.**" |
| 설명문 (56행) | "keeps user-selected subtitle and video files on device unless the user shares or saves output through iOS" |
| `reviewNotes` (60, 64행) | "The current build is an on-device SRT subtitle editor", "On-device Auto Caption is included in the paid app" |
| `reviewNotes` (66행) | "**The app does not upload user media, subtitle text, waveform data, or Auto Caption drafts.**" |

이 문구는 `ios/TaptionTests/Core/AppStore/AppStoreProductPageCopyTests.swift`와
`ios/Scripts/audit_paid_public_release_surface.py`, `write_app_store_text_submission_packet.py`가
검사합니다. 공개 개인정보 페이지(`https://bokkiyaw.com/finalier/privacy/`)는
이 저장소 밖(`bokkiyaw-site`)이라 내용을 확인하지 못했습니다.

### 앱 문구·도움말 (`Language/screens/`)

| 위치 | 현재 문구(요지) |
| --- | --- |
| `help.json` 1193행 | "On-device STT, VAD, cut analysis, and speaker processing use the selected local engine. Apple Speech recognition may send audio or speech data to Apple's service when you choose that engine…" — **이미 "엔진을 고르면 전송될 수 있다"는 선례 문장**입니다. |
| `help.json` 1418행 | Auto Caption 탭 설명(온디바이스 전제) |
| `uxd_c1.json` 22행, `timeline.json` 20행 | "On-Device Speech Recognition", "On-device · iOS 26+" (엔진 이름표) |
| `video_analysis.json` 1112·1468행 | 온디바이스 모델 다운로드, "On-Device Speaker Recognition" |
| `settings.json` 2641행 | 화자 음성 "외부로 업로드하지 않습니다" |
| `settings.json` 1744행 | 문제 신고 "Nothing leaves the device until you agree…" |
| `subtitles.json` 2597·2610·2649행 | "on-device language model / dictionary" 검토 문구 |
| `voice.json` 115·542·640행 | "On-device speech recognition is unavailable…" |

### 정책·매니페스트

- `docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md` "Blocked":
  "sending audio anywhere but the relay's Deepgram route, or without consent
  and the per-send summary". **Cartesia로 음성을 직접 보내는 것은 현재 정책상
  금지**이고, `audit_external_ai_subtitle_review_policy.py`가 호스트 이름을
  전송 파일 하나로 제한합니다.
- `ios/Taption/PrivacyInfo.xcprivacy`: 수집 항목은 진단 3종(충돌, 성능, 기타
  진단)뿐입니다. 음성·사용자 콘텐츠 항목이 없습니다.
- `WhisperRecognitionNetworkPolicy`: `offlineRuntime`,
  `staticResourceDownload`, `notAllowedForV1`. 음성을 올리는 값이 없습니다.

## 3. BYOA·AI 보조에서 이미 정한 처리 (맞춰야 할 기준)

| 항목 | 이미 정한 것 | 근거 |
| --- | --- | --- |
| 기본값 | 꺼짐. 프로젝트별 허용, 기기에만 저장, `.finalier`에 넣지 않음 | `ExternalAIConsentStore`, `BYOA1130P1` |
| 보내기 직전 | 이번 전송 요약을 한 번 확인 | `EXTERNAL_AI_CONNECTION_DESIGN.md` |
| 보내는 것 | 자막 텍스트만. 음성은 동의한 추출 음성(16 kHz 모노, 영상 없음)만, 릴레이의 Deepgram 경로로만 | 대표님 2026-11-29, 정책 문서 |
| 키 | 사용자 키는 Keychain(BYOA). 사업자 크레딧은 앱 소유 릴레이가 기본 경로 | 대표님 2026-11-25, 2026-11-29 |
| 출시 시점 | 클라우드 AI는 첫 공개 출시에 없음. 다음 버전의 월 구독 Pro | 대표님 2026-11-29 |
| 문구·라벨 | 기능을 여는 배치에서 Help, 개인정보 답변, 심사 노트를 함께 바꿈. 그 전에는 열지 않음 | `ACTION_ITEMS.md` `FEAT-028`, `FEAT-031` |
| 실패 | 과금 없이 온디바이스로 대체 | `AIASST1128` |

Cartesia STT는 "음성을 외부로 보내는 두 번째 경로"입니다. 새 규칙을 만들기보다
위 Deepgram 처리와 같은 틀(프로젝트 동의 + 전송 요약 + 추출 음성만 + 실패 시
온디바이스)을 그대로 쓰는 것이 문구와 라벨을 한 벌로 유지하는 방법입니다.

## 4. A·B·C 3안 비교

| | A안: 온디바이스 전용 유지 | B안: 클라우드 "베타·선택" | C안: 클라우드 기본 + 온디바이스 폴백 |
| --- | --- | --- | --- |
| 기본 동작 | 지금 그대로 | 온디바이스. 사용자가 고르고 동의하면 전송 | 전송. 실패 시 온디바이스 |
| App Store 설명·홍보 문구 | 변경 없음 | 41행 "Media stays on the device."와 56행을 "기본은 기기 안, 클라우드 인식을 고르면 추출 음성을 전송"으로 수정 | 31·41·56행 전부 재작성. "on-device"를 앞세울 수 없음 |
| 심사 노트 | 변경 없음 | 60·64·66행 수정. 66행 "does not upload user media"는 더 쓸 수 없음. 전송 대상, 동의 절차, 심사자가 켜는 방법을 추가 | 전면 재작성. 심사자가 계정·크레딧 없이 볼 수 있는 경로 필요 |
| 개인정보 라벨 | 변경 없음("진단 정보"만) | 라벨 추가가 필요할 가능성이 큼(음성 데이터 또는 사용자 콘텐츠). Apple의 "선택 공개" 예외에 해당하는지는 대표님 판단·입력 사항이고, Cartesia의 보관 조건 확인이 먼저 | 추가 필수로 보는 것이 안전 |
| 개인정보 페이지(`bokkiyaw-site`) | 변경 없음 | 제3자 처리자(Cartesia), 보내는 것, 보관, 끄는 방법 추가 | 같음 + 기본 전송이라는 점을 맨 앞에 |
| `PrivacyInfo.xcprivacy` | 변경 없음 | 라벨 결정에 맞춰 항목 추가 검토 | 항목 추가 |
| 앱 문구 | 변경 없음 | 엔진 이름표에 클라우드 표시, 전송 확인 문구, 실패 5종(네트워크 없음, 401, 429, 타임아웃, 5xx)과 폴백 알림. 기존 "On-device" 이름표는 온디바이스 엔진에 그대로 유지 | 위 전부 + 온디바이스 이름표와 화자 "외부로 업로드하지 않습니다" 주변 문맥 재검토 |
| 도움말 | 변경 없음 | `help.json` 1193행에 Apple Speech 문장과 같은 형태로 한 문장 추가(백로그 경유) | 1193·1418행 재작성 |
| 정책·감사 | 변경 없음 | `EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md` "Blocked"에 Cartesia 경로를 허용으로 추가, 감사 스크립트 갱신, `WhisperRecognitionNetworkPolicy`에 전송 값 추가 | 같음 |
| BYOA 기준과의 정합 | 그대로 | 맞음: 기본 꺼짐, 프로젝트 동의, 전송 요약, 추출 음성만, 실패 시 온디바이스 | **어긋남**: "기본 꺼짐"과 "클라우드 AI는 첫 출시에 없음" 두 결정을 뒤집어야 함 |
| 키·크레딧 | 해당 없음 | 사용자 키(BYOK) 또는 릴레이 토큰. 사업자 키를 기기에 넣는 방식은 Cartesia 문서상 불가 | 사업자 크레딧 전제 → 릴레이 필수, 유료 앱 1회 구매로 원가가 계속 발생 |
| 첫 유료 출시 영향 | 없음 | 심사 자료를 다시 맞춰야 하므로 첫 출시에 넣으면 일정 위험. 다음 버전이면 영향 없음 | 큼 |
| 사용자에게 주는 것 | 변화 없음 | 저사양 기기·긴 영상에서 빠른 인식을 고를 수 있음(품질·속도 수치는 측정 전이라 적지 않음) | 기본 속도는 빨라지나 오프라인·개인정보 장점을 잃음 |

## 5. 권장안과 이유 (결정은 대표님)

**권장: 첫 공개 출시는 A안, 클라우드 인식은 다음 버전(Pro)에서 B안 형태로.**

1. 대표님이 2026-11-29에 "클라우드 AI는 첫 공개 출시에 넣지 않고 다음 버전의
   월 구독 Pro로"라고 이미 정하셨습니다. A안은 그 결정과 같고, 지금 심사 중인
   문구·라벨·심사 노트를 건드리지 않습니다.
2. B안을 넣을 때는 새 규칙이 필요 없습니다. Deepgram에 정한 틀(프로젝트 동의,
   전송 요약, 추출 음성만, 실패 시 온디바이스)을 그대로 쓰면 문구가 한 벌로
   유지됩니다.
3. 사업자 크레딧을 쓰려면 Cartesia 문서상 서버 토큰 발급이 필요합니다. 이미
   있는 `finalier-ai-relay`에 경로를 더하는 것이 키를 기기에 넣는 것보다
   안전하고, 예산·한도 관문도 같이 쓸 수 있습니다.
4. C안은 지시서 평가대로 권장하지 않습니다. 현재 판매 문구의 중심("on-device",
   "Media stays on the device")과 이미 내린 두 결정을 모두 뒤집어야 합니다.

B안으로 가기 전에 먼저 닫아야 할 것:

- Cartesia의 Enterprise 외 요금제에서 음성·전사 결과 보관 기간과 학습 사용
  여부(약관·Trust Center). 이것이 라벨과 개인정보 페이지 문구를 정합니다.
- 파일 크기 상한(문서에 수치 없음), `ink-whisper` 지원 종료 일정.
- 대시보드 요율 대조(대표님 계정). 그 전에는 요율 수치를 코드·주석에 적지
  않습니다. 이 문서의 요율은 공개 가격 문서의 인용입니다.
- 한국어 단어 타임스탬프 정확도는 측정 전입니다. 문서가 "예측값"이라고 밝혔으므로
  `FNR1206A01` 실기 측정과 같은 기준 영상으로 비교해야 합니다(실제 호출은
  대표님 승인 후).
