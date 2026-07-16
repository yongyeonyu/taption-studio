# KPD Main 세션 인수인계 (2026-07-17 작성)

이 문서 하나로 새 세션이 작업을 이어받는다. **가장 먼저 이 문서를 끝까지 읽고, 그다음 `git log --oneline origin/main..HEAD`로 실제 상태를 확인할 것.** 문서가 코드보다 낡을 수 있으므로 충돌 시 항상 코드/`git` 상태가 정답이다.

---

## 1. 역할 계약 (가장 중요)

- **오너(대표님)**: 지시 주체. 한국어로 대화. 지시는 짧고, 의도는 UX 결과 중심.
- **KPD (이 세션)**: 오너 지시를 **소스에 직접 구현** → `kpd-main`에 커밋/푸시. **빌드·기기검증은 하지 않는다**(커밋은 build-unverified). 정적 검증(소스핀·brace·validate_version)만 책임.
- **Dex (별도 에이전트)**: 로컬 동기화 → **빌드 → iPad 설치 → 검증 결과 회신**. 검증 PASS 시 **Dex가 `kpd-main` → `main` 승격 머지+push** (오너 확정 2026-07-17).
- **절대 하지 말 것**: KPD가 `main`에 직접 push. sudo 비밀번호 취급(스크립트는 오너가 직접 실행).

## 2. 브랜치 토폴로지 v3 (오너 확정)

| 브랜치 | 소유 | 용도 |
|---|---|---|
| `main` | Dex(승격 전용) | 릴리즈 라인 = **최종 검증된 버전만** |
| `kpd-main` | KPD | 오너 요청 선반영 + phase 구현 취합. **모든 신규 작업은 여기서** |
| `action-item` | 공용 | 핸드오프 채널(문서 전용). `docs/handoff/kpd_outbox.md`(KPD 작성) / `dex_outbox.md`(Dex 작성) |

- 그 외 브랜치는 없다. phase5/6/7/8/9/10/11/12/13/14, perf/stutter, codex/flicker, LOD 등 **13개는 통합 후 삭제 완료**, 해당 세션도 전부 보관됨. **없는 브랜치를 찾지 말 것.**
- 채널 규칙: outstanding = `latest_kpd_ts > latest_dex_ts`. 타임스탬프는 `YYYY-MM-DDTHH:MM:SSZ` **초까지 필수**, 논리 시계(직전 상대 엔트리보다 큰 값)로 운용. outbox push 자체가 신호.

## 3. 현재 상태 (2026-07-17 기준)

- **kpd-main tip**: `83d266ea0` = **01.02.95 (327)**. main tip: `2e4c122be` = 01.02.92.
- **Dex 검증 대기 중**: outbox `[19:50:00Z] VERIFY_REQ v327` — **kpd-main 구현 순서 14단계 순차 큐**(오너 지시). Dex가 항목별 PASS/FAIL을 순서대로 회신할 예정. 큐 내용은 outbox 참조.
- **알려진 리스크**: 9-phase 대형 집계라 **컴파일 실패 확률이 평소보다 높다**. Dex FAIL 로그가 오면 원문 그대로 받아 kpd-main에서 즉시 수정 → 버전 bump → 재요청.

### kpd-main에 들어간 것 (main 대비)
1. **팔레트 3커밋**: 클로드 채팅톤 램프(app #262624 / panel #30302E / popup·elevated #3B3A37 / recessed #1F1E1C / toolbar #2B2B29), near-black #090A0B 하드코딩 17곳 → `EditorChromePalette.darkPopupSurface`, 표면 역할 분화, 편집바 라운드 클립.
2. **phase 통합 9개**: phase7(D1 Feature Registry/D2 SL off/U1/G1), phase5(I1~I6), phase9(E1 FontCatalog), phase13(L3/L7), phase8(R1~R8), phase10(A2/A3+VAD 에셋), phase11(J1~J6 FluidAudio), phase12(T1 .taptionproj/Q8/Q3/Q5/Q6), phase14(N1~N13 TTS).
3. **perf/stutter**: 핫패스 env-dict 제거, 자막 인덱스 캐시 revision 키, 플레이헤드 스냅 무변경 쓰기 차단.
4. **4테마 색-패밀리**(v326) + **플레이헤드 위젯 톤**(v327).

### 머지 시 내린 결정 (되돌리지 말 것)
- **phase12의 `ExportAdGatePresentation` 2줄 드랍** — 광고 전면 삭제로 타입이 없어졌음. Q3 crop preset만 취함.
- **Info.plist**: main의 최신 본문(색상 전용 런치스크린 등) 유지 + phase12의 `.taptionproj` UTType/DocumentTypes만 이식.
- **codex/fix-segment-flicker-zoom-sync는 머지 안 함** — `synchronizePublishedZoomScale`이 이미 main에 동일 반영·배선 확인됨.
- **phase7 충돌**: 설정 행 게이트는 `FeatureAvailability.isEnabled(.subtitleLearning)`(레지스트리) 채택.

## 4. 4테마 색-패밀리 시스템 (직전 작업, 이해 필수)

오너 지시: *"테마 바꾸면 같은 색상은 같이 변경 — 노랑→초록이면 노랑 계열 다. 보색도 잘 쓰고. 지금은 회색+선택색 느낌"*

`EditorAccentTheme`(blue/orange/green/yellow)이 이제 **기능 색 계열 전체**를 정의한다:

| 계열(구 색) | blue | orange | green | yellow |
|---|---|---|---|---|
| `darkAccent` 프라이머리 | #7AA2F7 | #FF9E64 | #9ECE6A | #E0AF68 |
| `clipEmphasis`(구 노랑) | yellow | #7DCFFF | #BB9AF7 | #7AA2F7 |
| `silenceLane`(구 보라) | #BF5AF2 | #F7768E | #73DACA | #FF9E64 |
| `infoAccent`(구 시안) | cyan | #73DACA | #7DCFFF | #2AC3DE |
| `subtitleCutTint` | Color.blue | =darkAccent | =darkAccent | =darkAccent |

- 배선: 팔레트 라우팅(`accentSecondary`/`selectedGap*`/`recognizedVoiceInputTextAccent`/신규 `infoAccentColor`·`clipEmphasisAccent`) + **`EditorAccentThemeRuntime.currentTheme`** 미러(스태틱 컨텍스트용 — `NLEClipStripVisualStyle`, `ScissorsTintPolicy`처럼 SwiftUI 환경을 못 읽는 곳). 미러는 `ContentViewModel.editorInterfaceSettings`의 `didSet` + init에서 기록.
- **blue 테마는 기존 색 완전 보존** — 기본 룩 회귀 0. `ios/TaptionTests/UX/EditorAccentThemeRoleTests.swift`가 박제.
- **잔여 후속**: 하드코딩 `Color.cyan` ~125곳/19뷰가 아직 팔레트를 우회 → 비파랑 테마에서 clash. 계획 문서 `docs/design/theme/C1_accent_cyan_sweep_followup.md`.

## 5. 반드시 지킬 작업 규약

### 버전 게이트 (설치 후보마다)
1. `ios/Taption/Core/Common/AppVersion.swift` — `current`/`initialBuildNumber`
2. `ios/Taption.xcodeproj/project.pbxproj` — `MARKETING_VERSION` **8곳** + `CURRENT_PROJECT_VERSION` **8곳**
3. `docs/release_notes/RELEASE_vXX.XX.XX.md` — 헤더 3줄 필수:
   ```
   Release app version: `01.02.XX`
   Document version: `01.02.XX-ios`
   App build number: `NNN`
   ```
4. `bash ios/Scripts/validate_version.sh` PASS 확인. **같은 버전 재설치는 기기에서 차단됨.**

### 정적 검증 (Dex 시간 낭비 방지)
- **소스핀 테스트**: `ios/TaptionTests/UX/NLEClipStripTimelineLayoutTests.swift` 등이 앱 소스의 **문자열 리터럴**을 grep으로 박제한다. 리팩터하면 자주 stale → 반드시 편집 후 전수 대조.
  - 양성핀(`#expect(x.contains("..."))`)이 **그 테스트가 읽는 파일들의 합집합**에 있는지 검사할 것. 파일 하나만 보면 대량 false-positive가 난다 (실제로 겪음).
  - 부정핀(`#expect(!...contains(...))`) 위반은 **내 diff가 추가한 것인지** `git diff | grep '^+'`로 구분 — 기존 소스 유래면 무시.
- **`git grep`의 `\b` 워드바운더리는 이 리포에서 오작동** → 평문 substring만 사용.
- brace 균형: `python3 -c "s=open(f).read(); assert s.count('{')==s.count('}')"`.
- 머지 가드 스크립트 패턴(최근 수정 보존 확인)을 쓰면 낡은 브랜치가 최신 fix를 revert하는 사고를 막을 수 있다.

### 코드 스타일
- 주석은 **제약/의도**만 (오너가 왜 이걸 원했는지). "이 줄이 뭘 하는지" 설명 금지.
- 새 `.swift`는 폴더에 두면 자동 컴파일(Xcode synchronized folders) — pbxproj 편집 불필요.
- 문서의 `UI-UX/`, `Editor/` 경로는 stale — 실제는 `Release/`. rg로 실경로 확인.

## 6. OPEN 항목

### Dex 레인
1. **v327 순차 큐 결과** (진행 중, 최우선).
2. **sudoers**: Dex Mac에 `/etc/sudoers.d/taption-xcuitest` 부재 → 물리 XCUITest 차단 중. **오너가 Dex Mac에서** `bash ios/Scripts/setup_xcuitest_passwordless_sudo.sh` 재실행 필요("OK: passwordless probe works" 확인). KPD는 절대 비밀번호 취급 금지.
3. **키보드 discriminator 로그**: `user_initiated_hide_forced_dismiss` 미발생 + `explicit_keyboard_hide_queued` 정상 확인 필요(수정 빌드에서 `<<`/`>>` → 숨김 재현).
4. **LOD 저줌 A/B**: 목표 input p95 82.56 → <30ms. 코드는 이미 main 포함, 측정만 남음. PASS면 오너에게 "이상 없음" 보고.
5. **시뮬 rename 테스트**: v321에서 "Rename text field missing" 1 FAIL → rename 수정 든 v322+에서 재실행.

### 오너 대기
- sudoers 재실행(위 2), phase15 가격 결정, `docs/planning_queue/owner_test_items.md` 시각 게이트(종료저장 지속성·무광고 표면·스플래시 인상·움찔 소멸 체감).

### KPD 후속 (지시 대기 or 자율)
- cyan 스윕(위 4번 잔여), K1 토큰 통일(설정·팝업 17파일 ~230 리터럴), 별도 세션에서 진행 중인 "미사용 keyboardOverlay* 팔레트 토큰 삭제"(task_c671d42c) 결과 반영.

## 7. 인프라

- **채널 워크트리**: `/Users/u_mo_c/Documents/taption/.claude/worktrees/kpd-action-item` (action-item 체크아웃).
- **Monitor**: 이전 세션은 bash `ls-remote` 루프로 Dex 회신/main 이동을 감시했다(task bvxas41k9 — 이 세션 종료 시 함께 사라짐). **새 세션에서 다시 띄울 것.** 감시 대상: `origin/action-item`의 dex_outbox 갱신, `origin/main` 이동, `origin/kpd-main` 외부 변경.
- **Dex가 워크트리를 정리한 전례** 있음 — 작업 전 항상 `git fetch` + 푸시 시 rebase 재시도.

## 8. 축적된 교훈

- **계측 먼저, 수정 나중**: 줌 진동 원인 가설 2번 틀렸고, 프로브(`model_sync.published_zoom_scale` 478/478)를 심고 나서야 잡았다.
- **비대칭이 단서**: 키보드 숨김 버그는 형제 경로(터치/드래그)는 클리어하는데 경계점프만 안 하는 비대칭에서 원인이 드러났다.
- **오너의 "느낌" 보고는 대개 실재**: "움찔움찔"=publish floor 19Hz, "검은 잔여물"=코너 투명부로 비친 순검정 부모 배경. 코드에서 반드시 물리적 근거를 찾아낼 것.
- **동시 세션이 같은 워크트리/main을 만진다** — fresh read 후 편집, 최종 검증은 HEAD로.
