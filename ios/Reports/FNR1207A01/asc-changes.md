# FNR1207A01 + PHG1208A01: App Store Connect에서 대표님이 바꿀 항목 (합친 목록)

Cartesia 클라우드 인식(베타, 선택)과 PostHog 익명 사용 통계가 든 첫 빌드를
제출하기 **전에** 바꿉니다. 이 세션은 App Store Connect, App Store 설명, 심사
노트, 개인정보 라벨, 공개 개인정보 페이지를 바꾸지 않았습니다. PostHog 쪽
근거는 `ios/Reports/PHG1208A01/asc-changes.md`에 있습니다.

## 1. 앱이 수집하는 개인정보 (App Privacy)

| 데이터 유형 | 바꿀 내용 | 사용자와 연결 | 추적 | 출처 |
| --- | --- | --- | --- | --- |
| 사용 데이터 > 제품 상호작용 | 새로 추가. 목적: 분석, 앱 기능 | 아니요 | 아니요 | PostHog |
| 진단 > 충돌·성능·기타 진단 데이터 | 기존 항목의 목적에 분석 추가 | 아니요 | 아니요 | PostHog |
| 사용자 콘텐츠 > 오디오 데이터 | **대표님 판단 필요.** 사용자가 클라우드 인식을 켜고 "보내기"를 누르면 영상의 오디오가 사용자의 Cartesia 키로 Cartesia에 갑니다. FINALiER(개발자) 서버는 받지 않습니다. | 아니요 | 아니요 | Cartesia |

오디오 항목에 대한 설명: Apple은 개발자나 개발자의 제3자 파트너가 수집하는
데이터를 신고하라고 합니다. 이 경로는 사용자가 자기 계정과 키로 Cartesia에
직접 보내는 것이고 앱 제작자는 데이터를 받지 않습니다. 신고가 필요한지는
확정하지 못했습니다. 보수적으로는 "오디오 데이터, 앱 기능, 연결 안 함, 추적
아님"으로 신고하는 쪽이 안전합니다.

## 2. App Store 설명 문장

지금: "Create automatic subtitle drafts with on-device Auto Caption. Media stays
on the device."

바꿀 문장(영어):

> Create automatic subtitle drafts with on-device Auto Caption. By default media
> stays on the device. An optional beta cloud recognition engine, which you
> turn on with your own Cartesia key, sends the audio only after you confirm
> each send.

한국어:

> 기기 내 자동 자막으로 자막 초안을 만듭니다. 기본 설정에서는 미디어가 기기를
> 떠나지 않습니다. 직접 Cartesia 키를 넣어 켜는 베타 클라우드 인식은 매번
> 확인한 뒤에만 오디오를 보냅니다.

## 3. 심사 노트

지금 문장: "The app does not upload user media, subtitle text, waveform data,
or Auto Caption drafts. Diagnostics stay on the device unless the user chooses
to send a problem report…"

바꿀 문장(영어):

> By default the app does not upload user media, subtitle text, waveform data
> or Auto Caption drafts: recognition runs on the device. An optional beta
> feature (Settings > AI > Providers > Cloud Recognition) lets a user who
> enters their own Cartesia API key send the extracted audio of a video to
> Cartesia for recognition. It is off by default, asks for confirmation before
> every send, never sends the video, and falls back to on-device recognition
> on any failure. No Cartesia key ships in the app, so review can be done
> without it. The app also sends anonymous usage statistics (app launch,
> screens opened, features finished, error types and processing times); no
> media, subtitle text, file name or project name is included, and the user
> can turn this off in Settings > System. A problem report is sent only when
> the user reviews it, agrees and chooses Send.

한국어(참고용):

> 기본 설정에서 앱은 사용자 미디어, 자막 내용, 파형, 자동 자막 초안을
> 올리지 않으며 인식은 기기에서 합니다. 선택 베타 기능(설정 > AI > 제공자 >
> 클라우드 음성 인식)은 자기 Cartesia API 키를 넣은 사용자가 영상에서 뽑은
> 오디오를 Cartesia로 보내 인식하게 합니다. 기본은 꺼짐이고, 보낼 때마다 확인을
> 받으며, 영상은 보내지 않고, 실패하면 기기 내 인식으로 진행합니다. 앱에는
> Cartesia 키가 들어 있지 않아 키 없이 심사할 수 있습니다. 또한 익명 사용
> 통계(앱 시작, 연 화면, 끝난 기능, 오류 종류, 처리 시간)를 보내며 미디어,
> 자막 내용, 파일·프로젝트 이름은 포함하지 않고 설정 > 시스템에서 끌 수
> 있습니다. 문제 신고는 사용자가 확인하고 동의한 뒤 보내기를 누를 때만
> 전송됩니다.

## 4. 개인정보 처리방침 (공개 페이지)

- "분석·사용 추적 없음"과 "미디어가 기기를 떠나지 않는다"를 무조건문으로 쓴
  곳을 고칩니다.
- 넣을 내용: (1) 익명 사용 통계(PostHog, 끄는 방법), (2) 선택 기능인 클라우드
  인식: 사용자가 켜고 보낼 때만 오디오가 Cartesia로 가며, Cartesia의 약관과
  개인정보 처리방침이 적용되고, Cartesia 계정에서 제외 요청을 하지 않으면 학습에
  쓰일 수 있다는 점, 끄는 방법과 키 삭제 방법.

## 5. 제출 전 확인

- 실제 Cartesia 호출 1회(대표님 승인 필요): 한국어 영상 1개로 단어 시각과 자막
  결과 확인, 대시보드에서 요율 대조.
- 실기기: 키 없는 상태에서 자동 자막이 평소와 같은지, 키를 넣고 켠 뒤 확인
  창과 폴백 안내가 나오는지.
- PostHog 쪽 확인 항목은 `ios/Reports/PHG1208A01/asc-changes.md` 5절.

## 6. 로컬 언어 모델 맞춤법 제안 (QWNOPN1208, 초안)

- 심사 메모에 덧붙일 문장: "맞춤법 교정은 사용자가 번역용으로 직접 받은 기기 내
  언어 모델이 있을 때 그 모델의 낱말 제안을 함께 보여 줍니다. 모든 처리는 기기
  안에서 하며 전송이 없고, 사용자가 제안을 고를 때만 글이 바뀝니다. 모델이 없어도
  기존 검사는 그대로 동작합니다."
- 개인정보 라벨·처리방침: 전송이 없어 바뀌는 항목이 없습니다.
- 스토어 문구: 실기기에서 품질을 확인하기 전에는 "AI 교정" 같은 홍보 문구를 넣지
  않습니다.
