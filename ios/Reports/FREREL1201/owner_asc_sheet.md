# App Store Connect 입력표 — FINALiER 00.03.78 (385)

2026-12-02, API로 읽은 상태: 버전 00.03.78 `PREPARE_FOR_SUBMISSION`, 빌드 385 연결됨(384 대체),
가격 무료. 아래 칸 중 4번(국가)은 제가 웹에서 마쳤고, 1·2·3·5번이 비어 있어 제출 버튼이 막혀 있습니다. 대표님 명의의 선언이라
제가 대신 누르지 않았습니다. 각 칸에 그대로 고르시면 됩니다(약 5분).

## 1. 연령 등급 (앱 정보 → 연령 등급 → 편집)

앱에 있는 것: 사용자가 가져온 영상의 자막 편집, 기기 안 자동 자막, 내보내기.
없는 것: 웹 브라우저, 채팅·SNS, 광고, 구매, 도박, 건강 정보, 위치.

| 질문 묶음 | 답 |
|---|---|
| 폭력, 성적 내용, 욕설, 공포, 약물·음주·흡연, 의료 정보, 도박(시뮬레이션 포함) | 모두 **없음** |
| 사용자 생성 콘텐츠를 다른 사용자와 공유·노출 | **아니요** (자기 기기 안 편집만) |
| 메시지·채팅 | **아니요** |
| 무제한 웹 접근 | **아니요** |
| 광고 | **아니요** |
| 보호자 통제·연령 확인 기능 | **아니요** |
| 경연·상금 | **아니요** |

예상 결과: **4+** (한국 전체이용가).

## 2. 콘텐츠 권한 (앱 정보 → 콘텐츠 권한)

- "타사 콘텐츠를 포함하거나 표시하거나 접근합니까?" → **예, 필요한 권리를 갖고 있습니다.**
  근거: 번들 글꼴 D2Coding(SIL OFL 1.1), 카오모지 데이터(CC BY 4.0), 둘 다 앱 안
  고지 화면에 라이선스가 있습니다. 사용자가 가져오는 영상은 사용자 본인 것입니다.

## 3. 앱 개인정보 보호 (App Privacy → 시작하기)

- 데이터 수집: **예**
- 유형: **진단 → 기타 진단 데이터** 하나만
  - 사용자와 연결: **아니요** (무작위 신고 ID)
  - 추적에 사용: **아니요**
  - 목적: **앱 기능** (문제 해결)
- 그 밖의 모든 유형(연락처, 사용자 콘텐츠, 식별자, 사용 데이터, 위치 등): 수집 안 함
- 개인정보 처리방침 URL: `https://bokkiyaw.com/finalier/privacy/` (W4: 아직 서버에
  올라가지 않았다면 이 칸이 제출을 막습니다)

## 4. 가격 및 사용 가능 여부 → 국가 또는 지역 — 완료 (2026-12-02)

- 웹에서 설정했습니다: **174개 국가·지역, 중국 본토만 제외**, 새 국가 자동 추가 켬.
  API 확인: 사용 가능 174, 불가 `CHN` 1 (`territories_after.json`).
- 중국 본토를 뺀 이유: App Store Connect가 중국 판매에 보안 평가 보고서와 AIGC 서비스
  신고를 요구합니다(앱 규정 준수 페이지 "정보가 누락됨"). 넣으려면 그 두 서류가 먼저입니다.
- 앱 규정 준수의 EU 디지털 서비스법 거래자 정보는 이미 들어가 있습니다.

## 5. 앱 심사 정보 (버전 00.03.77 페이지 아래쪽)

- 연락처 이름·성, 전화(+82 형식), 이메일: 대표님 정보
- 로그인 필요: **아니요**
- 메모: 아래 전체를 그대로 붙여 넣습니다(이메일 문제 신고 문장은 이번에 고쳤습니다).

```text
The current build is an on-device SRT subtitle editor for iPad.
Open File accepts SRT, supported video files, matching same-basename SRT/video pairs, and .finalier project packages saved by FINALiER.
Export saves edited SRT through the iOS document exporter and can also save a video with subtitles burned in, a transparent subtitle video, or a cut video to Photos or a folder the user chooses.
First public release is free as a launch promotion, with no in-app purchases.
On-device Auto Caption is included at no charge; recognition models are downloaded only when the user chooses one; they are local ML resource files, not executable code, and are removable in Settings.
Auto Caption and editing must not interrupt playback, dragging, playhead timing adjustment, text editing, or active rendering.
The app does not upload user media, subtitle text, waveform data, or Auto Caption drafts. Diagnostics stay on the device unless the user chooses to send a problem report: a sanitized text report with app and device diagnostics only (no media or subtitle text), sent under a random report ID that is not linked to the user, or a file the user shares with the share sheet.
```

API로 메모만 먼저 넣으려 했지만, Apple이 연락처 네 칸을 같은 요청에 요구해서(409)
들어가지 않았습니다 (`review_notes_set.json`).

## 6. 제출

위 다섯 칸을 저장한 뒤 버전 페이지 오른쪽 위 **심사에 추가 → 제출**.

## 참고: 개인정보 처리방침 페이지가 앱과 다릅니다 (W7)

- App Store Connect에 등록된 주소는 `https://bokkiyaw.com/privacy/studio/`
  (응답 200, 18개 언어 모두 같은 주소)이고, 지원 `…/support/studio/`, 마케팅
  `…/products/studio/`도 200입니다. `/finalier/`, `/finalier/privacy/`는 404지만
  App Store Connect가 그 주소를 쓰지 않으므로 제출을 막지 않습니다.
- 그런데 실제 페이지의 "Diagnostics and Support" 문단은 아직 "Apple Mail로 문제
  신고를 이메일로 보낸다"고 쓰여 있습니다. 앱(Help 슬라이드 8)과 심사 메모는 이제
  PostHog로 무작위 ID 신고를 보낸다고 말합니다. 심사관이 비교하면 어긋납니다.
- 바꿀 문단(Help 슬라이드 8 영어 원문과 같게):

  > Diagnostics remain on the device by default. If you consent to send a
  > problem report, the app sends a sanitized text report of up to 1 MB from
  > the previous 24 hours over an encrypted connection to PostHog, the service
  > FINALiER uses to receive reports, under a random report ID that is not
  > linked to you; PostHog may record the connection's IP address. If you
  > choose Share File instead, the app creates a gzip file, deletes it after
  > the share sheet closes and removes abandoned app-owned copies after 24
  > hours; the apps you share with and the recipient may retain copies under
  > their policies. Privacy contact and deletion requests, with the report ID:
  > support@bokkiyaw.com.

- 원본은 `~/Documents/bokkiyaw-site/site/privacy/studio/index.html`입니다. 그
  저장소는 origin보다 17커밋 뒤, 6커밋 앞이고 다른 세션 파일이 수정 중이라 제가
  고치지 않았습니다. 실제 배포는 README상 대표님 승인 후 메인 세션만 합니다.

2026-12-04 확인: `https://bokkiyaw.com/finalier/`와 `/privacy/`가 모두 404입니다. App Store Connect 웹은 로그인이 풀려 있어 열지 못했습니다.
