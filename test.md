# ALL922P002 — 후보 00.02.37 (241) 현재 게이트 (2026-09-23)

- Xcode 27에서 `Taption Tests` 실기기 빌드·설치가 완료됐다. 일반 재생 경로를 실제 UI와 맞춘 현재 세션 `33CA6B40-E680-4D19-93C8-F9A6509AA98D`의 120 Hz iPad 측정은 30 fps observer, 영상 드롭 0건, CPU p95 `64.2%`였다. `ios/Reports/ALL922P002/retained-engine-240-r8-normal-playback/`에 원본·현재 세션 로그가 있다.
- 같은 하네스가 편집 선택 유지 재생을 일반 화면에서 강제했던 이전 측정은 CPU p95 `129.2%`였다. 하네스 경로만 실제 일반 재생과 일치시켰다. 분석기는 누적 과거 세션을 섞어 읽었고 AVPlayer time-observer 간격을 16.7 ms 표시 프레임 예산과 비교했다. 현재 세션만 분석하도록 수정했고 기본 표시 프레임 판정은 제거했다. 스크립트 검사 8/8 통과, 현재 세션 분석 실패 0건이다. 실화면 표시 지연과 편집 중 재생 CPU는 별도 OPEN이다.
- 음성 필터 기본 강도 지속 잡음 수치 24/24, Photos/Files PCM 동일성 42/42, 20초 메뉴 Photos/Files 각 12/12, 합성 1,250초 Photos 결합 필터 완료·peak RSS 약 328 MB, WebM/Opus checkpoint/resume/assembly 2/2는 후보 240 또는 시뮬레이터 증거이며 후보 241의 사용자 원본 관찰과 구분한다. 자세한 증거는 `ios/Reports/ALL922P002/`와 `ios/Reports/NSF922V001/`에 있다.
- 커밋·푸시 `main@dd83191b81b659cb7b530ae4ae49f6c778a3a40f`에서 Xcode 27 Debug/Release archive·IPA export가 성공했다. iPad developer install/launch readback은 `com.taption.studio / 00.02.37 / 241`, 실행 파일 SHA-256은 `06438eef758ade587332f75731609536d5b1ef11d6e7b3834a100b99d42717cc`다. IPA SHA-256은 `f3fb2c154732d995e7363bdf6aa49d3d07d7da84e550ef185c8e151c62404467`; embedded profile은 Store 배포형으로 `get-task-allow=false`, `beta-reports-active=true`다. 빌드·설치·archive·upload 로그는 `ios/Reports/ALL922P002/`에 있다.
- Delivery `2a6d9ecd-92fd-448d-a1fb-8ce926c888ab`은 App Store Connect `VALID`/`INTERNAL_ONLY`다. `Internal` 그룹의 65개 빌드 중 241 노출·테스터 1명을 API로 확인했다(`ios/Reports/ALL922P002/asc-readback-241-before-assign.json`). iPad TestFlight 실제 화면도 `00.02.37 (241)`의 `설치` 버튼을 표시한다(`ios/Reports/ALL922P002/ipad-testflight-241-screen.png`). 현재 기기에는 developer install이 있으므로 TestFlight 출처 설치 완료로 판정하지 않는다.
- **OPEN**: iPad TestFlight의 `설치` 탭 후 설치 출처·버전 readback·실행, 사용자 원본 Photos 프로젝트, 동등 음량 청취 판정, 편집 중 재생 CPU/실화면 지연, 백그라운드·44.1 kHz A/V 콘텐츠·Mac 복구본·발열 상태 물리 게이트.

---

# IOS927A001 · REV927A002 · VAD922U240 · VAD922P240 — 후보 239 검증 (2026-09-22)

- Xcode 27.0 build 27A266a 호환 설정으로 `00.02.35 (239)`을 빌드해 iPad Pro `00008112-000964980E45401E`에 무선 설치·실행했다. 기기 readback은 `com.taption.studio` / `00.02.35` / `239`, 최종 Debug 실행 파일 SHA-256은 `61e49a048097e41c4ed57e844358cf5bbafa5d5f15eec4647066f0f9d183acea`다(`ios/Reports/IOS927A001-device-install-239.log`, `ios/Reports/IOS927A001-device-launch-239.log`).
- 최종 집중 시뮬레이터 검증은 선택된 92개 중 88개 통과, 실패 0개, 미제공 미디어 fixture 4개 skip이다(`ios/Reports/REV927A002-focused-r3.xcresult`). 음성 필터 지연 실행, WebRTC APM `0=끔` 단일 설정, legacy 비활성 설정 이관, 파생 오디오 재사용, stale 적용 의도 해제, 결합 자동 자막과 스크럽 hot path를 포함한다.
- clean `main` `48a145a60245509040ac83fd7d4ec16ef7063a20`의 Release archive와 App Store 배포 IPA export가 성공했다. archive/IPA는 `com.taption.studio` / `00.02.35` / `239`와 `main@48a145a60245` provenance가 일치하며 IPA SHA-256은 `16163f723ea25a3f676b55c2555d6ef26e1cdc2fbe66a539cd303b3c5e52c2c2`다.
- Delivery `3fba9461-c476-4fb2-95e6-f2ed1d437efa`는 `VALID` / `INTERNAL_ONLY`다. API와 App Store Connect 브라우저는 `Internal` 그룹의 64개 빌드 중 `00.02.35 (239)`를 최상단 `테스트 중`으로 표시하고 테스터 1명을 노출한다(`ios/Reports/TFL927A006/`).
- iPad TestFlight 클라이언트에도 Taption Studio `00.02.35 (239)`와 `설치`가 표시됐다. 현재 기기 앱은 개발 서명 239이고 브라우저 테스터 행의 마지막 TestFlight 설치는 236이므로, TestFlight 출처 설치·실행 readback은 아직 OPEN이다. 다른 앱인 Taption Plan의 위치 권한 창이 TestFlight 설치 버튼을 덮고 있어 대표님이 해당 권한을 선택한 뒤 진행해야 한다.
- 30분·300클립·1,000자막·2,000행 실기기 전후 측정에서 D3 스케일별 동기 입력 p95 초과는 `2/44 → 0/44`, 최악 p95는 `6.84 → 3.54 ms`로 줄었다. H1/H2 동기 입력 p95는 각각 `1.81 → 1.39 ms`, `2.15 → 1.39 ms`이며 열 상태는 nominal이었다(`ios/Reports/VAD922P240/device-239/performance-comparison.md`).
- iPad 물리 패널은 최대 120 Hz다. 표시 세대 D3 최악 p95는 `385.02 → 254.57 ms`, 0% 줌 p95는 `22.67 → 10.14 ms`로 줄었지만 240 Hz 표시 경계는 44/44 스케일에서 계속 실패한다. 따라서 동기 입력 Tier A는 PASS, 표시 Tier B와 수동 photon 판정은 OPEN으로 분리한다.
- 실기기 UI 재시도 두 번 모두 iPadOS가 `XCTest 앱을 사용하려면 iPad 암호 입력` 창을 띄운 채 automation mode 활성화가 60초 안에 끝나지 않아 제품 selector는 0개 실행됐다(`ios/Reports/REV927A002-ipad-ui.xcresult`, `ios/Reports/REV927A002-ipad-ui-r2.xcresult`). 다음 실행 중 기기 암호 승인을 완료한 뒤 `testPhysicalDeviceWebRTCAPMNoiseSuppressionVAD`, `testPhotosProjectCanApplyVoiceFilter`, `testCombinedCutAnalysisKeepsPlaybackAdvancing`를 재실행해야 한다.
- **남은 실기기 게이트**: 실제 Photos 프로젝트에서 적용 토글만 누르면 처리가 시작되지 않는지, `VAD 시작`/`모두 시작`에서만 완료되는지, 재적용·재열기·재생 연속성 및 peak footprint를 확인한다.

---

# VAD921D001 · VAD921C001 — 음성 필터 검증

- 시뮬레이터 최종 53/53 통과, 스킵 0. Photos UI 적용 완료, 20초 27개 출력의 기존 PCM 일치, Files/Photos 1,250초 처리와 저장 해시 메모리 누적 보완 증거는 `ios/Reports/VAD921D001/simulator-validation/report.md`가 소유한다.
- **남은 실기기 게이트**: 신규 후보 설치 후 대표님 원본 크래시 프로젝트에서 완료·Off/재적용·재열기·재생 연속성과 peak footprint를 확인한다. 시뮬레이터 PASS로 이 게이트를 완료 처리하지 않는다.

---

# ALL921A001 · AEF921C001 · PLY921A001 — 후보 236 검증 (2026-09-21)

- Xcode 27.0 (`27A266a`)에서 `SWIFT_VERSION=5`, `Lifetimes`, bare-slash regex, 플러그인 sandbox 우회 옵션으로 `00.02.32 (236)` 앱과 테스트 번들을 컴파일·서명했다. 패키지 소스와 `Package.resolved`는 수정하지 않았다.
- Python 전체 검증은 1,306개 통과, 3개 스킵, 실패 0이다(`ios/Reports/ALL921A001-python-tests.log`). 음성 필터 저장·복사 집중 테스트 24/24와 후보 236의 관련 오디오/프로젝트 회귀군도 통과했다.
- 실기기 iPad의 광범위 `ContentViewModel` 회귀는 657개 중 651개가 통과했다. 실패 표면 5개는 실기기에서 호스트 소스 경로를 읽는 정적 테스트 3개와 전체군 공유 상태 영향을 받은 2개였고, 동일 5개를 시뮬레이터에서 격리 재실행해 5/5 통과했다(`ALL921A001-focused-236-ipad-r2.xcresult`, `ALL921A001-content-focused-236-simulator.xcresult`).
- iPad Photos 선택기에서 실제 영상을 열고 `음성 필터 적용`을 켰으며, 로컬 파일 전용 오류 없이 오디오 추출·필터 파생본 생성이 시작됐다. 자동 자막 결합 컷 분석 중 프레임은 `89,131,143,155,166,176,188,198`로 증가했고 재생 상태가 유지됐다(`ALL921A001-ui-236-ipad.xcresult`).
- VAD 패널의 WebRTC APM·Taption Clear Voice 독립 토글, 비활성 슬라이더, 1–10 양끝 제어는 테스트 좌표 결함 수정 후 iPad 1/1 통과했다(`ALL921A001-noise-controls-236-ipad.xcresult`).
- iPad `00008112-000964980E45401E`와 iPhone 14 Pro `00008120-00092C3E14F0201E`에 `com.taption.studio` `00.02.32 (236)`을 설치·실행했다(`ALL921A001-install-236-*.log`, `ALL921A001-launch-236-*.log`). iPhone UI 테스트는 앱 실행 전 Automation mode 활성화 타임아웃으로 차단되어 제품 실패로 분류하지 않는다.
- 후보 236의 번인·A/V 집중군은 31/31 통과했고, 이전 간헐 MOV fixture는 연속 3회 추가 실행도 3/3 통과했다(`ALL921A001-bgr-avs-236-ipad.xcresult`, `ALL921A001-mov-reliability-236-ipad.xcresult`).
- clean `main` 커밋 `5d4fbbd2d`의 Release archive와 IPA는 `com.taption.studio` / `00.02.32 (236)` / source SHA `5d4fbbd2dd29f5acbf261e4f652e40a5882c44df`로 일치한다. IPA SHA-256은 `cc12110d3f7adafa67a40f87bd2822fad6584441a180e5e814b41dd842b20b11`이다.
- App Store Connect delivery `ea71511b-0b4c-4267-a657-42ccac2fd2b2`는 `VALID`, import `VALID`, audience `INTERNAL_ONLY`다. API와 브라우저에서 `Internal` 그룹의 236이 `테스트 중`으로 보이고 테스터 1명이 노출된다(`ios/Reports/ALL921A001/testflight-236-readback.md`).
- App Store Connect 테스터 행의 마지막 설치는 아직 `00.02.30 (233)`이고 iPad의 현재 236은 개발자 설치다. 로컬 프로젝트 데이터를 삭제할 수 있는 앱 제거 없이 TestFlight 출처 설치는 확정하지 않았다.
- 남은 물리 게이트: 긴 Photos 영상의 필터 완료·재열기·STT·번인 결과 청취와 원본 PhotoKit 불변, iPhone의 UI Automation 활성화 후 동일 제어, 대표님 실제 133클립/44.1kHz 프로젝트, WebM/AV1·백그라운드·잠금·thermal·VoiceOver·직접 터치 관찰. 해당 입력이나 관찰 없이 PASS 처리하지 않는다.

---

# AVS920D001 — 자막 번인 A/V 싱크 잔여 검증

- 후보 236의 합성 콘텐츠 싱크 selector 5/5가 iPad에서 통과했다(`ios/Reports/ALL921A001-bgr-avs-236-ipad.xcresult`).
- 미완료: 44.1kHz video Reader 타임아웃 재현·분류, 실제 133클립 프로젝트 전체 출력, 삭제 연결 지점과 종료의 음성·영상 콘텐츠 비교, Photos/Files/QuickTime 재생 및 자막 스타일 시각 확인.
- 종료 길이·PTS 일치만으로 콘텐츠 싱크 PASS를 판정하지 않는다. 기존 증거는 `ios/Reports/AVS920D001/` 및 `ios/Reports/REL920D001/`에 있다.

---

# BGR920A001 — 자막 번인 백그라운드 렌더링·중단 복구 잔여 검증

- 후보 236 focused 회귀는 31/31 통과했고, MOV fixture는 연속 추가 실행 3/3도 통과해 이전 `AVFoundationErrorDomain -11819`가 현재 후보에서 재현되지 않았다(`ALL921A001-bgr-avs-236-ipad.xcresult`, `ALL921A001-mov-reliability-236-ipad.xcresult`).
- WebM/AV1은 기존 후보에서 첫 `[0,300)` 구간에 진척 없이 멈춘 상태였으며 후보 236 제품 실행 재현은 남아 있다.
- 미완료: 제품 서명 백그라운드 GPU·잠금·사용자 일시정지·시스템 만료·강제종료/재실행·GPU 미지원 분기, 다중 창 프로젝트 잠금, 재개 MP4/MOV/WebM 콘텐츠, 폰트·아바타 스타일, Photos 저장·중복 방지·재생.
- 실기기 결과는 XCTest·TestFlight 처리 상태와 분리한다. 상세 실패 증거는 `ios/Reports/REL920D001/` 및 `ios/Reports/BGR920A001/`에 보존한다.

---

# Physical-device verification

This file owns only source-complete or verification-only physical-device gates
moved from `temp.md`. An unchecked item is not a product failure and does not
become PASS from source tests, a generic build, upload, processing or a static
screenshot alone.

## 2026-09-17 device verification pass (22:05 KST)

iPad `00008112-000964980E45401E`, iPad Pro 12.9-in 6th gen, iOS 26.6.1 / 23G83.
Connection is **wireless only** (`Transport Type: localNetwork`); `ideviceinfo` cannot see
the device and reports `Device not found` — that is a USB-only tool, not a connectivity fault.

| stage | outcome |
|---|---|
| install | ✅ Debug app 944 MB installed |
| launch | ✅ `Taption.app/Taption`, PID stable for 25 s |
| runtime evidence | ✅ app container diagnostics written during the session |
| crash logs | ✅ none for Taption |
| device build | ✅ `** TEST BUILD SUCCEEDED **`, 0 errors |
| device tests | ✅ **20 tests / 4 suites passed**, `** TEST EXECUTE SUCCEEDED **` |

Suites that ran: `BurnedSubtitleThermalDutyCycleTests`, `LiveVoiceInputVADProcessorTests`,
`MainActorAvailabilityProbeTests`, `WaveformExtractionMainActorOffloadTests`.
Full record: `ios/Reports/DEV917P1/device-verification-20260917-2205.md`.

### Simulator failures that are not product failures

`MainActorAvailabilityProbeTests` and `WaveformExtractionMainActorOffloadTests` **fail in the
simulator full lane and pass on the device**, where the same probe reports
`extraction_main_actor_unavailable_max_ms=0.383` and `unavailable_samples=0`. These are
host-machine scheduling artefacts. They should be counted with the simulator-only timing
group, not as regressions — and a simulator failure should not be promoted to a defect
without a device run of the same suite.

### Not verified by this pass

- TestFlight download on the device (a TestFlight-app action, not drivable from the host).
- The remaining allowlisted suites; only four were run.
- Any suite in `device-suites-excluded.txt` — hostile by construction, simulator-only.

### Help tutorial capture status (simulator evidence only)

The HLP916T001 immediate simulator campaign is complete for the 14 currently
launch-reproducible steps: `ios/Reports/HelpTutorial/staging/` contains 14 PNG
stills and 14 MP4 clips, recorded by the `Taption Tests` host. This proves the
capture harness and staged media output on the simulator only; it does not prove
physical iPad layout, orientation, language/theme coverage, or install/download
behavior. Those remain separate device gates.

**2026-09-19 갱신 — 승격 대상 소멸:** 튜토리얼 미디어는 대표님 요청으로 앱에서 삭제됐다
(커밋 `02e48c3aa`; `HelpTutorialClips.bundle` 및 `Assets.xcassets/HelpTutorial*` 부재 확인).
따라서 "승격 후 앱 리소스로 검증" 절차는 **더 이상 존재하지 않는다**. 남은 도움말 리소스는
`HelpNatureBlue.bundle` / `HelpNatureBlueKO.bundle`이 유지된다. 2026-09-22 현재 영어 검수 클립
15개가 `Slides/<slideID>/frame-000…011.jpg` 180장으로 추가됐고, 영어 13개·한국어 28개는
캡처 원본이 없어 아직 드로잉 폴백이다(`temp.md` `HLP917S003`).

## 2026-09-19 — 앱 종료 크래시 해결 (거의 모든 게이트의 전제 조건)

219·220·221에서 **프로젝트를 여는 순간 앱이 종료**됐고(SIGSEGV, 메인 스레드
116~127프레임 스택 소진), 이 때문에 아래 게이트 대부분이 물리 기기에서 아예
구동 불가능했다. 2026-09-19 해결·푸시:

- 커밋 `26dc2bb1b` — `GlobalKeyboardShortcutView.swift`:
  `override var next: UIResponder? { window ?? super.next }`.
  원인은 오버레이가 `_UIHostingView` 아래 있어 UIKit의 첫 응답자 이동이 SwiftUI
  속성 그래프로 **동기 역류**하고, 렌더 중 뷰 제거 시 인플라이트 렌더 위에서
  타임라인 `body`를 재평가해 기기 1 MB 스택을 넘긴 것.
  응답자 체인을 윈도우로 건너뛰어 재진입 자체를 없앴다.
  단축키·포커스 정책은 변경 없음.
- 증거: 시뮬레이터 342 tests / 18 suites 통과, `ContentViewModelTests` 629 통과,
  기기 3회 재실행 × 75초 전부 생존(PID 20211/20223/20228), 신규 크래시 리포트 0건,
  프로젝트 열기 3세션 전부 `project_shell_interactive` + `fcpxml_project_loaded [ok]`.
- 리포트: `ios/Reports/CrashB-2026-09-19-project-open.md`.

**주의:** 이 수정은 게이트를 "통과"시킨 것이 아니라 **구동 가능하게** 만든 것이다.
아래 항목은 모두 여전히 미검증이며, 표적 기기 실행이나 대표님 관찰 증거가 없으면
닫지 않는다.

관련하여 iCloud 로그 내보내기 실패도 함께 해결했다(커밋 `37d2b30d4`, 로컬 공유 시트 폴백).
기기에서 iCloud Drive가 꺼져 있으면 로그를 뽑을 방법이 아예 없었는데, 이제
Files/AirDrop/Mail로 내보낼 수 있다. **설정 → 진단 로그 내보내기** 동작 확인은
대표님만 가능하다.

## Approved integration verification gates

- [ ] `AVD917A001`: 자막입힌 영상 내보내기 A/V 싱크 드리프트 — **소스 구현은 완료**
  (`BurnedSubtitleVideoExportRenderer.swift:987·1027·1174` `compositionAudioHasNonUnitScale`,
  비단위 스케일 시 AAC 재인코딩 강제). 남은 것은 실기기·측정 게이트다.
  1. 설치된 빌드에서 215와 동일 프로젝트(133 clips)를 내보내 A/V 싱크 육안 확인.
     ~~2026-09-17 블로커: iPad 저장 공간 약 356 MB 부족 — 설치 불가~~
     **해소 (2026-09-17 22:1x)**: Debug 앱 **944 MB가 정상 설치**되고 기기 테스트가 실행됐다
     (`ios/Reports/DEV917P1/device-verification-20260917-2205.md`).
     다만 표면 오류 `IXRemoteErrorDomain 7 / CoreDeviceError 3002`가 **저장 공간 부족**에서도 나온다는
     사실은 그대로 유효하다 → 오진 주의. 진단 시 `device-run-summary.md`(07:40)를 현재 상태로 인용하지 말 것.
  2. export 로그의 `source_audio_preservation_policy`가 `reencode_edited_audio_aac`로 바뀌고
     `audio_copy=28.71 ms`가 사라지는지 확인(패스스루면 수십 초 걸릴 AAC가 28ms일 수 없다).
  3. **Δ 측정 미완료**: Δ = `|mediaDur − audioTrackDuration|`. 대표님 Photos 원본
     (`E92B7E37-…`, 약 21분) 1개에서 트랙 duration 2개만 읽으면 확정된다.
  4. **잔차 측정 미완료**: 재인코딩 경로도 잔차가 0이 아니다 — 통제실험 scale 0.998→+0.059 ms/s,
     1.05/0.95→+0.788 ms/s. 실자산 규모는 미측정(1250초 외삽 시 0.07~1.0초).
     **"완전 수정"으로 보고하지 않는다.**
  - 측정 도구: `~/.workbuddy-ai/skills/taption-export-av-drift/` (`probe2.swift`, `av_offset.py`, `make_clicks.py`).
    드리프트 프로파일 `offset(T) = (T / mediaDur) × Δ`.
  - AV1/WebM 경로는 영향 없음(이미 LPCM 디코드).
  - 롤백 경계: `BurnedSubtitleVideoExportRenderer.swift` 1개 파일.

- [ ] `RFR913A001`: 새 후보에서 저장 중 연속 자막 편집의 dirty 상태, overlay 전체 취소 후 저장/재열기, 프로젝트 전환 중 저장, 백업 실패 시 기존 프로젝트 보존을 실기기에서 확인한다. 클립 1/10/100/300개 메타데이터 회귀 테스트는 성능 측정이 아니므로 실제 지연·메모리·thermal은 별도 측정한다. 집중 증거는 `ios/Reports/RFR913A001/summary.md`; 이번 작업에서는 실기기 설치·TestFlight 업로드를 수행하지 않았다.

- [ ] `HLP908F001` / `HLP908F002`: 네이티브 도움말 4개 탭, 홈~도움말 항목, 개별 동작, 클립 편집모드와 기존 법률 문서 접근을 iPad 가로·세로 및 언어·테마별로 확인한다. 시뮬레이터의 탭 전환 실행과 화면 방향/전체 픽셀 적합성은 구분한다. 첫 가로 방향 요청의 실패 원인은 확정 전이며, 실제 UI 12fps 기록 재생은 별도 미완료 항목이다.

- [ ] `TMP908H001`: 클립 순서 미리보기 중 다른 위치로 탐색한 뒤 lift/settle 시 현재 프레임을 유지하고, 명시적 취소 시 진입 프레임으로 복원하는지 새 iPad 후보에서 확인한다. 집중 테스트 2개 통과는 실제 영상·터치·저장/재열기 증거가 아니다 (`ios/Reports/TMP908H001-sync-checkpoint.md`).

- [ ] `TMP908J001`: 새 후보에서 최대 지연 샘플의 프레임·노드 수·모드 로그와 실제 화면을 대조하고 작업별 240개 이상의 전체 표시 지연을 재측정한다. 기존 iPad209 로그 수집/전면 실행은 새 소스 설치·실기기 동작 PASS가 아니다. 컷 후보 1.3.4의 정확도·cold 7·3-slice 봉인은 완료됐지만, 실제 후보 설치·화면·동작은 별도 미완료다.

- [ ] `TMP908G001`: 새 후보에서 cache revision 교체 중 파형 잔상, 키보드 mode/session 변경·빈 취소 후 반복 종료, 정상/취소/다중 터치 가위 hold를 확인한다. Simulator의 0.8초 hold 두 번 원복은 실기기 증거가 아니다.
- [ ] `TMP908G001`: 컷 선완료 후 ETA, 편집 충돌 후 최종 STT 발행, passive prewarm 대기·취소·재개를 실제 미디어와 정상/발열 상태에서 확인한다. 정책 테스트는 진행 중 ML 커널의 양보를 증명하지 않는다.
- [ ] `HLP908F009`, `HLP908G003`: 영어 blue 실제 UI 15개 시퀀스와 향후 생산할 한국어 blue 시퀀스의 네이티브 기록 재생을 실제 iPad에서 검증한다. 직접 입력 정지·다시 보기·역탐색·백그라운드·동작 줄이기·VoiceOver와 전체 UI 표시 간격을 확인한다. 2026-09-22 시뮬레이터 집중군 769/769 및 15개 번들 시퀀스 구조 통과는 실기기 표시 증거가 아니다. 캡처가 없는 영어 13개·한국어 28개와 다른 언어/테마는 승인된 드로잉/번역 폴백을 사용한다. 재생 기록과 실제 편집기 터치 실행을 구분한다.

- [ ] `CUT908E001` / `CUT908E002` / `CUT908E003` — Candidate 1.3.4 is sealed separately; on a new candidate device:
  verify exact cut seams, silence removal,
  three-second limit, short residual gaps, unchanged real text/IDs, Undo and
  save/reopen on the iPad project. Read-only device evidence and 117 passing
  final integration tests are in `ios/Reports/CUT908E001/summary.md`.
  Source implementation is complete; no device project was overwritten.

- [ ] `VAD908D001` — Physical iPad/iPhone: Original/Filtered audition at the same
  playback position, first-preview generation/cancel, all-Off original fallback,
  VAD-only and combined-run filtered input, stop/project switch during filtering,
  persisted final selection/reopen and VoiceOver. The separate Run/Apply/Bypass
  controls are removed; VAD start commits enabled filters. Focused simulator tests:
  23 executed/passed, 0 failed/skipped; `ios/Reports/VAD908D001/summary.md`.
  No new device installation or TestFlight upload for this source.

- [ ] `NSF908C001` / `NSF908C002` — New candidate physical iPad/iPhone proof:
  independent engine switches and 1...10 controls (factory 5), disabled controls,
  saved draft/reopen, WebRTC → Clear Voice real-speech listening, cancellation,
  VAD-start application/original comparison and VoiceOver; measure memory and thermal behavior.
  Source tests and simulator controls passed separately; details and historical
  harness failures are in `ios/Reports/NSF908C002/summary.md`. No changed-source
  physical install or TestFlight upload was performed for this request.

- [ ] `RFR908A001` — Independently establish device-side embedded source/hash. Archive/export/upload,
  processing and Internal build/tester visibility are proved in the active
  release note. iPad version readback and launch passed. The newer device-specific
  TestFlight installation record now matches iPad209; see
  `ios/Reports/SYN908B001/testflight-device-readback.md`. The download-button
  interaction was not observed.
  Developer direct installation is not a substitute. Verify stopped scrub
  centering, stable playback selection and rapid alternating input separately;
  focused tests do not establish physical motion or the 240 Hz budget.

`DEP908A001` requests a developer checkpoint installation of the current partial
implementation, not completion of the entire batch. The active release note
owns its candidate label; exact commit, signed build, install, readback and
launch evidence belong in the device handoff. TestFlight upload is outside this
cycle. Unfinished production synchronization, detector correction and recovery
output remain in `temp.md` and cannot be closed by installation.

- [ ] `DEP908A001` — Independently read the installed device-side embedded
  source SHA/executable hash; built-bundle provenance and installed version
  readback are separate evidence. Historical developer installation/launch
  results are in `handoff/00.02.06-208-20260907T160929Z-DEP908A001/summary.md`;
  physical interaction and TestFlight origin remain unproved.

The related implementation remains open in `temp.md`; these checks require the
finished candidate and are not evidence that its source is complete.

- [ ] `SYN907K001` — First silence I (including frame zero), ordinary shrink
  with a separate remaining silence, adjacent persisted gaps, Undo/Redo and
  save/reopen. Check subtitle-canvas pan removal without losing boundary or
  qualified long-press editing, relocated clip-canvas pan, native vertical
  subtitle browsing, tap-only navigation and portrait/landscape layout.
- [ ] `CLP907K005` — Card/subtitle/editor/player/all-canvas bidirectional
  exact-frame navigation, centered card, rapid alternating selections, default
  previous/next and entry-reset Move toggle, hold reorder, one-confirm save/Undo
  and cancellation. Record full callback-to-all-surface state for at least 240
  samples per operation: maximum 4.167 ms and zero overruns are the target,
  not a current result. Measure visible display and decoder latency separately.
  Include partial-viewport clips, gaps, source-cache identity, VAD placement,
  normal/confirm/cancel restoration and GPU-disabled fallback; path reuse in a
  synthetic renderer test does not prove physical pixels or the complete budget.
- [ ] `DUP907K002` — Compare original video frames around suspected cuts;
  retain true cuts and repeated speech. Verify each aligned word is owned once,
  VAD supports speech alignment without confirming visual cuts, uncertain text
  remains reviewable, and only a separate recovered project changes. Verify
  combined STT/cut ETA under either completion order and unknown estimates.
- [ ] `PLY907K003` — Simulator source-focused proof is 88 executed/passed with 0 failed/skipped; physical UIKit touch/keyboard hold, additional contacts, cancellation,
  focus/mode/scene changes and redundant play/pause requests must leave no
  repeat running and allow normal use without restarting the app. Pure press
  policy tests do not prove UIKit multitouch cancellation.
- [ ] `THM907K004` — Simulator resource-policy proof is included in the 88 passed tests; repeat editing/navigation under nominal and sustained
  elevated thermal states; verify background analysis pacing, cancellation and
  staged recovery without starving foreground playback or editing. Record
  actual thermal state and full input latency separately from worker counts.

## Earlier source-complete device gates

- [ ] `CLP907H003` — On an iPad candidate containing the fixed global-coordinate
  Clip Edit lower pan lane, compare footer-scrollbar and lower-lane forward/back
  drags using real video with enough clips to overflow the viewport. Require no
  alternating old/new positions, no release jump, and a usable next gesture
  after cancellation; cover portrait and landscape. Simulator A/B removed the
  reproduced oscillation (`ios/Reports/CLP907H003/summary.md`); candidate install
  and distribution evidence do not close the physical-motion gate.

- [ ] `SGTR907A01` — On iPad with the original restored subtitle project,
  change a subtitle boundary beyond the snap/no-op range and release. Require
  the new length to remain, with text/UUID preservation and single-step
  Undo/Redo/save/reopen; confirm no stale projection blocks the commit.
- [ ] `NV9K6M2Q4V` — On iPad, open local video without an existing saved
  project, use VAD > Noise Filter > `실행`, and verify project preparation,
  progress/stop, ready/apply and audible original/filtered comparison.
- [ ] `PV9K6M2Q4V` — On iPad, open custom theme colors and confirm the editor
  preview fits an iPad portrait canvas without clipping, with immediate color
  changes and working fit/zoom controls; keep touch and VoiceOver separate.

- [ ] `CA9S6M2Q8V` — On an admitted iPad candidate containing the batched
  automatic-cut refinement and motion-safe temporal verification, replay the
  annotated actual car video and the original long 4K source. Compare cut
  frame/pixel truth, progressive timeline updates, cancellation/restart,
  peak memory, elapsed time and sustained thermal behavior against baseline.
  Record the automatic/concurrent route separately from the unchanged sealed
  manual route; Mac host benchmarks and simulator XCTest do not close this gate.

- [ ] `AC9E6R2M4V` — On an admitted build containing the stale continued-task
  guard, run VAD + Auto Caption + Cut Analysis on iPad and keep the app in the
  foreground through completion. Require all three stages and the combined run
  to finish with zero failures, then wait past the previous expiration window.
  A late task from another identifier must log
  `continued_analysis_stale_task_ignored` or
  `continued_analysis_stale_expiration_ignored` and must not replace the
  successful system banner with `작업 실패`.

- [ ] `PIRE827B02` — On iPad with a representative saved multiclip project,
  submit one mixed edit-command batch, confirm preview/apply pixel parity at
  every reported boundary frame, one-step Undo/Redo, autosave reopen and SRT/
  FCPXML export parity; separately record stale-envelope rejection and current-
  session logs. Local package/build proof does not close this physical gate.

- [ ] `UI9S5T2Q8K` — On iPad, traverse every Settings category with all built-in
  theme families and one custom palette. Confirm shared text, button, slider,
  popup and dropdown geometry is unchanged while foreground, fill, border,
  selected, disabled and destructive colors update immediately; separately
  verify touch targets, clipping, Dynamic Type and VoiceOver.
- [ ] `UI9N5T2Q8K` — On iPad, inspect Auto Caption > Noise Filter with every
  built-in and custom theme: segmented selections, slider, action buttons,
  disabled states, text contrast, padding and touch targets must match the
  shared settings UI.
- [ ] `UI9A5T2Q8K` — On iPad, inspect Settings > AI > Provider, Subtitle
  Learning and Correction Notes with every built-in and custom theme: button
  fills, selected states, text size/color, padding, contrast and VoiceOver
  labels must match the other settings categories.
- [ ] `AC9L4F2Q8K` — Re-run Auto Caption on iPad with the same representative
  video and correlate one request/generation across current-session app and
  console logs. Generated subtitle count, stage terminal state and the final
  top notification must all report success; cancellation and replacement-run
  behavior remain separate observations.
- [ ] `AF9R6M2Q4V` — Install and read back an exact candidate containing the
  Auto Caption audio-window recovery fix, then rerun the reported
  1,269.1679-second NLE source while Cut Analysis, foreground subtitle editing,
  playback, background/foreground transitions and thermal changes are active.
  Require `canonical_pcm_window` extraction, a successful terminal state and
  preserved published captions; if extraction still fails, bind the structured
  stage, route, attempt, reader/writer status and underlying domain/code to the
  current-session app and console logs.

- [ ] `CUT907B001` — On iPad with representative real media, run Auto Caption
  and Cut Analysis together. Require each confirmed cut boundary to appear on
  the timeline before analysis reaches its terminal state, then require subtitle
  alignment to run exactly once only after both jobs succeed for the same
  request. Separately exercise cancellation, component failure, request-ID
  replacement, project switching and a conflicting manual subtitle edit; none
  may apply a stale boundary or deferred alignment result. Preserve frame truth,
  Undo, save/reopen and rerun behavior. The existing 7/7 physical runtime
  comparison does not close this full-app touch/render gate.

- [ ] `TF7I9P2D4V` — Build `00.02.04 (206)` remains `VALID`, attached to the
  Internal group and visible as `테스트 중`. The iPad TestFlight-client lane is
  complete under `ios/Reports/REL907E001/`: client installation, exact
  version/build readback and launch are separately evidenced. Complete the same
  TestFlight-client download/install, version/build readback and launch on the
  paired iPhone; the finished iPad lane does not close the iPhone lane.

## Admission and evidence rules

- Bind every run to one exact app version, build and embedded source SHA.
- Record TestFlight-client visibility, installation/readback, launch,
  current-session app log, console log, direct touch/render, output/performance
  and each device as separate evidence classes. A developer-signed install is
  never TestFlight-client installation evidence.
- Physical XCUITest is owner-approved for automatable gates. Owner-finger feel,
  visual pixels, VoiceOver, Dynamic Type, audio quality, output readback,
  sustained performance and thermal behavior remain separate observations.
- A zero-test run, unavailable fixture/account/runtime, denied permission,
  locked device or disabled UI Automation is an unmet prerequisite, not a
  product PASS or FAIL.
- After a device failure, reproduce and classify it on the same candidate before
  changing source, bumping a version, rebuilding or uploading.
- Completed and superseded run details belong in `ios/Reports/`, `handoff/` and
  Git. Keep this file limited to the unchecked outcomes below.

## Candidate 172 cold-timeline performance blocker

- [ ] `RC8Q4N2V7P` On the next admitted candidate containing the
  cold-timeline fix, rerun the 1,000-subtitle profile with the same subtitle and
  clip counts and 24 stage samples. Require p50/p95/max/count, p95 and max at or
  below `4.167 ms`, nominal thermal state, exact version/build/SHA readback,
  save/reopen frame truth and separate owner-visible motion proof. Compare with
  the preserved build-172 failure under
  `ios/Reports/BetaDeviceTest/RC8Q4N2V7P-ipad-1000-cold-b6a949489/`;
  do not re-upload build 172 or replace physical timing with Simulator timing.

## Candidate 173 fixed-center D3 performance blocker

- [ ] `D3R38R4N2Q` After the measurement/repair owner is admitted,
  rerun the reduced 0 / 50 / 100 in/out diagnosis and full 44-scale physical
  sweep on one exact candidate. Require the release performance budget,
  fixed-center model projection, retained-layer offset readback, visible pixels,
  compositor acknowledgement, actual touch and player timebase. Compare against
  preserved baseline `TG8R4N2Q7V-full-783980180-r1`; alpha-harness or
  zero-test attempts do not close the gate.

## Candidate 168 and PV-007

- [ ] `IP9D4M2Q7T`, `RS8P7V2K4M`, `CR9L4Q2K7M`, `CT9M4Q2K7P`,
  `RH9M4Q2K7P`, `CS9M4Q2K7P`, `PW9M4Q2K7P` Validate exact candidate
  `cc72f7ad20e513d0243ffd903271491a625a91a0`, version `00.01.67`, build
  `168`. Archive, signed IPA identity, upload, App Store Connect `VALID`
  processing and Internal-group association are already complete and must not
  be repeated for this gate.

  - TestFlight visibility: record whether build 168 appears in the TestFlight
    client on each target device.
  - Install/readback: install that binary and independently read back bundle ID,
    version, build and full embedded SHA.
  - Launch: record a separate successful or failed app launch result.
  - Logs: capture the current-session app log and console log separately and
    bind both to the installed identity.
  - Direct touch/render: run the PV-007 Clip Edit flow with real media. Verify
    thumbnail swiping from both thumbnail and subtitle areas, immediate and
    stable thumbnails, the moving-state red border only after promotion, clip
    cells directly below playback, the first owned subtitle under each clip,
    reorder/reset/confirm behavior, and the forced Top playback-widget position
    restoring the stored position on exit. Record p50/p95/max/count separately
    for the 240 Hz input and 120 Hz presentation budgets.
  - Device comparison: record 12.9-inch iPad Pro and compact-width iPhone results
    independently. The iPad cycle does not close the iPhone or owner-finger gate.

## Clip Edit NLE project-cache and 240 Hz matrix

- [ ] `CN8L4E2Q7V` Validate the first explicitly admitted candidate
  containing the source-complete Clip Edit projection-cache pipeline.

  - TestFlight visibility: record the admitted build's client visibility on the
    12.9-inch iPad Pro and compact-width iPhone separately.
  - Install/readback: independently record bundle ID, version, build and full
    embedded source SHA on each device; do not infer installation from upload or
    TestFlight visibility.
  - Launch: record one clean launch on each installed identity as its own gate.
  - Cache artifact: run combined Auto Caption through final Cut Analysis, save
    the project, and prove the manifest plus gzip payload exist under that
    project's managed `.assets/` directory. Reopen the saved project and bind
    `nle_clip_edit_projection_cache_saved`, `hydrated` and `consumed` events to a
    validated project-asset hit; a stale/corrupt asset must log a canonical
    rebuild without damaging FCPXML/SRT.
  - Current-session logs: capture app JSONL and console logs separately. During
    sustained dragging require `nle_clip_edit_input_latency` and
    `nle_clip_edit_presentation_latency` p50/p95/max/count, input p95 and max at
    or below `4.167 ms`, presentation p95 and max at or below the device's
    visible-frame budget, zero timeline/composition rebuilds inside pointer
    callbacks, and no more than one player rebuild after each settled lift.
  - Direct touch/frame truth: on the representative iPad project and a compact
    iPhone project, verify select-to-playhead, continuous middle-to-last and
    last-to-middle-to-last moves, subtitle/waveform materialization on lift,
    reset, cancel, confirm, Undo and save/reopen. For a caption crossing a
    deleted clip, verify exact clip-boundary splitting, deletion of the owned
    piece and frame-exact retained pieces on both sides.
  - Device comparison: report iPad and iPhone cache hit, drag metrics, touch
    behavior, frame results, memory and thermal state independently. Simulator
    and generic-build PASS do not close either physical lane.

## Fixed-build project recovery

- [ ] `AV8I4Q2K7M` Install and read back a candidate containing the completed
  missing-media recovery fix; build 166 proves only the old failure. On iPhone,
  reopen the reported AV1-origin project, recover a uniquely matching readable
  source from its authorized companion folder, verify ambiguous or missing
  matches fail closed, confirm playback and touch behavior, and capture the
  fixed-build runtime log. Keep TestFlight visibility, install/readback, launch,
  log and direct AV1 playback observations separate.

## Auto Caption physical matrix

- [ ] `CE9R6M2Q4V` On an exact installed candidate, start Auto Caption, Cut
  Analysis, speaker recognition, translation and VAD individually, then keep
  playback and seeking active while editing subtitle text and timing. Require
  the popup to stop intercepting editor input after dispatch, immediate visible
  edit publication, no edited-field overwrite from late or out-of-order job
  completion, per-subtitle conflict rejection, independent cancellation and
  failure handling, one-step analysis Undo that preserves foreground edits,
  save/reopen fidelity, current-session app and console logs, p50/p95/max/count,
  thermal and VoiceOver evidence on iPad; verify compact iPhone separately.

- [ ] `BGA0902A01` On an admitted candidate containing the `1.3.3`
  runtime, restore the physical-XCUITest prerequisite and run STT, VAD, Cut
  Analysis, speaker recognition and automatic translation as five separately
  attributable background sessions. Start each operation in foreground, move
  the app to background before completion, wait for an exact terminal state,
  return to foreground and read back the published result plus save/reopen
  persistence where applicable. Bind app JSONL, current console log,
  version/build and source provenance to every run. Distinguish cancellation,
  background expiration and component failure; require CPU-safe background
  routes, reject stale or duplicate completion and partial publication, and
  satisfy required model, media and permission prerequisites before assigning a
  product verdict.

- [ ] `BG29L6Q8R4` On an exact installed candidate, select Large Multilingual
  as STT1 and Large V3 Turbo as STT2, start Auto Caption on representative
  long-form media, then background the app immediately after recognition
  preparation starts. Bind the iCloud app log and console log to the installed
  version/build/SHA. Require STT2 selection to preserve the STT1 prewarm, no
  `continued_analysis_expired` or recognition cancellation, Auto Caption
  completion, and generated-cue persistence after foreground, save and reopen.
  Current source and Simulator evidence does not close physical-iPad background
  behavior or distinguish user cancellation from system expiration.

- [ ] `BA8K4M2Q7W`, `VAD18MID50`, `VAD18DLMID`, `AC18LOGBUG`,
  `AC18POWER0`, `AC18CUTZER` Run one admitted-candidate Auto Caption matrix on
  physical iPad and compact iPhone.

  - Power: prove STT2 Cross-validation starts on battery without a battery
    prompt, while standalone, combined and automatic Cut Analysis refuse on
    unplugged/unknown power without creating a job or changing stored precision,
    existing progress or cut boundaries; connect the charger and prove start.
  - VAD: with a real gap, verify the shared boundary, persistence and DL-first
    or canonical integer-frame midpoint provenance.
  - Language/restart: run the 8-second English `Welcome to Taption` fixture with
    Automatic and English first in device Languages, then explicit Korean;
    stop and immediately restart, and prove the last cue never exceeds media end.
  - Logs and results: bind current app/console logs to installed identity and
    record iPad and iPhone outcomes separately.

## Editor and runtime physical matrix

- [ ] `DB31PHY001` Install and read back one candidate that contains the
  `DB31ALL001` fixes, then bind all evidence to that exact identity.

  - On the physical iPad, split a subtitle with a leading silence gap and type
    the first character directly into the gap through both software-keyboard
    and retained/hardware-keyboard paths. Require a new subtitle UUID, matching
    focus and selection, one canonical commit, one Undo, save/reopen fidelity,
    and no new duplicate-key/precondition crash report.
  - Re-run the 1,269.1679-second NLE source. Require the terminal event to
    distinguish `cache_cap`, filesystem, reader/writer, cancellation and input
    failures, including generated bytes, cap, writer/reader state and underlying
    domain/code. Rapidly reopen/change source and prove stale/cancelled
    generations cannot overwrite the latest state or cache.
  - With the representative large subtitle document, measure reconciliation
    p50/p95/max and dropped-frame/thermal impact of duplicate-ID validation;
    reject any regression outside the 240 Hz interaction budget.

- [ ] `OV31PHY001` On the exact `00.01.78 (180)` candidate, verify the
  edit-mode subtitle preview during fast playback and timeline search.

  - On the physical iPad, run `x2` and every faster supported playback rate
    across dense cue boundaries and gaps. Require exactly one complete active
    subtitle, immediate gap clearing, live authored-line-break updates and zero
    stale or stacked preview rows.
  - Scrub rapidly in both directions while editing. Require every intermediate
    cue to follow the canonical search frame and the final frame to hand back
    to the committed selection without a delayed refresh.
  - Record subtitle-refresh p50/p95/max/count against the 240 Hz `4.167 ms`
    interaction budget, plus dropped-frame and thermal state, a screen
    recording, current app/console logs and exact install identity.

- [ ] `LOG6P4N8Q2`, `LE9K4M2Q7V`, `ST18RIPBLK`, `ST18BOUND0`,
  `CR8M4Q2K7N`, `MV19K2Q7R4`, `CA9R2M7K4Q`, `SE8M3Q7K2R` On one admitted
  physical-iPad candidate with representative media, record install/readback,
  launch, current app/console logs and direct touch/render evidence separately.

  - Reproduce the named clip cut, dissolve, subtitle ripple/duration, black-tail,
    move reversal, Special-button movement, playhead/highlight, chapter/time
    popup, fullscreen seek and original-source fullscreen flows. Require exact
    projected/canonical frames and synchronized visible surfaces.
  - Re-run pinch, scrub, selection, timing edit, text edit, Undo and host
    recreation for the repaired viewport-box, shared-clock/seek-settle and
    mounted-consumer paths. Require zero genuine Contract 15, frame-sync or
    mounted-consumer failures in the bound logs.
  - For the 3840x2160 59.94 fps subtitle fixture, verify equal-delta following-
    subtitle movement, selected-only duration change, backward-crossing
    rejection, same-callback publication, save/reopen, one Undo and zero-valued
    waveform samples throughout the generated black tail.
  - In Clip Edit, verify `middle -> last` and `last -> middle -> last`, then
    confirm/cancel, clip/caption/waveform/Undo/save truth and sustained drag
    performance. Record p50/p95/max/count, peak memory and thermal state.
  - Drag both visible clip-boundary arrows and prove frame-exact live trim with
    one release commit; keep the transition handle a separate action.
  - Verify the subtitle-style footer exports exactly transparent subtitle-only
    MOV and subtitle-plus-video output, including dismissal, save/apply,
    localized status, progress, cancellation, error behavior and final files.

## Source-frozen TP8 and current-tree render pass

- [ ] `SF8K4M2Q7P`, `SD8K4M2Q7P`, `AD8K4M2Q7P`, `IS8K4M2Q7P`,
  `PR8K4M2Q7P`, `CT8K4M2Q7P`, `VB8K4M2Q7P`, `PO8K4M2Q7P`,
  `SP9G4M2Q7R`, `DV9G4M2Q7T`, `SL9T4M2Q7P`, `AF9T4M2Q7P`,
  `ZF9K4M2Q7P` Run one source-frozen UI pass on a freshly installed and read-
  back candidate, recording iPad and compact-iPhone results separately.

  - Project open: screen-record the first visible subtitle frame and prove it
    already matches the settled saved style without an oversized flash.
  - Factory reset: verify exact Subtitle Style, Auto Caption and Settings values,
    including background width `20`, reset versus My Defaults/existing project,
    highest-quality eligible STT1 selection, repeated fresh runs and model
    selection.
  - Prefix and transition: verify 150% prefix/body spacing across preview,
    fullscreen and both export routes; verify fixed transition-popup geometry,
    semantic colors, new hard-cut defaults and exact video/audio preview/export.
  - System/project controls: verify hardware and widget volume synchronization,
    stale-panel/route changes, Project Browser trailing Edit swipe, title/memo
    save/cancel/reopen and iPhone/iPad card layout.
  - Render/touch audit: compare equal top-rail visual gaps, body-only divider,
    one-step slider endpoint controls, pan-invariant subtitle arrows and
    zoom-invariant subtitle fills during a continuous `100% -> 0% -> 100%`
    pinch. Preserve exact hit targets and record screen evidence.

## Storage, fixture and Cut Analysis physical matrix

- [ ] `TC9M4Q2K7P`, `CS9D4M2Q7P` On one admitted iPad candidate, inventory
  every app-owned temporary-storage class before and after Clear Cache. Record
  logical, allocated and reclaimable bytes plus file counts by owner; prove the
  E5RT root is removed or honestly deferred, the filesystem rescan agrees, and
  iPadOS Documents & Data is observed again after its accounting refresh.
  Preserve installed Whisper models, projects and active work, and separately
  record 240 Hz editing, export throughput, memory and thermal results.

- [ ] `VC9M4Q2K7P`, `CF9R1M2Q7P` On the same admitted iPad, use the exact local
  fixture `taption_test_sample_자막입힘.MP4`, bind its checksum to the installed
  bundle/version/build/SHA, UI actions, requested/effective language, app JSONL
  and console log, and repeat Auto Caption plus Cut Analysis. Read back cue
  timing against speech/burned subtitles and require the red-to-green split and
  persisted boundary at first-changed frame `90`, not recovery frame `91`.

- [ ] `CR9V4M2Q7W`, `VH8T5M2Q7N`, `VD8T5M2Q7N`, `PL8R4M2Q7V` On the final
  admitted candidate, separately read back the app identity and run Cut
  Analysis with the canonical sealed runtime. In Help > Detailed Version on
  iPad and compact iPhone, prove the exact rendered order `App Information ->
  Packages -> Libraries`; the App rows `App Version -> Build -> Source Commit
  -> Date`; every manifest dependency partitioned once; LoRA and DL under
  Libraries; no visible Done button or reserved trailing control; left-aligned
  title, scrolling, scrim-tap dismissal and accessibility Escape. After the PL
  inventory prerequisite is complete, also prove every shipping component
  appears exactly once, nonshipping build/test tools remain in their labelled
  subsections, and installed-candidate values remain selectable and readable.

- [ ] `CO9P4M2Q7X`, `AR9M4Q2K7P` After corpus admission and source/runtime
  parity pass, run the physical-iPad Cut Analysis lane with representative
  short, controlled-ladder, Audi 4K/59.94 and 76,074-frame long sources at low,
  nominal and high sensitivity. Keep one warm-up plus seven balanced cold runs
  per lane and record exact detected/persisted frames, save/reopen, phase
  p50/p95/max, first boundary, total time, Vision requests, scratch/cache bytes,
  peak footprint, cancellation, progress, background/foreground recovery,
  energy/thermal state, current-session logs and owner-touch behavior.

## Popup, Settings and subtitle-style physical matrix

- [ ] `AB9M4Q2K7P`, `AC9P4M2Q7X`, `UI8S4Q2K7M`, `SG9M4Q2K7P`,
  `CS9B4M2Q7Y`, `SL9U4M2Q7Z`, `PM9K4Q2V7X`, `SB8T4M2Q9V`,
  `PB8T4M2Q9V`, `SS9T4M2Q8A` On iPad and compact iPhone, verify the retired Auto
  Caption controls and listed row/card/menu outlines are absent, shared trailing
  alignment and popup title/tab/footer geometry remain exact, the unified
  Text | Border | Shadow navigation works, and the shared per-tab and Start All
  controls preserve every retained toggle, model lifecycle, progress and
  selection action.

- [ ] `SL9G4M2Q8C`, `PS9G4M2Q8D`, `PV9G4M2Q8F`, `PV9A4Q2K7M`,
  `TS9M4Q2K7P`, `TS9W4Q2K7A`, `ZR9M4Q2K7P`, `PH9C4M2Q7U`,
  `BM9G4M2Q7S` Verify slider gestures and columns, preview-option taps and
  three-button geometry, multiplier-only sensitivity presentation, the restored
  red zoom button, distinct front/rear playhead colors and equal iPad bottom-menu
  optical gaps. Bind screenshots and touch results to each installed identity.

- [ ] `CT9U4M2Q7V`, `SP8K4M2Q7V`, `PT9K4M2Q7V`, `PB9K4M2Q7V`,
  `TU9M4Q2K7P` Verify factory/custom theme color editing, Prefix Style preview,
  fullscreen and transparent/burned exports, Settings-matching typography and
  footer Save reachability, plus Clip Transition popup geometry and cancellation
  on physical iPad and compact iPhone. Keep source/output readback and touch
  observations as separate evidence.

- [ ] `CI9G4M2Q8G`, `CI8T5M2Q7N`, `ST9L4M2Q7P`, `MI9P4D2Q7R`,
  `SI8T4M2Q9V` On iPad and compact iPhone, verify the clip/transition special
  icons, relocated Subtitle Time Format row, Project/File bottom-menu remap and
  exactly four 110% Touch Widget glyphs. Preserve original actions, ordering,
  cell geometry, hit targets and every unaffected glyph.

- [ ] `LP8T5M2Q7N`, `LG8T5M2Q7N` On iPad and compact iPhone, compare Settings
  and Subtitle Learning side by side: shared cards, toggles, value fields and
  footer actions; Correction Note back navigation; light, dark, split and
  custom themes; Dynamic Type; VoiceOver order and action reachability. In the
  row-warning popup and marker preview, prove title precedes detail, the Korean
  CPS value and limit use locale-aware numbers, no numbered prefix or joined em
  dash remains, and compact/regular scrolling preserves both lines.

- [ ] `WH8R4M2Q7V` On the exact iPad candidate used to author the Help capture,
  perform every documented Touch Widget, Playback Menu and sixteen Special
  Button gesture. Prove each live result matches its 12-fps Help animation and
  localized text, including cancellation and unavailable states. On iPad and
  compact iPhone, verify full Help and context-popup playback, looping,
  offscreen/background pause, Reduce Motion tap-to-play, Dynamic Type,
  VoiceOver, Obsidian Gold contrast, scroll reachability and aspect fit.

- [ ] `AL8R4M2Q7V` On iPad, verify language admission, Current Project/Files/
  Photos pairing, security-scoped and iCloud-backed selection, dataset export,
  style-policy fit, artifact import/verify/activate/remove/reset, cancellation,
  stale-source rejection, Dynamic Type and VoiceOver. Separately run the Mac
  boundary/timing and LLM-adapter trainer against source-disjoint held-out data,
  record metrics and checksum, then prove imported artifacts are consumed only
  by their admitted proposal runtimes without changing canonical frame truth.

- [ ] `TH8R4M2Q7V`, `TH0309S001` On the same source revision, compare built-in
  and custom theme switching plus idle editor updates with Instruments/signposts,
  then inspect all 36 built-in
  theme tiles plus My Themes, the right-side read-only editor preview and every
  create/rename/edit/duplicate/delete/reset path. Prove immediate draft preview,
  Cancel isolation, persistence/project transfer, zoom and pan hand feel,
  custom-theme touch/render p95, memory and thermal behavior,
  contrast under True Tone, Increase Contrast and Differentiate Without Color,
  Dynamic Type, VoiceOver order and another-device fallback.

## Font, avatar and support-flow physical matrix

- [ ] `CF9G4M2Q8B`, `FI9K4M2Q7V`, `FT8T3K9Q2M`, `FC8T4M2Q9V`,
  `FD8T4M2Q9V`, `FL8T4M2Q9V`, `FP9K4M2Q7V` On iPad, run the same Files-picker
  session with local-only fixtures
  `/Users/u_mo_c/Downloads/Hakgyoansim_OcarinaR.ttf` (SHA-256
  `81757e29122c9073f4007465ca172c4cfc87ecd110173f365f4c7eab61cc97df`)
  and `/Users/u_mo_c/Downloads/Hakgyoansim_OcarinaOTFR.otf` (SHA-256
  `c3519a3e7c28f953dd24045e4b26b959e076b2dd7ff7bdca4d03b6993132a400`).
  Prove picker presentation, import-stage diagnostics, app-owned copy, immediate
  and relaunch listing/registration, distinct face rendering, scroll-to-last,
  deletion, preview/project reopen and both output routes. Repeat the visible
  list/render/export checks on compact iPhone. Never bundle or commit the fonts.

- [ ] `SP8C4R2N7V` On the exact installed candidate, record
  version/build/embedded-SHA readback and repeat Subtitle Style > Speaker
  open/close on the crash-origin iPad Pro 12.9-inch (6th generation,
  `iPad14,6`) and compact iPhone. Visit every speaker slot and exercise prefix,
  avatar, playback, border and color controls, then Save, Cancel and reopen.
  Preserve current-session app/console logs and prove that no new Taption
  `.ips` appears. Keep XCUITest accessibility/control results separate from
  owner-finger visual, VoiceOver, Dynamic Type and hand-feel observations.

- [ ] `SD8C4R2N7V` On the exact installed candidate, run the canonical
  `TEST_PLAN=speaker_diarization` beta-device console plan separately on the
  iPad Pro 12.9-inch (6th generation, `iPad14,6`) and compact iPhone. Record
  version/build/embedded SHA, requested and effective engine, fixture contract,
  progress, completion, assigned speaker IDs within the admitted `1...4`
  range, unchanged subtitle count/order/text/timing envelope, current console
  logs and absence of a new Taption `.ips`. The no-ground-truth lane requires
  media of at least 1,790 seconds with exactly 1,000 non-gap subtitles and a
  paired SRT. The ground-truth lane additionally requires a matching
  `.srt.taption.json` with labeled samples and at least two expected speakers;
  record permutation-invariant quality metrics. Run every release-admitted
  engine as a separate result. This runtime gate is independent of the
  `SP8C4R2N7V` Speaker-style popup gate and cannot be closed by XCUITest or
  Simulator evidence.

- [ ] `AP8T4M2Q9V`, `AT9G4M2Q8E`, `AB8T5M2Q7N`, `AV8T5M2Q7N` Verify the avatar reference
  template opens the system save browser and produces an exact `1800 x 1800`
  PNG at the chosen location. Prove the duplicate top-level pack importer is
  absent while the More Avatars importer remains. Separately prove saved avatar
  border styling in player/export and refresh of the special-button badge plus
  5x5 menu on iPad and compact iPhone.

- [ ] `AS8T5M2Q7N` On iPad and compact iPhone, verify Border Shape order
  `None -> Circle -> Square`, persistence and player/subtitle-only/burned-video
  parity. Prove the live line preview, adaptive English/Korean popup layout,
  bottom-right footer, outside-tap dismissal, Dynamic Type and VoiceOver with
  no clipped or off-screen control.

- [ ] `BR9K4M2Q7V` On physical iPhone and iPad, verify Report a Problem consent,
  bounded/redacted attachment readback, Mail-account availability, account
  selection, recipient/Bcc, Send and Cancel. Actual delivery/read receipt is a
  separate external result.

## Voice, navigation and direct-manipulation physical matrix

- [ ] `VD9T4M2Q7P`, `VP9H4M2Q7P`, `VS9R4M2Q7P` Verify Voice shows no touch-widget
  popup, leaves the full trackpad draggable, starts live replacement for the
  selected subtitle, commits after one second of verified silence, restores on
  re-tap cancel/failure and keeps playback plus boundary controls usable.

- [ ] `PS8L4Q2K7M`, `FS9X4M2Q7P` Reproduce save-failure Home navigation on the
  admitted iPad and bind the resulting app/container and iCloud logs. Reuse the
  fullscreen-seek gate to prove the dismiss control is inside the control bar,
  remains touchable and preserves frame-exact play/seek restoration.

- [ ] `SM7K2Q9R4L`, `PH6M9K2Q4R`, `MB8Q2K7R4N`, `EC7M2Q9K4R`,
  `UV8K3Q7R2M`, `SY8K3M7Q2R`, `DI8S4N2Q7M`, `SD9M4Q2K7P`,
  `MS9G4M2Q7V`, `MS9F4Q2K7P`, `SM8T5M2Q7N` On the connected iPad, keep the
  dragged subtitle under the owner's original fingertip anchor through
  reversals, first/last drops and edge scrolling. On every sampled touch,
  verify the timeline and subtitle editor show the same moving UUID and live
  order. Record raw finger target, grab offset, lifted range,
  p50/p95/max/count, same-session app/console logs, exact frame result, Undo and
  save/reopen.

- [ ] `SA8T5M2Q7N`, `AH8R4M2Q7V`, `TR8T4M2Q9V`, `TP8T5M2Q7V`,
  `SM8T4M2Q9V`, `UT8R4M2Q7V` On iPad and compact iPhone, verify whole-row
  movement and leading/trailing trim retain one dimmed origin arrow at exact
  `0.50` opacity while the active arrow follows the live guide on every sample
  across attached seams, snapping, reversal, cancel and release. Prove waveform
  pixels stay above arrow pixels while hit priority remains unchanged, with no
  duplicate visual or accessibility nodes on retained/fallback and
  dense/edit/normal surfaces. In Subtitle Time Edit, prove the large Start/End
  hierarchy, one canonical value per row, editable duration, direct entry and
  press-and-hold minus/plus one-frame controls; then prove the Time/Frame
  selector shape, absence of sign-toggle buttons and signed-value entry.
  Exercise every previous/following checkbox combination, duration-only
  selected-row behavior, signed cross-zero leading/trailing filler, cancel, one
  Undo, save/reopen, player, waveform and export frame truth.

- [ ] `GC29D6R8P4`, `GC9D6F2K8R` On one admitted iPad and compact-iPhone
  candidate, compare one-finger Global Canvas drags with Track Direction
  reversal Off and On. From a playhead position different from the touch-down
  position, the first moving sample and every reversal must place the project
  frame at the current finger X on the full-duration overview without zoom or
  sensitivity scaling; both ends must clamp exactly. The detailed playhead must
  remain fixed at center while video, ruler, waveform, clips and subtitles stay
  on that frame. A right/left Global Canvas drag must keep the same respective
  physical mapping in both settings, while Touch Widget, waveform, precise
  scrub and shuttle must still flip with the setting. Verify tap/marker and
  two-finger pinch remain distinct, and record exact finger/start/end frames,
  synchronized surfaces, owner-finger observation and current-session console
  logs.
  Enable Settings > Developer > Enable UI Automation before retrying physical
  XCUITest; the latest attempt executed zero product tests. Owner-finger
  observation remains required.

- [ ] `SE29F6P8Q4` On an admitted physical iPad in landscape Subtitle Edit
  mode, verify the marked lower-left region shows one previous subtitle, the
  playhead subtitle fixed in the second row and every following row that fits.
  Play across real-subtitle and gap boundaries with the software keyboard up:
  the second row must follow the canonical frame without lag, the edit session
  and keyboard must remain, the caret must stay hidden while playing, and stop
  or natural end must restore it to the subtitle under the committed stop
  frame. Repeat at the first and last subtitle and capture rendered pixels,
  owner-finger behavior and same-session console logs.

- [ ] `DT8R4M2Q7V`, `DH8R4M2Q7V` On the same hard-cut fixture and exact signed
  candidate, verify with owner-finger input that opening Clip Transition and
  changing effect, duration or audio leaves the video and effective transition
  unchanged until Apply; Cancel and outside dismissal must remain zero-mutation.
  Apply must publish the latest draft once. The 18pt square hard-cut handle must
  keep its idle color while ordinary, pressed, selected, popup-open and after
  Cancel, while its 44pt target and routing remain usable; an applied bow-tie
  retains its existing selected appearance. Record current-session pixels,
  frame truth, Undo, save/reopen and console logs separately from source tests.

- [ ] `FX8R4M2Q7V` After the package/schema/renderer prerequisite is admitted,
  verify all nine transition effects on physical iPad and compact iPhone using
  representative adjacent clips. Prove real A/B preview, replay/scrub and
  Reduce Motion fallback; Center/Start/End/Custom and linked/unlinked asymmetric
  frame values; effect-specific controls; exact 0/25/50/75/100% player/export
  pixels; subtitle visual-midpoint placement; SDR/HDR/alpha/audio behavior;
  Cancel zero-mutation, one Apply/Undo/save, old/new reopen and FCPXML/flatten
  parity. Record decode/texture/frame-time/CPU/RSS/thermal evidence separately
  from XCUITest control reachability.

- [ ] `SN8R4M2Q7V` On physical iPad, hold one start-edge drag and one end-edge
  drag continuously while leaving, entering, leaving and re-entering the
  four-frame magnet threshold at an exact adjacent-subtitle seam. Compare a
  zero-gap seam with one explicit silence row: both must show the snapped edge
  and subtitle guide before release, commit the last visible frame once, leave
  the neighbour unchanged and never open an overwrite/merge popup. Repeat with
  magnet Off and record frame truth, Undo, save/reopen and current-session logs.

- [ ] `WD8T4M2Q9V`, `VP8T5M2Q7N`, `VR8T5M2Q7N`, `NH8R4M2Q7V` Compare
  continuous physical drags on iPad and iPhone: upper-waveform one-finger
  navigation must match Touch Widget direction and frame truth; the video-player
  `ㄴ` handle must follow both directions, diagonal reversals and clamps; and
  every Canvas Adjust sample must visibly move the retained still surface before
  release and hand off to the real player with no jump or flash. Require
  synchronous p95/max `<= 4.167 ms`, physical 120-Hz presentation p95
  `<= 8.333 ms`, zero stalls and zero per-sample player/composition rebuilds.
  Reset Canvas must immediately synchronize all three sliders, reject late
  pre-reset callbacks and preserve the reset values after reopen. Record
  current-session latency, presentation, peak RSS and thermal evidence.

## On-device runtime-only gates

- [ ] `TH9P4I2Q8K` On physical iPad, open Display > Custom Theme color editing
  and verify the preview reads as a 4:3 iPad editor with top bar, tool rail,
  video/player badge, subtitle overlay and panel, timeline/waveform, bottom
  controls and popup. Change representative dark/light/accent/status colors and
  confirm immediate preview refresh, fit/reset/zoom/pan, clipping and VoiceOver;
  verify the real editor layout and saved theme payload remain unchanged.

- [ ] `UI9N4F2Q8K`, `UI9A4I2Q8K` On iPad and compact iPhone, visually verify
  that Auto Caption > Noise Filter and Settings > AI use the same card,
  spacing, value-control and footer-action style as their sibling menus while
  preserving every existing action, disabled state and VoiceOver target.

- [ ] `EN8V5Q2K7P`, `LG9F4M2Q7P` On physical iPad and compact iPhone, use
  admitted English and supported-language audio fixtures to prove learned-
  artifact-independent fallback, exact word/VAD/midpoint/cut frame timing,
  source/runtime policy identity, save/reopen and SRT/FCPXML parity without
  hard-coded language exceptions.

- [ ] `AP8K4M2Q7X`, `AT8T4M2Q9V` On one admitted build and fixed source/device/
  charger/thermal state, compare logged stage timestamps with displayed elapsed
  and estimate. Require coordinator-only Auto Caption-to-next-stage handoff p95
  at or below `100 ms`, classify any post-analyzer Cut tail separately, and
  record peak RSS/thermal behavior.

- [ ] `SC8T5M2Q7N` On Apple Intelligence-capable hardware, verify sentence
  suggestions only when the on-device Foundation Models runtime is available;
  verify the honest unavailable state while deterministic/dictionary word
  correction continues when it is unavailable.

- [ ] `PW8R4M2Q7V`, `CP9D6F2K8R` On one exact installed candidate and
  current-session console, finish Auto Caption on physical iPad and compact
  iPhone, then verify only the finalized non-gap cues receive exact destructive-
  red word waves in both the normal row and active editor. Owner-finger tap a
  marked glyph once to open its suggestions; prove the popup never covers the
  complete subtitle text rectangle and uses the current theme's fully opaque
  popup surface. Prove unmarked single tap, unmarked double tap, row selection
  and ordinary editing remain unchanged. Apply one word candidate and record
  one Undo plus save/reopen text and timing truth; Cancel/outside dismissal
  remains zero-mutation. Confirm player, Clip Edit, SRT and video output contain no
  proofreading chrome, memory-only findings do not persist, Apple Intelligence
  available/unavailable states remain honest, and no local-LLM UI or execution
  appears before `AI8R4M2Q7V` admission. The scan scope is only the finalized
  generated cues; provider selection is deterministic rules + UITextChecker,
  with Apple AI when supported and an approved local LLM only after admission;
  the marked word opens on one tap and findings remain memory-only. Record
  install readback and new `.ips` absence separately; Simulator or XCUITest
  does not close rendered-touch proof.

- [ ] `TR8T5M2Q7N` On physical iPhone and iPad, verify Apple Translation pair
  availability, system model download permission, translation, offline reuse,
  cancellation, stale-result rejection, memory and thermal behavior. Simulator
  menu/export proof does not close this runtime gate.

- [ ] `AI8R4M2Q7V`, `AI8S4M2Q7V`, `CG8P4M2Q7V` On physical iPad and compact
  iPhone, verify truthful Apple/local/manual capability states. Prove Qwen model
  download/checksum/delete and local translation, memory warning, thermal and
  cancel/stale handling. Separately prove explicit ChatGPT JSON copy/import,
  exact cue identity/order, preview then one Apply, clipboard clear,
  save/reopen/SRT parity and zero media/audio/voice or credential transfer.
  Simulator source/test proof does not close these device gates.

- [ ] `NF8R4M2Q7V`, `NR8R4M2Q7V` After the engine/artifact prerequisite is
  admitted, run Noise Filter and Taption Clear Voice on physical iPad and compact
  iPhone. Compare Off, WebRTC APM and Taption Clear Voice using
  headphones and speakers; verify background completion, A/B switching,
  waveform/VAD/Auto Caption/speaker/player/export routing, exact duration and
  channel layout, ALAC derivative readback, save/reopen, cancellation/low-space
  cleanup, blinded audio quality, runtime factor, RSS, energy and low-end thermal
  behavior. XCUITest control reachability does not replace listening or file
  readback.

- [ ] `TL8R4M2Q7V` On one exact signed candidate, compare the same named cues in
  the editor, normal and fullscreen player while paused, scrubbing and playing,
  Clip Edit, subtitle-only video, burned-subtitle video and exported SRT. The
  selected Preview Language and Auto Translation output style must republish all
  live surfaces immediately without changing canonical subtitle text. Record
  install/readback, render completion, output-file text and pixels, frame/FPS
  parity, save/reopen and current-session logs as separate facts.

## Clip trim and Clip Edit owner-finger matrix

- [ ] `CT8H4M2Q7V`, `CM8H4N2Q7V`, `CA8H4P2Q7V`, `CS8H4P2Q7V`,
  `CE8H4P2Q7V`, `CV8T5M2Q7N` On regular iPad and compact iPhone, verify
  immediate trim from
  touch-down, no neighboring-clip ripple, subtitle-parity arrow geometry and
  outward direction, the smaller diamond-styled boundary handle, and the
  three-row per-clip subtitle viewport. Verify exact eight-card slots for 8 and
  9+ clips, stable slot width for 1 and 7 clips, the explicit compact 44 pt
  fallback, mixed-aspect fit without stretching, and stable selection, scroll,
  lift and reorder geometry through split-view/orientation resize. Keep
  horizontal filmstrip movement and vertical subtitle scrolling axis-separated;
  confirm reset/cancel/commit, frame truth, Undo/save/reopen and current-session
  console markers. XCUITest may cover the automatable path only; retain the
  owner-finger and visual checks above as separate evidence.

- [ ] `CE8D4S2K7V`, `SG8R4M2Q7V`, `CL8R4M2Q7V`, `CD8R4M2Q7V` On the exact
  installed candidate, use real media plus small, medium and hundreds-of-clips
  projects. Tap every clip class without movement and prove exact clip-start
  pause plus playhead/video/subtitle-editor identity, including explicit
  no-subtitle clearing. Prove complete multi-line cue text, `12 pt` row gaps and
  vertical scrolling; then cross the `8 pt` reorder threshold from thumbnail
  and subtitle regions in both directions, reverse, edge-scroll, cancel and
  release without a trailing tap. Exercise ordinary horizontal pan through
  both input surfaces and endpoints, matching Touch Widget direction and
  sensitivity. Require synchronous p95/max `<= 4.167 ms`, 120-Hz visible p95
  and max `<= 8.333 ms`, bounded `840 x 348 px` thumbnail decode, truthful cache
  metrics, zero timeouts/stalls/per-sample composition rebuilds and one Confirm
  Undo/save transaction after reopen. Bind cold/warm metrics, screen recording,
  current-session app and console logs to version/build/embedded SHA; XCUITest
  cannot replace owner-finger motion, visual spacing or thermal proof.

## Full-surface owner-observation closeout

- [ ] `QE8A4M2Q7V` After every automatable menu/function case has a named
  physical iPad XCUITest result, run compact-only, availability and differing
  routes on physical iPhone. Exercise real allowed/denied system permissions,
  Files/Photos outputs, configured share/mail effects, model/language
  download/delete, iCloud/project publication and reversible QE-owned cleanup;
  missing accounts or fixtures remain unmet prerequisites. Bind exact
  version/build/SHA, xcresult count, screenshots/recording, app/console logs,
  crash inventory and output readback to every case. Separately verify the
  remaining owner-finger feel, sustained motion, rendered pixels, audio quality,
  VoiceOver reading order, Dynamic Type reachability and thermal behavior;
  neither a screenshot nor XCUITest alone closes those observations.

## Subtitle file-export physical matrix

- [ ] `SE8T5M2Q7N`, `SF8T5M2Q7N` On iPad and compact iPhone, verify the final
  footer `Export SRT Subtitles` route for both video-backed and subtitle-only
  projects, then export video-backed SRT files
  through the real Files browser and prove the exact media stem is preserved
  for spaces, Unicode, dots, apostrophes and hyphens. Record system collision
  renaming separately, then verify project-sidecar/save/reopen readback and the
  exported subtitle contents without substituting an autosave or fallback
  project name.

- [ ] `RP8T5M2Q7N` On iPad and compact iPhone, delete managed projects through
  every supported exact-path, alias and in-flight persistence state and verify
  matching Home recents disappear without removing unrelated rows. Reopen the
  app and confirm the same canonical recent-project state.

- [ ] `TX8R4M2Q7V`, `MT8R4M2Q7V` After the export and multi-translation source
  prerequisites pass, use physical iPad and compact iPhone to export Original,
  Combined and Translated text to plain/speaker-tagged SRT, transparent subtitle
  video and burned video. Exercise One Language and All Selected Languages,
  exact stored order, partial failure/cancel, Files/Photos completion, collision
  replacement, Unicode media/language stems, output pixels/text, frame/FPS truth
  and reopened project files while canonical source rows remain unchanged.

## Encoded-video export and performance matrix

- [ ] `AV1R4M2Q7V` After codec/dependency admission, verify MP4, MOV, WebM and
  MKV AV1 import, thumbnail, seek, scrub, playback, editing, save/reopen and AV1
  export on representative physical iPad hardware and compact iPhone. Cover Main
  8/10-bit SDR/HLG/PQ, separately labelled Professional 12-bit, CFR/VFR, PTS,
  orientation, long-GOP, audio/silent routes and independent output readback.
  Bind FPS/frame/color/audio truth, cancellation, storage, memory and thermal
  metrics to the exact candidate. Direct dav1d is primary; offer the HEVC edit
  proxy only after this device evidence proves the admitted budget is missed,
  and never silently substitute HEVC output or AV1 alpha.

- [ ] `EN18HOT148`, `TE18ENGIN1`, `GH18ENCOPT`, `ENC7H3M9Q2`,
  `EX9H2A7Q4M`, `VQ8M3K6R2P`, `EN8F4S2Q7M` On the same admitted physical
  iPad and representative 4K fixture, run each matrix cell once rather than once
  per historical request.

  - Export repeated H.264, HEVC, HDR/10-bit and full-canvas HEVC-alpha outputs;
    bind each artifact to settings, source and installed identity.
  - Verify SDR BT.709, real HLG/PQ HDR, quality envelope, unchanged-audio packet
    passthrough, edited-audio AAC fallback without a cut click, duration,
    aspect/resolution, alpha metadata and transparent/opaque pixel behavior.
  - Record effective VideoToolbox encoder ID and hardware flag, Metal/direct-
    pool path, stage timings including writer backpressure, cancellation, total
    elapsed time, peak RSS and thermal state. Compare the exact fixture with the
    build-143 `551,936 ms` baseline and the build-148 heat report.
  - Force hardware unavailability once and prove the localized notice appears
    before any encode or output-file creation.
  - `TF8M4Q2K7P`, `SV9E4M2Q7K`, `TF9K4M2Q8R`: on the admitted
    Release candidate, complete independent bundle/version/build/SHA readback,
    launch, current-session app and console logs, direct touch and non-empty
    subtitle-only alpha MOV readback.
# HAR922C001 — harness audit

- PASS: Studio AGENTS 203→106 lines (37.2% fewer characters), current global HAR0922A01 rules/configuration readback, documentation validation and diff checks. Repeated reads/builds and unmatched-selector checks are now covered by the existing workflows. Evidence: `ios/Reports/HAR922C001/audit.md`; this is not an app/runtime or measured throughput PASS.

# NSF922V001 — controlled voice-filter validation

## NSF922L002 — measured noise steps: remaining gates

- Implementation and iPad simulator validation passed: WebRTC 5 steps / Clear Voice 4 steps, original raw settings preserved, speech enhancement unchanged. `noise-steps-final.xcresult`: 88 passed, 0 failed/skipped. The 420-output matrix and selection rationale are in `ios/Reports/NSF922V001/noise-step-decision.md`.
- [ ] Listen to the merged groups and verify the final steps on the physical iPad. Maximum measured representative deviation is 4.94dB for WebRTC and 0.94dB for Clear Voice v4; these are approximation errors, not noise-removal gains or proof of perceptual equivalence. Clear Voice's new 140-output measurement retains raw representatives 1/2/5/10 (`ios/Reports/ALL922P002/clearvoice-v4-step-candidates.json`). All 20 selected cross-engine combinations and both single-engine selections were measured across 14 inputs (406 outputs).

## Remaining full media-validation gates

- [ ] Complete Photos and Files screen-import/menu execution for all 12 noisy inputs on the simulator and iPad; keep permission, selector and source-identity gaps separate from product failures.
- [ ] Resolve or explicitly accept the remaining WebRTC/combined quality limitations; compare equal-volume audio and assess speech endings, muffling and metallic artifacts. Current 406-output scoring: 21 PASS, 3 FAIL at default raw5, 382 report-only. Clear Voice v4 passes 8/8 sustained-noise cases (3.02–5.93dB reduction); combined passes 7/8 (EN fan +10dB: -1.31dB SI-SDR change); WebRTC passes 6/8 (EN fan0: 2.26dB reduction; EN fan+10: 2.95dB reduction / -1.77dB SI-SDR). Evidence: `ios/Reports/ALL922P002/selected-combinations-analysis/`. Objective scores alone do not close listening quality.
- Clear Voice v4 engine/streaming and 140-output matrix: 23 tests passed, no failures/skips (`ios/Reports/ALL922P002/clearvoice-levels.xcresult`). The previous unsmoothed floor fails the new stationary-noise regression's independent negative control; clean speech after silence retains its prior error baseline.
- Integration r2: 186 executed tests passed with no skips. Its four individually named Swift Testing ContentViewModel selectors did not match because `()` was omitted; no PASS is claimed for those names. Corrected selectors all executed in `frozen-focused-r4.xcresult`: 160 tests, 155 passed, 5 failed, zero skipped. Original export/filtered playback, waveform pin/cancel and independent-source permutation tests passed. Five coordinator tests expected no entry packet; assertions now verify the new canonical entry packet explicitly; `coordinator-r5.xcresult` passes 56/56 with zero failures/skips. Simulator synchronous document work p95 1.092ms/max 1.187ms; density p95 0.977ms/max 1.033ms. Debug retained consumer is disabled, so these are not physical presentation results.
- Photos v4: 42 app outputs completed; independent decoded PCM hashes match the corresponding Files outputs 42/42. Scores retain the same three default-strength limitations. Evidence: `ios/Reports/ALL922P002/photos-files-v4-parity.json` and `photos-v4-analysis/`. This does not prove picker/menu interaction.
- [ ] Complete cancel/retry, project switch, save/reopen, bypass and playback observation on the identifiable development candidate. Install/readback remains separate from these runtime gates.
- Evidence and measured results: `ios/Reports/NSF922V001/`. This 20-second experiment does not close the long real-Photos-project crash gate.

## ALL922P002 — retained waveform and export focused evidence

- r4 explicitly matched every requested selector: original export versus filtered playback, preview-cache routing, waveform entry pin/cancel, clip reorder Undo, three LumaFusion export cases, ripple trim save/reopen/export and independent audio-source permutation passed. Full r4: 160 tests, 155 passed, 5 coordinator assertion failures, zero skipped.
- r5 verifies canonical entry publication plus reordered preview/cancel; coordinator suite 56/56 passed. No app source was changed to suppress the entry publication.
- Mac recovery assets/writer round-trip domain test passed in integration-r2; an actual Mac application reopen remains unverified.
- Menu run r1 matched the wrong XCTest class and executed zero tests: no evidence. Corrected `ProjectOpenVideoLoadUITests` selectors ran in filter-menu-r2: playback+cut passed (frames 181→242, zero stagnant samples), Files skipped because picker filename was not found, Photos failed on a scrolled-away Start All gate after its first VAD input completed. The test harness now accepts an exact extension-hidden display name while retaining full post-import filename validation, and uses the already-proven visible header-button gate path. Files/Photos rerun is queued as filter-menu-r3; no PASS claimed yet.

## ALL922P002 — quality improvement decision and native-rate probe

- Owner selected additional comparison/improvement before deployment; the three quality failures are not accepted release limitations.
- Reconstructing moderate APM full-wet from actual half-wet outputs predicts EN fan+10 SI-SDR delta -7.337dB (half-wet -1.773dB). Increasing blend alone is rejected as an improvement candidate. This is a quantized-output inference, not a new native run: `ios/Reports/ALL922P002/webrtc-mix-probe/report.md`.
- `testWebRTCNativeRateDiagnostic` and nine WAV inputs added for actual16/32/48kHz half/full-wet comparison and memory/file PCM parity. Executed in `webrtc-native-rate-r1.xcresult`: 1/1 test passed, zero skips; all nine native-rate inputs have exact memory/file PCM parity. Eighteen half/full-wet outputs were scored. EN fan+10 remains below the speech-preservation gate at all three rates; sample-rate conversion alone is rejected.
- Menu r3: Files filename selection progressed but import completion log was absent; Photos first VAD input completed, then Start All header coordinate hit the translation tab because retained scroll placed the target outside its visible content. These remain harness failures/gaps, not completed menu proof.

- VAD-conditioned dry/wet prototype: all four tested mode/blend variants failed the eight sustained-noise gates because stationary noise frequently triggered speech; not adopted.
- Phase-preserving APM magnitude-mask prototype (Python, reconstructed native wet): 8/8 sustained-noise gates passed at blend0.7, attenuation3.646–7.019dB, SI-SDR changes+1.821–5.506dB. This is not shipping/app proof. A bounded Swift/Accelerate prototype is being compared before integration. Evidence: `ios/Reports/ALL922P002/webrtc-mix-probe/phase-probe-scores.json`.
