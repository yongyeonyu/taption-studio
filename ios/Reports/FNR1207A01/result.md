# FNR1207A01 — Cartesia Ink 클라우드 STT 엔진 (중간 결과)

상태: 중간. 코딩하지 않음(조정자 지시 2026-12-08). 지시서는
`pickle-bridge/inbox/2026-12-07-1925-cartesia-ink-stt-engine.md`에 그대로 둠.

## 원인(요청 배경)

온디바이스 WhisperKit 외에 Cartesia Ink를 클라우드 STT 엔진으로 추가하자는
지시. 구현 전에 사실 확인 4건과 프라이버시 문구·라벨 방향(A·B·C) 결정이 필요.

## 한 일

- Cartesia 공식 문서로 "먼저 확인할 것" 1~4 확인. 실제 API 호출 없음.
- 현재 앱·도움말·App Store 문구, 심사 노트, 개인정보 라벨, 매니페스트, 정책
  문서에서 "기기 밖으로 나가지 않는다"류 표현 위치 조사.
- 3안 비교와 권장안: `ios/Reports/FNR1207A01/privacy-options.md`.

## 핵심 결과

- 단어 타임스탬프: 배치 `/stt` + `ink-whisper` + `timestamp_granularities=["word"]`.
  지시서 가정과 같음.
- 단가: 배치 `ink-whisper`는 2초당 1크레딧(가격 문서). 지시서의 "초당
  3크레딧"은 다른 모델의 실시간 요율이라 이 경로에는 맞지 않음.
- 화자 분리 없음. 구두점은 단어에 붙어서 옴. 포맷에 m4a·wav·mp3 포함.
- 확인 못 함: 파일 크기 상한, Enterprise 외 보관·학습 조건, `ink-whisper`
  지원 종료 일정, 대시보드 요율.
- 지시서 3번의 "사업자 키를 기기 키체인에"는 Cartesia 인증 지침과 어긋남
  (서버가 단기 토큰 발급).
- 현재 정책은 Deepgram 릴레이 경로 외의 음성 전송을 금지.

## 수용 기준

- [x] 확인 1~4를 공식 문서 근거로 기록, 확인 못 한 수치는 쓰지 않음
- [x] 3안 비교 문서(문구 위치, 안별 변경, BYOA 정합, 권장안과 이유)
- [x] 지시서에 중간 회신만 추가, inbox 유지
- [x] 대표님의 A·B·C 결정: 2026-12-08 B안("이번 버전에 베타·선택으로")
- [ ] (B·C일 때) 구현, mock 테스트, 문구·라벨 배치

## 남은 게이트

대표님 결정, Cartesia 약관의 보관 조건 확인, 대시보드 요율 대조, 실제 호출
승인. 구현은 그 뒤.

## 구현 1단계: 엔진 핵심부 (2026-12-08, 대표님 B안 결정 뒤)

이 단계는 화면과 실행 경로에 연결하지 않았다. 앱 동작은 바뀌지 않는다.

- 약관 확인(2026-12-08 열람, `cartesia.ai/legal/terms`, `/legal/privacy`,
  개발 문서 Zero Data Retention): Enterprise 외 요금제는 입력·출력이 모델
  학습에 쓰일 수 있고(양식으로 제외 요청 가능), 보관 기간은 적혀 있지 않으며,
  무보관(ZDR)은 Enterprise 전용이다. 개인정보 처리방침은 서비스가 미국 사용자
  대상이라고 적는다. 동의 화면 문구에 이 내용을 넣는다(2단계).
- `WhisperRecognitionBackendCatalog`: `cartesiaInk` 백엔드와
  `networkRuntimeRequired` 정책. `v1RuntimeCandidates`(기기 내 후보)에는 들지
  않고 `cloudOptInBackends`로만 보인다. 기본 엔진은 WhisperKit 그대로.
- `Core/Release/Speech/CartesiaInkRecognitionRuntime.swift`: 배치 `/stt`,
  `ink-whisper`, 단어 타임스탬프 요청, 언어 명시(ko 등), 추출 음성만 담은
  multipart 본문을 디스크에서 스트리밍. 응답의 단어 시각을 자막 크기 묶음으로
  변환. 실패 원인별 오류(키 없음, 네트워크 없음, 401, 429, 타임아웃, 5xx)와
  원인별 안내 문구(영어·한국어), 모두 기기 내 인식으로 폴백. 사용자가 멈춘
  경우는 폴백하지 않는다.
- `Core/Release/Speech/CartesiaInkRoutePolicy.swift`: 사용자 키(키체인, 이
  기기 전용), 엔진 선택과 프로젝트별 동의(기본 꺼짐, 기기 환경설정), 경로 판정.
  선택 + 키 + 프로젝트 + 이번 전송 확인이 모두 있을 때만 클라우드.
- 정책 문서와 감사 스크립트: Cartesia 경로를 2026-12-08 결정으로 허용, 호스트
  이름은 런타임 파일 한 곳만.
- 문서에서 확인하지 못한 수치(파일 크기 상한, 요율)는 코드·주석에 쓰지 않았다.
- 테스트(mock 전송만, 실제 호출 없음): `CartesiaInkRecognitionTests` 14건을
  포함한 129건 8개 스위트 통과(`unit-02`). 지시서 7번 ① 키 없음 ② 고정 fixture
  → 시각 변환 ③ 401/429/타임아웃/5xx/네트워크 없음 폴백 ④ 기본 엔진·기존 경로
  불변(새 설치는 어떤 조합에서도 클라우드로 가지 않음). `unit-01`은 NaN 시각
  단어를 걸러내지 못한 결함으로 1건 실패했고 고쳤다.

## 남은 것 (2단계)

- 설정 화면의 엔진 선택(베타 표시, 키 입력, "오디오가 Cartesia 서버로
  전송됩니다" 확인), 전송 전 요약 확인, 자동 자막 실행 연결과 폴백 알림.
- 앱 문구·도움말 백로그, App Store Connect 변경 초안(PostHog 목록과 합침).
- `AutoCaptionSettingsUITests`, `BatchCaptionQueueUITests` 회귀.
- 실제 호출 확인(대표님 승인 필요), 대시보드 요율 대조.
