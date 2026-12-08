# PHG1208A01: App Store Connect에서 대표님이 바꿀 항목 (최종본)

PostHog 사용 통계가 든 첫 빌드를 제출하기 **전에** 바꿉니다. 이 세션은 App
Store Connect, 심사 노트, 공개 페이지를 바꾸지 않았습니다. Cartesia
(FNR1207A01) 항목과 합친 목록은 `ios/Reports/FNR1207A01/asc-changes.md`입니다.

## 1. 앱이 수집하는 개인정보 (App Privacy)

| 데이터 유형 | 바꿀 내용 | 사용자와 연결 | 추적 |
| --- | --- | --- | --- |
| 사용 데이터 > 제품 상호작용 (Product Interaction) | **새로 추가.** 목적: 분석, 앱 기능 | 아니요 | 아니요 |
| 진단 > 충돌 데이터, 성능 데이터, 기타 진단 데이터 | 기존 항목의 목적에 **분석 추가** | 아니요(그대로) | 아니요(그대로) |
| 식별자 | 앱은 설치할 때 만든 무작위 ID 하나만 씁니다(광고 ID, IDFV, 계정 없음). Apple 분류의 "기기 ID"로 신고할지는 대표님 판단입니다. | | |

근거: 앱은 앱 시작, 화면 진입, 끝난 기능과 결과, 실패 종류, 소요 시간을
보냅니다. 영상, 음성, 자막, 파일·프로젝트 이름은 보내지 않습니다. 사용자는
설정에서 끌 수 있습니다(기본 켜짐).

## 2. 심사 노트 문장 교체

지금 문장(`AppStoreProductPageCopy.swift`): "Diagnostics stay on the device
unless the user chooses to send a problem report…"

바꿀 문장(영어):

> The app sends anonymous usage statistics (app launch, screens opened,
> features finished, error types and processing times) to improve the app.
> No video, audio, subtitle text, file name or project name is sent, and the
> user can turn this off in Settings > System > Send Anonymous Usage
> Statistics. A problem report is sent only when the user reviews it, agrees
> and chooses Send.

한국어(참고용):

> 앱은 앱 개선을 위해 익명 사용 통계(앱 시작, 연 화면, 끝난 기능, 오류 종류,
> 처리 시간)를 보냅니다. 영상, 음성, 자막 내용, 파일 이름, 프로젝트 이름은
> 보내지 않으며, 설정 > 시스템 > 익명 사용 통계 보내기에서 끌 수 있습니다.
> 문제 신고는 사용자가 내용을 확인하고 동의한 뒤 보내기를 누를 때만
> 전송됩니다.

소스의 `AppStoreSubmissionMetadata` 문자열(심사 노트, `privacyLabel`)은 실제
입력과 맞출 때 함께 고칩니다. 이번에는 고치지 않았습니다.

## 3. 개인정보 처리방침 (공개 페이지 `/privacy/studio/`)

- "분석·사용 추적 없음" 문구를 내립니다.
- 넣을 내용: 익명 사용 통계를 PostHog(미국 리전)로 보냄, 보내는 항목과 보내지
  않는 항목(위 1과 같음), 설치 단위 무작위 ID, 끄는 방법, 문제 신고는 별개.
- 사이트 저장소 작업이라 이 저장소에서는 하지 않았습니다.

## 4. PostHog 콘솔

- 프로젝트 설정의 "Anonymize IPs"(IP 저장 안 함)를 켤지 결정합니다. 앱은
  GeoIP를 끄고 보내지만 IP 저장 여부는 콘솔 설정입니다.

## 5. 제출 전 확인

- 릴리스를 빌드하는 체크아웃에 `ios/Config/PostHog.local.xcconfig`가 있어야
  합니다. 없으면 `build_testflight.sh`의 사전 검사가 멈춥니다.
- 실기기 1회: 앱 시작, 화면 3곳, 내보내기 1회, 문제 신고 1건을 PostHog에서
  확인하고, 스위치를 끈 뒤에는 이벤트가 오지 않는지 확인합니다.
