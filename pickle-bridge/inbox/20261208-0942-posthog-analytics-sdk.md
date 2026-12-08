---
id: 20261208-0942-posthog-analytics-sdk
created_at: 2026-12-08T09:42+09:00
status: pending
title: PostHog SDK를 붙여 사용 이벤트·오류·성능을 익명으로 — 그리고 하드코딩된 프로젝트 키를 로컬 xcconfig로
from: 비야
basis: 대표 직접 지시 (2026-12-08 오전) — 「우리 복희 엔코더를 비롯한 모든 개발 중인 앱에 포스트혹을 다 연결을 해서 사용자 패턴이나 로그나 오류나 이런 거 다 받았으면 좋겠는데」 / 같은 지시 「전부 브릿지에 추가해 줘」
---

## 0. 한 줄 요약

FINALiER는 지금 **문제 신고 한 종류**(`bug_report_submitted`)만 PostHog로 보냅니다(SDK 없이 HTTP). 이번에는 ① **PostHog iOS SDK를 SPM으로 추가**하고, ② 얇은 래퍼 `FinalierAnalytics` 하나로 **앱 시작·화면 진입·핵심 기능 사용·오류·성능**을 익명으로 보내고, ③ 지금 `BugReportPostHogSender.swift`에 **소스로 하드코딩된 프로젝트 키를 로컬 xcconfig로 옮깁니다**(공개 저장소 규칙). 영상·자막·파일 이름·프로젝트 이름은 어디에도 싣지 않습니다.

## 1. 근거와 경계

- 근거는 **2026-12-08 대표 직접 지시**입니다. 이 지시는 2026-11-28~12-04에 만든 「문제 신고만 PostHog로」 흐름을 **없애지 않고 넓힙니다**.
- 이 저장소 `AGENTS.md`는 「App Store Connect 변경(가격·메타데이터·개인정보 라벨·심사 연락)은 대표가 직접 넣는다」고 정합니다. 그래서 이 지시는 **ASC를 건드리지 않습니다**(8절은 초안만).
- `AGENTS.md` 「Nothing that identifies or authenticates an account goes to GitHub (owner, 2026-12-08): no API key, token or password」가 이번 키 이동의 근거입니다. **키 값을 이 문서·회신·커밋에 쓰지 않습니다.**

## 2. 지금 저장소에서 확인한 사실 (2026-12-08 09:45, `origin/main` `278cffd`)

| 곳 | 지금 있는 것 | 이번에 볼 점 |
|---|---|---|
| `ios/Taption/Core/Common/Diagnostics/BugReportPostHogSender.swift` | `BugReportPostHogPolicy`: `captureURL = https://us.i.posthog.com/i/v0/e/`, **`projectAPIKey`가 소스 문자열로 하드코딩**, `eventName = "bug_report_submitted"`, `maximumReportTextByteCount = 600_000`. 본문: `api_key`·`event`·`distinct_id`(신고마다 새 UUID)·`$process_person_profile: false`·환경 속성 | ① 키를 **Bundle에서 읽게** 바꾼다 ② 이벤트 이름·본문 규칙은 유지 ③ 여기에 `app: "bokki-studio"`를 더한다 |
| `ios/TaptionTests/UI/BugReportShareTests.swift` | 신고 본문·전송 시험 | **깨뜨리지 않는다.** 키를 주입식으로 바꾸면서 시험에 가짜 키를 넘기게 한다 |
| `ios/Taption/PrivacyInfo.xcprivacy` | `CrashData`·`PerformanceData`·`OtherDiagnosticData`를 **앱 기능** 목적으로, 신원 비연결·추적 아님 | 목적에 **분석**을 더한다(8절) |
| `ios/taption.xcodeproj/project.pbxproj` | SPM: `pointfreeco/swift-snapshot-testing`·`FluidInference/FluidAudio` 두 개. `IPHONEOS_DEPLOYMENT_TARGET = 18.0`, `PRODUCT_BUNDLE_IDENTIFIER = com.taption.studio`, `MARKETING_VERSION = 00.03.80` | SDK를 세 번째로 추가. **xcconfig base configuration은 지금 없음** |
| `ios/Taption/Info.plist` | 앱 Info.plist 하나(문서 형식·`CFBundleDocumentTypes` 등) | 키를 `$(POSTHOG_API_KEY)`로 받는 자리를 여기 둔다 |
| `ios/Config/` | `AppStoreConnect.json`(Issuer/Key ID, 비밀 아님)·`ExportOptions.AppStoreConnect.plist`·테스트 플랜·`local_test_fixtures.env` | **설정이 모이는 자리** — 여기에 `PostHog.xcconfig`를 둔다 |
| `.gitignore`(루트, 있음) | `Reports/`·`**/xcuserdata`·`*.p8`·`private_keys/`·`ios/.env` 등 | `ios/Config/PostHog.local.xcconfig`를 **한 줄 더한다** |
| `ios/Taption/Core/Release/Export`·`UX/Release` | 내보내기(FCPXML·번인·배치·AV1), 자막·화자·번역·TTS·오디오 개선이 기능으로 있음 | 5절 이벤트 목록의 근거 |
| 저장소 규칙 | 요청 ID 10자리 → `ios/Reports/<ID>/result.md`, `docs/planning_queue/ACTION_ITEMS.md` 갱신, `ios/Scripts/build_lock.sh`, 공개 저장소(`scripts/hooks/check_sensitive.sh`), 커밋·푸시는 요청 시 | 문서·시험을 이 형식에 맞춘다 |

- 같은 조직의 다른 BOKKI 앱(Encoder·CAM)은 **PostHog SDK 3.59.3 이상 + Logs**를 이미 씁니다. 버전을 맞춰 주십시오(`from: "3.59.3"`).

## 3. 붙이는 방법

### 3.1 SDK와 키

1. SPM에 `https://github.com/PostHog/posthog-ios.git`(up to next major, 최소 3.59.3)을 더하고 앱 target에 `PostHog` 제품을 링크합니다. **테스트 target에는 링크하지 않습니다**(시험 중 SDK가 뜨면 안 됨).
2. `ios/Config/PostHog.xcconfig`(커밋) — 값은 비웁니다:
   ```
   // PostHog 프로젝트 키. 값은 로컬 파일에만 둔다(공개 저장소). 비어 있으면 SDK를 켜지 않는다.
   POSTHOG_HOST = us.i.posthog.com
   POSTHOG_API_KEY =
   #include? "PostHog.local.xcconfig"
   ```
3. `ios/Config/PostHog.local.xcconfig`(무시 대상) — 대표가 값을 넣습니다. `.gitignore`에 `ios/Config/PostHog.local.xcconfig`를 추가합니다.
4. 앱 target의 Debug/Release **base configuration**을 위 xcconfig로 잡고, `ios/Taption/Info.plist`에 `POSTHOG_API_KEY`·`POSTHOG_HOST`를 `$(…)`로 넣습니다.
5. 읽는 쪽(`FinalierAnalytics.config`)은 `Bundle.main.object(forInfoDictionaryKey:)`로 읽고 **빈 값·`$(`가 남은 값은 없는 것으로** 봅니다. 없으면 SDK를 켜지 않고 모든 이벤트 함수가 조용히 반환합니다.

> **키 이동 순서를 반드시 지키십시오.** ① 대표(또는 세션)가 `PostHog.local.xcconfig`에 지금 소스에 있는 값을 **옮겨 적는다** → ② 빌드해서 `Info.plist`의 값이 실제로 들어갔는지 확인한다(`plutil -p`) → ③ 그 뒤에 `BugReportPostHogSender.swift`의 하드코딩 문자열을 지우고 Bundle에서 읽게 바꾼다. **로컬 값 없이 지우면 출시된 FINALiER의 문제 신고 전송이 꺼집니다.** 값을 넣을 수 없으면 ③을 하지 말고, 그 사실을 회신에 「대표가 값을 넣어야 신고 전송이 다시 켜진다」로 남기십시오.
> 이력에 이미 올라간 키의 **회전 여부는 대표가 정합니다** — 세션이 PostHog 콘솔에서 키를 회전하지 마십시오(다른 앱이 같은 키를 씁니다).

### 3.2 래퍼

새 파일 `ios/Taption/Core/Common/Diagnostics/FinalierAnalytics.swift`:

```swift
/// 사용 흐름 이벤트(PHG1208A01). SDK는 앱 시작 때 한 번만 켠다. 자동 화면·생명주기 수집은 끄고, 화면 이름은
/// 이 파일의 닫힌 목록에서만 고른다. 영상·자막·파일 이름·프로젝트 이름은 속성에 넣지 않는다.
enum FinalierAnalytics {
    enum Screen: String { case home, editor, timeline, subtitle_editor, export, settings,
                               help, batch_caption, ai_tools }
    static func start()                      // 앱 init에서 1회
    static func screen(_ s: Screen, from: Screen?)
    static func feature(_ f: String, _ action: String, result: String, _ extra: [String: Any] = [:])
    static func error(_ error: Error, feature: String)
    static func perf(_ operation: String, ms: Int, _ extra: [String: Any] = [:])
    static func capture(_ event: String, _ props: [String: Any])   // 내부용
}
```

SDK 설정(다른 BOKKI 앱과 같은 값):

```swift
let config = PostHogConfig(projectToken: token, host: "https://us.i.posthog.com")
config.captureScreenViews = false            // 화면 이름은 우리가 정한다
config.captureApplicationLifecycleEvents = false   // app_open을 직접 보낸다
config.captureElementInteractions = false    // iOS
config.sessionReplay = false                 // 세션 리플레이 금지(영상 편집 화면이 그대로 담긴다)
config.preloadFeatureFlags = false
config.personProfiles = .never
config.setBeforeSend { /* 7절 화이트리스트를 통과한 이벤트만 */ }
```

- `PostHogSDK.shared.setup(config)`는 **앱 `init`에서 1회**. XCTest에서는 켜지 않습니다(`ProcessInfo.env["XCTestConfigurationFilePath"]`).
- 시험은 `FinalierAnalytics.capture`를 가로채는 **recorder sink**로 합니다(SDK 없이도 시험 가능하게).

## 4. 공통 스키마 (다른 BOKKI 앱과 같은 이름·같은 속성)

앱을 가르는 값은 **`app` 속성**입니다. 이벤트 이름에 앱 접두사를 붙이지 않습니다.

| 이벤트 | 언제 | 필수 속성 |
|---|---|---|
| `app_open` | 콜드 스타트로 처음 전면 | `launch_ms`, `is_first_open`, `build_channel`, `entry`(direct·file·recent_project·deeplink) |
| `screen_view` | 화면이 처음 보임 | `screen`, `from_screen`, `stay_ms` |
| `feature_used` | 기능이 끝남 | `feature`, `action`, `result`(ok·fail·cancel), `value_bucket` |
| `error` | 사용자에게 실패가 보임 | `error_domain`, `error_code`, `error_type`, `feature` |
| `perf` | 오래 걸리는 작업이 끝남 | `operation`, `duration_ms`, `size_bucket`, `result` |

모든 이벤트: `app: "bokki-studio"`, `schema: 1`, `app_version`, `build`, `build_channel`, `locale`, `$process_person_profile: false`. `distinct_id`는 **설치 단위 무작위 UUID**(UserDefaults `finalier_analytics_install_id`, IDFV·IDFA 금지).

- **이미 있는 `bug_report_submitted`는 이름·본문 규칙을 그대로 두고 `app` 속성만 더합니다.** 신고마다 새 무작위 `distinct_id`를 쓰는 지금 규칙도 유지합니다(신고끼리 이어 붙이지 않음).

## 5. 이 앱에서 보낼 이벤트 (닫힌 목록)

### `screen_view.screen`
`home` · `editor` · `timeline` · `subtitle_editor` · `export` · `settings` · `help` · `batch_caption` · `ai_tools`

### `feature_used.feature` / `action`
| feature | action | 비고 |
|---|---|---|
| `project` | `new`·`open`·`save`·`autosave`·`close` | `value_bucket`=클립 수 구간 |
| `import` | `media`·`audio`·`project_file` | `value_bucket`=파일 수 구간 |
| `cut` | `split`·`trim`·`delete`·`join`·`transition_add` | — |
| `text` | `add`·`edit`·`style_change` | 자막 **본문 금지** |
| `caption` | `auto_run`·`translate`·`burn_export` | `value_bucket`=줄 수 구간 |
| `speech` | `transcribe`·`tts_generate`·`speaker_split` | — |
| `audio` | `enhance`·`ducking`·`volume_change` | — |
| `export` | `start`·`cancel`·`finish` | `size_bucket`·`duration_bucket`, `codec` |
| `batch` | `start`·`finish` | `value_bucket`=작업 수 |
| `help` | `open`·`practice` | `page` |
| `settings` | `change` | `key`=설정 이름(닫힌 목록), `value`=선택지 이름 |

- `codec`·`resolution`·`duration_bucket`은 **이미 코드에 있는 구간 나누기**(`TaptionCoreEngine`의 해상도·코덱 표현)를 재사용하고, 새로 만들지 마십시오.

## 6. 오류·성능

- **오류**: ① 지금의 **문제 신고**(사용자가 직접 보냄)는 그대로. ② 그와 별개로 **사용자에게 실패가 보이는 지점**(내보내기 실패, 자막 인식 실패, 파일 열기 실패, AV1 변환 실패)에서 `error`를 한 건 보냅니다 — `error_domain`·`error_code`·`error_type`·`feature`만. **`localizedDescription`은 넣지 않습니다**(파일 이름이 섞임).
- PostHog Error Tracking을 쓸지: `errorTrackingConfig.autoCapture`를 **켜는 쪽을 기본으로 하되**, DEBUG 빌드에서 실제로 전송된 이벤트 하나를 열어 **파일 경로·파일 이름·사용자 텍스트가 없는지** 확인하고, 있으면 끄고 `error` 이벤트만 씁니다. 어느 쪽을 택했는지 회신에 근거와 함께 적으십시오.
- **성능**: `perf`로 ① 앱 시작 ② **내보내기 1건**(`duration_ms`, `duration_bucket`=영상 길이, `size_bucket`=출력 크기) ③ 자동 자막 1회 ④ 타임라인 첫 프레임. 측정 지점이 없는 항목은 빼고 「안 쟀음」으로 적습니다.

## 7. 개인정보 경계

**절대 넣지 않는 것**: 영상·음악·자막의 **내용**, 파일 이름·경로·URL, 프로젝트 이름, 사용자가 쓴 자막·제목·메모 텍스트, 화자의 이름, 얼굴·사진, 위치, 연락처.
- 세션 리플레이는 **끕니다**(편집 화면에 영상이 그대로 담기므로).
- 자유 입력이 속성에 닿는 곳은 **프로젝트 이름·자막 본문·TTS 문장** 셋입니다. 셋 다 **길이 구간만** 넣고 본문은 넣지 않습니다.
- `setBeforeSend`에서 **허용 키 화이트리스트**를 통과한 속성만 남깁니다(모르는 키는 버림 — 파일 경로가 딸려 가는 사고를 막는 마지막 방어선).
- 사람 프로필을 만들지 않습니다(`personProfiles = .never`). 광고 ID를 쓰지 않습니다.

## 8. 문서·라벨·사이트 (같은 커밋)

1. **`ios/Taption/PrivacyInfo.xcprivacy`**: `CrashData`·`PerformanceData`·`OtherDiagnosticData`의 목적 배열에 `NSPrivacyCollectedDataTypePurposeAnalytics`를 더합니다(앱 기능 + 분석). `ProductInteraction`을 **새로 신고**합니다(화면·기능 이벤트 = 제품 상호작용, 신원 비연결·추적 아님·목적 앱 기능 + 분석).
2. **`docs/product_behavior/` 계열 정책 문서**: 「진단만 보낸다」고 적힌 줄이 있으면 「진단 + 사용 흐름(익명)」으로 고칩니다. 어느 문서를 고쳤는지 회신에 적으십시오(한 곳만 고치고 나머지는 그 문서를 가리키게).
3. **`docs/planning_queue/ACTION_ITEMS.md`**: 남은 게이트(대표가 키를 로컬 파일에 넣기, 실기기 1회 확인, ASC 라벨 초안 검토)를 한 줄씩.
4. **App Store 개인정보 라벨**: 지금 라벨과 새 수집 항목이 어긋나는 부분을 **읽어서 초안만** 회신에 적습니다. **ASC는 고치지 않습니다**(대표 몫).
5. **`bokkiyaw-site`의 `/privacy/studio/`**: 지금 「분석·사용 추적 없음 / no analytics」로 적혀 있어 **틀리게 됩니다**. 다른 저장소이므로 이 세션에서 고치지 말고, 회신에 「사이트 문구 갱신 필요(비야가 별도 지시서로 올림)」을 한 줄 적으십시오.

## 9. 비용·샘플링

- BOKKI 앱들은 **같은 PostHog 프로젝트 하나**(미국 리전)를 씁니다. 모든 이벤트에 `app: "bokki-studio"`가 반드시 붙어야 합니다.
- 무료 범위(스타트업 크레딧 + 제품별 월 한도) **안에서만**. 유료 전환·한도 상향·결제 금지.
- 샘플링: 이벤트 100%, 세션 리플레이 0%. `screen_view`가 월 20만 건을 넘으면 그때만 50%로 낮추고 회신에 적습니다.

## 10. 하지 말 것

- 키 값을 문서·커밋·로그·회신·시험에 쓰지 않습니다. **로컬 값이 준비되기 전에 소스의 키를 지우지 않습니다**(3.1절 순서).
- PostHog 콘솔에서 키를 회전·삭제하지 않습니다(다른 앱이 같은 키를 씀 — 대표 판단).
- ASC(가격·메타데이터·개인정보 라벨·심사)를 건드리지 않습니다.
- 세션 리플레이를 켜지 않습니다. 자동 화면 수집을 켜지 않습니다.
- 영상·자막·파일 이름·프로젝트 이름을 속성에 넣지 않습니다.
- `BugReportShareTests`·기존 시험을 깨뜨리지 않습니다. 다른 세션의 미커밋 변경을 건드리지 않습니다.
- TestFlight 업로드·배포를 하지 않습니다(대표가 시킬 때만).

## 11. 확인 기준 (이것이 되면 끝)

1. 앱을 켜면 키가 있는 빌드에서 `app_open` 1건이 PostHog에 도착하고, 백그라운드 복귀에는 0건이다.
2. 홈 → 프로젝트 열기 → 내보내기 화면 이동이 `screen_view` 3건(`home`→`editor`→`export`)으로 도착한다.
3. 내보내기 1건을 끝내면 `feature_used`(`export`/`finish`/`ok`)와 `perf`(`export`)가 도착하고 **파일 이름·프로젝트 이름이 없다**.
4. 문제 신고 1건이 **예전과 똑같이** 도착한다(`bug_report_submitted`, 신고마다 새 distinct_id, `app` 속성 추가).
5. 키가 없는 빌드에서 SDK가 켜지지 않고 앱이 정상 동작한다(로그에 「token 없음」 1줄).
6. `BugReportShareTests`와 관련 시험이 통과하고, 새 래퍼 시험 최소 3건(키 없음 → 무전송, 화이트리스트 통과, 세션 리플레이 꺼짐 확인).
7. `.gitignore`에 로컬 xcconfig가 들어가고 `git status`에서 그 파일이 **보이지 않는다**. 커밋 diff에 `phc_` 문자열이 **0건**이다(`grep -n 'phc_'`).
8. `PrivacyInfo.xcprivacy`·정책 문서가 8절대로 바뀌었고, 회신에 「ASC 라벨 초안」과 「사이트 문구 필요」가 각각 한 줄 있다.
9. 시뮬레이터와 실기기 결과를 나눠 적었다. 실기기 확인이 남으면 `docs/planning_queue/ACTION_ITEMS.md`에 한 줄.

## 12. 참고

- `pickle-bridge/README.md`, `AGENTS.md`(요청 ID·`ios/Reports/`·`build_lock.sh`·공개 저장소 규칙)
- `ios/Taption/Core/Common/Diagnostics/BugReportPostHogSender.swift`, `ios/TaptionTests/UI/BugReportShareTests.swift`
- 같은 조직의 선례: `taption-encoder`의 `TaptionEncoder/Core/Diagnostics/ProductAnalytics.swift`, `BOKKI-CAM`의 `ShotGuide/ProductDiagnostics.swift` (SDK 설정·리다크터·시험 대체 sink 방식)
- `pickle-bridge/done/2026-12-04-resub1204-review-notes.md` — 개인정보 라벨을 맞춘 전례

---

## 클로드 코드 중간 회신 (2026-12-08)

구현·시뮬레이터 테스트·초안 PR까지 했습니다. main 병합은 대표님 확인 뒤로 두었고
지시서는 inbox에 `status: pending`으로 둡니다. 상세: `ios/Reports/PHG1208A01/result.md`.

- SDK `posthog-ios` 3.98.2 고정(요구 3.59.3 이상), 앱 타깃에만 링크.
- 키 이동은 순서대로 했습니다: 로컬 xcconfig에 옮김 → 빌드된 Info.plist 값 확인 →
  소스 문자열 제거. 허용 목록의 키 줄도 지웠습니다. 키 회전은 하지 않았습니다.
- 세션 리플레이·자동 화면·생명주기·요소 수집·사람 프로필·오류 자동 수집 꺼짐.
  오류 자동 수집은 실제 전송 이벤트를 열어 볼 수 없어 끄는 쪽으로 했습니다.
- 연결한 이벤트와 아직 연결하지 않은 이벤트(컷·텍스트·오디오·가져오기 등)는 결과
  문서의 표에 있습니다.
- 테스트: 66건 통과, 화이트리스트를 끄면 실패함을 확인.
- 실제 PostHog 도착(확인 기준 1~5)은 이 세션에서 확인하지 않았습니다. 실기기 1회 필요.
- **ASC 라벨 초안**: "제품 상호작용(분석·앱 기능, 연결 안 함, 추적 아님)" 추가, 진단
  3종 목적에 분석 추가, 심사 노트의 "Diagnostics stay on the device unless…" 문장 교체.
- **사이트 문구 갱신 필요(비야가 별도 지시서로 올림)**: `/privacy/studio/`의 "분석·사용
  추적 없음".
- 대표님이 할 일: 릴리스를 빌드하는 체크아웃에 `ios/Config/PostHog.local.xcconfig`를
  두기(없으면 분석이 꺼지고 문제 신고도 전송되지 않음).

### 추가 (2026-12-08, 대표님 결정 "끄는 스위치 넣고 병합")

- 설정 > 시스템에 "익명 사용 통계 보내기" 스위치(기본 켜짐). 끄면 즉시 전송 중단,
  재시작 후에도 유지, 다시 켜면 재개. 문제 신고는 스위치와 무관.
- 문제 신고 안내 문장을 신고에 한정되게 고침. 영어·한국어 문구 추가.
- 키 파일 없이 TestFlight 빌드를 돌리면 사전 검사와 아카이브 스크립트가 멈춤.
- 대표님이 App Store Connect에서 바꿀 항목 최종본: `ios/Reports/PHG1208A01/asc-changes.md`.
- 테스트 70건 통과, 스위치 가드를 빼면 실패함을 확인. main 병합.
- 남은 것(그래서 inbox 유지): 실기기에서 실제 도착과 스위치 끈 뒤 미도착 확인,
  ASC 라벨·심사 노트·처리방침 변경(대표님), 연결하지 않은 편집 이벤트.
