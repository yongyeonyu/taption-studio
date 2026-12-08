# PHG1208A01 — PostHog SDK 사용 분석 + 프로젝트 키를 로컬 xcconfig로

상태: 소스 + 시뮬레이터 집중 테스트. 초안 PR, main 병합 안 함(대표님 확인 대기).
지시서: `pickle-bridge/inbox/20261208-0942-posthog-analytics-sdk.md` (inbox 유지).

## 원인(요청)

FINALiER는 문제 신고 한 종류만 PostHog로 보냈고(SDK 없이 HTTP), 프로젝트 키가
소스에 문자열로 있었다. 대표 2026-12-08 지시: 사용 흐름·오류·성능을 익명으로
받고, 공개 저장소에서 키를 뺀다.

## 해결

| 항목 | 내용 |
| --- | --- |
| SDK | SPM `posthog-ios`, 요구 `3.59.3` 이상(다음 메이저 미만), `Package.resolved`는 `3.98.2`로 고정. `xcodebuild -resolvePackageDependencies`가 만든 변경이고 손으로 고치지 않았다. 추가된 핀은 `posthog-ios` 하나. 앱 타깃에만 링크, 테스트 호스트 앱에는 링크하지 않음 |
| 키 경로 | `ios/Config/PostHog.xcconfig`(커밋, 값 비움) → `#include? PostHog.local.xcconfig`(git 무시) → 앱 타깃 Debug/Release base configuration → `Info.plist`의 `POSTHOG_API_KEY`, `POSTHOG_HOST` → `FinalierAnalytics.Config.read` |
| 키 이동 순서 | ① 소스의 값을 스크립트로 로컬 파일에 옮김(화면·로그에 값 출력 없음) ② 시뮬레이터 Debug 빌드 후 빌드된 `Taption.app/Info.plist` 값이 소스 값과 같음을 확인(`build-02`) ③ 그 뒤 `BugReportPostHogSender.swift`의 문자열 제거. 허용 목록(`scripts/hooks/sensitive_allowlist.txt`)의 키 줄도 삭제 |
| 래퍼 | `FinalierAnalytics`(SDK 미포함): 이벤트 5종, 닫힌 화면 목록, 속성 화이트리스트, 구간, 설치 단위 무작위 ID. 싱크가 없으면 모든 함수가 조용히 반환 |
| SDK 시작 | `FinalierAnalyticsSDK.start()`를 `TaptionApp.init`에서 1회. 키 없음 → 시작 안 함 + 로그 `analytics_start_skipped reason=token_missing`. XCTest와 `AISS_…` 환경 변수가 있는 UI 테스트·자동화 실행에서도 시작 안 함 |
| SDK 설정 | 세션 리플레이, 자동 화면·생명주기·요소 수집, 기능 플래그 미리 받기, 사람 프로필, 스위즐링, 설문, 오류 자동 수집 모두 끔. GeoIP 끔. `beforeSend`가 5종 외 이벤트를 버리고 화이트리스트 밖 속성을 버림(기기 이름 `$device_name` 포함) |
| 문제 신고 | 이벤트 이름·본문 규칙·신고마다 새 ID 그대로. `app: "bokki-studio"` 추가. 키가 없는 빌드는 전송을 거부(`missingProjectKey`)하고 기존 실패 안내가 뜸 |
| 라이선스 | `PostHog-iOS-MIT.txt`(SDK MIT + 안에 든 PLCrashReporter, libwebp 고지)와 색인·도움말 오픈소스 목록 항목 |

### 지시서와 다르게 한 것

- `start()`는 래퍼가 아니라 `FinalierAnalyticsSDK`에 있다. `Taption` 폴더 소스가
  테스트 호스트 앱에도 컴파일되므로, SDK를 import하는 파일을 그 타깃에서 빼야
  "테스트 타깃에 링크하지 않음"을 지킬 수 있었다.
- **오류 자동 수집은 껐다.** 지시서는 "실제 전송된 이벤트 하나를 열어 파일
  경로가 없는지 확인하고, 있으면 끄라"고 했는데 이 세션은 실제 전송을 하지
  않았으므로 확인할 수 없었다. 확인 못 한 것은 끄는 쪽으로 했고, `error`
  이벤트(도메인·코드·타입·기능)만 보낸다.
- `build_channel`은 `debug` / `internal` / `release`(기존 `AppChannel`)이다.
  TestFlight와 App Store를 가르는 값은 지금 코드에 없어 만들지 않았다.
- `launch_ms`는 `TaptionApp.init`의 동기 구간이다. 첫 프레임까지가 아니다.

## 연결한 이벤트와 연결하지 않은 것

| 이벤트 | 연결됨 | 아직 아님 |
| --- | --- | --- |
| `app_open` | 콜드 스타트 1회(`entry`는 항상 `direct`) | `entry`의 file·recent_project·deeplink 구분 |
| `screen_view` | `home`, `editor`, `export`(프로젝트 내보내기 팝업, 영상 내보내기 팝업), `settings`, `help`, `batch_caption`, `ai_tools`(필러·무음 정리) | `timeline`, `subtitle_editor`(편집 화면 안의 영역이라 별도 진입 지점이 없음) |
| `feature_used` | `project/open`(성공·실패, 클립 수 구간), `project/save`, `export/finish`·`cancel`, `caption/auto_run`(줄 수 구간), `help/open`, `settings/change` | `project/new`·`autosave`·`close`, `import/*`, `cut/*`, `text/*`, `caption/translate`·`burn_export`, `speech/*`, `audio/*`, `export/start`, `batch/*`, `help/practice`, `settings`의 `key`·`value` |
| `error` | 내보내기 실패(백그라운드 번인, 자막 영상) | 자막 인식 실패, 파일 열기 실패(지점이 여러 곳에 흩어져 있음), AV1 변환 실패 |
| `perf` | 내보내기(한 번도 멈추지 않은 작업만 시간 포함), 자동 자막 1회 | 앱 시작은 `app_open.launch_ms`로만, 타임라인 첫 프레임은 측정 지점이 없어 안 쟀음 |

편집 핵심(컷·텍스트·오디오)은 타임라인 코어 소유 파일이라 이번에 건드리지
않았다. 다음 단계로 남긴다.

## 수용 기준 (지시서 11절)

| # | 기준 | 상태 |
| --- | --- | --- |
| 1 | `app_open` 1건 도착, 복귀 0건 | 소스·단위 테스트만(두 번째 호출 무시). **실제 도착 미확인** |
| 2 | `screen_view` 3건 | 소스·단위 테스트만. 실제 도착 미확인 |
| 3 | 내보내기 `feature_used` + `perf`, 이름 없음 | 단위 테스트로 이름·경로가 실리지 않음을 증명. 실제 도착 미확인 |
| 4 | 문제 신고가 예전과 같이 도착 | 본문·요청 단위 테스트 통과. 실제 도착 미확인 |
| 5 | 키 없는 빌드에서 SDK 안 켜짐 | 설정 읽기 단위 테스트. 키 없는 빌드 실행은 하지 않음 |
| 6 | 기존 시험 + 새 시험 3건 이상 | 아래 증거 |
| 7 | 로컬 xcconfig 무시, diff에 키 0건 | `git check-ignore` 확인, 커밋 전 `grep` 0건 |
| 8 | 매니페스트·정책 문서, 라벨 초안, 사이트 문구 | 아래 |
| 9 | 시뮬레이터와 실기기 구분 | 실기기 없음. `ACTION_ITEMS.md`에 기록 |

실제 전송(1~5의 "도착")은 대표님 PostHog 프로젝트에 이벤트를 넣는 일이라 이
세션에서 하지 않았다.

## 증거

- `build-01`: 외장 스파스 이미지의 일시적 공간 오류로 실패(코드 원인 아님).
  이미지 밴드를 미리 늘린 뒤 `build-02` 성공. 빌드된 Info.plist의 키가 소스 값과
  같음(값은 기록하지 않음).
- 단위 테스트 실행 기록과 실패 주입 결과는 이 파일 끝 "테스트 실행"에 적는다.
- `audit_external_ai_subtitle_review_policy.py` 통과.
  `audit_paid_public_release_surface.py`, `audit_device_surface_release_scope.py`는
  이 변경과 무관한 기존 사유(App Store 문구 토큰, 기기 범위)로 실패 상태 그대로.

## 현재 문구와의 충돌

"미디어가 기기를 떠나지 않는다"와는 **충돌하지 않는다**: 미디어·자막·파일
이름은 보내지 않는다. 충돌하는 것은 "아무것도 보내지 않는다"는 쪽이다.

| 위치 | 현재 문구 | 충돌 |
| --- | --- | --- |
| 심사 노트 (`AppStoreProductPageCopy.swift` 66행) | "Diagnostics stay on the device unless the user chooses to send a problem report" | 사용 이벤트는 묻지 않고 나간다. 문장 수정 필요 |
| 소스의 `privacyLabel` (13행) | `Data Not Collected` | 이미 실제 라벨과 다름. 더 벌어짐 |
| 앱 문구 `settings.json` 1744행 | "Nothing leaves the device until you agree and choose Send or Share File." | 문제 신고 문맥이지만 문장만 보면 틀리게 됨. 수정 여부는 대표님 결정 |
| 공개 페이지 `bokkiyaw-site` `/privacy/studio/` | 지시서에 따르면 "분석·사용 추적 없음" | 틀리게 됨. **사이트 문구 갱신 필요(비야가 별도 지시서로 올림)** |
| App Store 설명 "Media stays on the device." | | 충돌 없음 |

이 세션은 위 문구, App Store Connect, 라벨, 사이트를 고치지 않았다.

## ASC 라벨 초안 (대표님이 웹에서 입력)

이 변경이 든 빌드를 제출하기 전에:

1. App Privacy → 데이터 유형 추가: **사용 데이터 → 제품 상호작용(Product
   Interaction)**. 목적: 분석, 앱 기능. 사용자와 연결: 아니요. 추적: 아니요.
2. 기존 **진단(충돌 데이터, 성능 데이터, 기타 진단 데이터)** 의 목적에 **분석**
   추가. 연결·추적은 그대로 아니요.
3. 식별자 항목: 설치 단위 무작위 ID를 쓴다. Apple 분류의 "기기 ID"에 해당하는지
   는 대표님 판단 사항이다(광고 ID·IDFV는 쓰지 않음).
4. 심사 노트의 "Diagnostics stay on the device unless…" 문장을 "익명 사용
   통계(화면·기능·오류 종류·소요 시간)를 보내며 미디어·자막·파일 이름은 보내지
   않는다"는 내용으로 교체.
5. 개인정보 처리방침 URL의 페이지 문구 갱신(사이트 저장소).
6. PostHog 프로젝트의 "Anonymize IPs" 설정(기존 `W7` 항목). 앱은 GeoIP를 끄고
   보내지만 IP 저장 여부는 콘솔 설정이다.

## 남은 게이트

- 대표님: 릴리스를 빌드하는 체크아웃마다 `ios/Config/PostHog.local.xcconfig`에
  키를 넣는다. **없으면 그 빌드는 분석이 꺼지고 문제 신고도 보낼 수 없다.**
  현재 이 파일은 작업 트리(`/Volumes/TaptionScratch2/KAO1125A01/wt`)에만 있다.
- 대표님: 이력에 남은 키의 회전 여부(다른 앱이 같은 키를 씀). 세션은 회전하지 않음.
- 사용 통계 스위치: 결정·구현됨(아래 "후속 (2026-12-08 대표님 결정)").
- 실기기 1회: 수용 기준 1~5의 실제 도착 확인.
- 다음 단계: 연결하지 않은 이벤트(위 표).

## 테스트 실행 (시뮬레이터 `claude-ipad`, Debug, 2026-12-08)

선택: `FinalierAnalyticsTests`, `BugReportShareTests`,
`TaptionArchitectureBoundaryTests`, `TaptionRefactoringBoundaryTests`,
`PrivacyPermissionCopyTests`, `HelpContentTests`, `AppStoreProductPageCopyTests`.

| 실행 | 결과 |
| --- | --- |
| `unit-01` | 컴파일 실패(내 편집 오류, 수정) |
| `unit-02`, `unit-03` | 66건 중 1건 실패: 오픈소스 고지 개수 13 → 14 기대값 미갱신(수정) |
| `unit-04` | 66건, 7개 스위트 통과 |
| `nofix-01` | 화이트리스트와 닫힌 값 검사를 끄면 `onlyAllowlistedClosedValuesSurvive()`, `eventsCarryTheSharedSchemaAndNoUserText()` 실패(5건): 파일 이름·경로가 이벤트에 실림 |
| `unit-05` | 되돌린 뒤 66건 통과 |

새 테스트 8건: 키 없음 → 설정 없음·무전송, XCTest·자동화에서 SDK 꺼짐, 세션
리플레이·자동 수집 꺼짐, 화이트리스트, 공통 스키마와 사용자 텍스트 없음,
설치 ID, 구간, 키 없는 빌드의 문제 신고 거부.

## 후속 (2026-12-08 대표님 결정: 끄는 스위치 넣고 병합)

- 설정 > 시스템 > "익명 사용 통계 보내기"(`toggle.settings.usage_statistics`),
  기본 켜짐. 값은 `finalier_analytics_usage_opt_out`(없으면 켜짐)에 저장한다.
- 끄면 `FinalierAnalytics.capture`가 그 자리에서 막고 SDK에 `optOut()`을, 켜면
  `optIn()`을 부른다. 시작할 때도 저장값으로 SDK를 맞춘다.
- 문제 신고는 `BugReportPostHogSender`가 따로 보내므로 스위치와 무관하다.
- 문구: 영어·한국어 추가. 문제 신고 안내의 "Nothing leaves the device until…"
  문장은 "This report is sent only after you agree and choose Send or Share
  File."(한국어 "이 신고 자료는 동의하고 보내기나 파일 공유를 누른 뒤에만
  전송됩니다.")로 바꿨다.
- 릴리스 사전 검사: `ios/Scripts/check_posthog_local_key.sh`를
  `testflight_preflight.sh`(게이트 `posthog_key`, exit 10)와
  `archive_testflight.sh`가 부른다. 키 값은 출력하지 않는다. 파일 없음(1),
  값 없음(2), 있음(0)을 임시 파일로 확인했다.
- App Store Connect 변경 목록 최종본: `asc-changes.md`.
- 테스트(시뮬레이터 `claude-ipad`): `unit-06` 70건 7개 스위트 통과(스위치 4건
  추가: 기본 켜짐과 저장 유지, 끄면 0건·켜면 재개, 꺼진 채 시작하면 app_open도
  없음, 문제 신고는 스위치와 무관). `nofix-02`(스위치 가드 제거): 2개 테스트
  3건 실패. 복구 뒤 diff 해시 동일.
- 하지 않은 것: 설정 화면의 스위치를 누르는 UI 테스트, SDK `optOut()` 뒤 실제
  네트워크 전송이 없는지의 실기기 확인(테스트 호스트는 SDK를 링크하지 않음).
