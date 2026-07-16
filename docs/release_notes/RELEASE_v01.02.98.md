# RELEASE v01.02.98

Release app version: `01.02.98`
Document version: `01.02.98-ios`
App build number: `330`

Status: `SMALL_FIRST_CANDIDATE` / `NOT_UPLOADED`

## 무엇인가 — kpd-main 재구성 1단계 (오너 지시)

kpd-main이 main보다 **59커밋 / 266파일 / +18,122줄** 앞서 있었다. 9개 phase 기능 추가와
작은 변경이 한 덩어리로 묶여 있어서, 검증이 14단계 순차 큐가 되고 컴파일 실패 하나가
전체를 막는 구조였다.

오너 지시로 그 덩어리를 갈랐다. **이 후보는 작은 것만** 담는다:

| | 파일 | 추가 줄 |
|---|---|---|
| kpd-main 전체 | 266 | +18,122 |
| **이 후보** | **57** | **+1,394** |

phase 기능 추가 9개(TTS·저장구조·화자분리·Batch Studio·음성인식·대본모드·폰트·클립이동·
인프라게이팅)는 **kpd-main에 그대로 남아 있고 순서만 뒤로** 밀렸다. 이 후보가 main에
올라가면 kpd-main을 그 위로 rebase해서 phase들을 살린다. **버려진 작업은 없다.**

## 실린 것 (11커밋, main 위 체리픽)

### 팔레트 / 테마
1. `style(palette)` 다크 베이스를 클로드 채팅톤 램프로 재조정 — app #262624 / panel #30302E /
   popup·elevated #3B3A37 / recessed #1F1E1C / toolbar #2B2B29
2. `style(popups)` 하드코딩 near-black #090A0B 17곳 → `EditorChromePalette.darkPopupSurface`
3. `style(chrome)` 새 램프 위 표면 역할 분화, 편집바 코너 블리드 수정
4. `feat(theme)` **4테마 색-패밀리** — 테마를 바꾸면 기능 색 계열 전체가 함께 움직인다
   (clipEmphasis / subtitleCutTint / silenceLane / infoAccent / selectedGap). blue 테마는
   기존 색을 그대로 보존하며, `EditorAccentThemeRoleTests`가 박제한다.
5. `style(playhead)` 시간/프레임 위젯·자막 미리보기 위젯 배경을 램프 최암색으로
6. `feat(theme)` **시안 액센트 스윕** — 하드코딩 `Color.cyan` 126곳/19뷰를 팔레트로.
   앱 소스 `Color.cyan` 0건. `EditorAccentCyanSweepSourceTests`가 재유입을 차단한다.

### 성능 (핫패스)
7. 플레이헤드 스냅의 무변경 쓰기가 에디터 트리 전체를 무효화하던 것 차단
8. 자막 인덱스 캐시를 O(N) 내용 해시가 아니라 source revision으로 키잉
9. 핫패스에서 환경 dict·디바이스 프로파일 재생성 중단

### 정리 / 수정
10. `refactor(chrome)` 미사용 `keyboardOverlay*` 팔레트 토큰 제거
11. `fix(keyboard)` 정착된 편집모드 hide 누름이 첫 누름에 닫히도록

## 재구성 중 발견 — 기록해 둘 것

체리픽 11건 중 **10건이 충돌 없이** 떨어졌다. 팔레트 3커밋은 애초에 phase 머지보다 앞에
있어서 당연했고, perf·4테마·플레이헤드톤도 phase와 무관했다.

**시안 스윕만 2파일에서 충돌**했다. 원인은 스윕 자체가 아니라 그 diff가 phase 코드를
문맥으로 물고 있었기 때문이다 — `SubtitleStylePanelView+Speaker.swift`는 phase11이 추가한
화자분리/이모지 섹션(J4/J5)을, `VoiceInputPanelComponents.swift`는 phase8(R1~R8)의 변경을
문맥에 포함하고 있었다. main엔 그 코드가 없으니 어긋나는 게 정상이다.

해결은 diff를 우겨넣지 않고 **main 버전에 같은 규칙을 다시 적용**했다(35곳: 11+24).
그 결과 이 후보의 스윕은 main의 실제 코드에 맞춰 재계산된 것이지, kpd-main 스윕의 복사가
아니다. **kpd-main을 rebase할 때 이 두 파일은 다시 충돌할 것이고, 그때는 phase 쪽 코드가
정답이다.**

## 검증

- KPD 정적: 앱 소스 `Color.cyan` **0건** · `validate_version.sh` **PASS** (01.02.98) ·
  게이트 4단계 전부(AppVersion, pbxproj 8/8, 릴리즈노트)
- phase 누수 없음 확인: TTSSynthesizing / FluidAudio / BatchStudio / taptionproj 전부 0파일.
  (`FontCatalog`는 원래 main에 있던 것으로 확인 — 누수 아님)
- 신규 파일은 릴리즈노트와 테스트뿐
- **build-unverified** — 빌드/기기 검증은 Dex

## Dex 검증 게이트

이 후보는 **눈으로 보이는 변화가 팔레트/테마에 집중**돼 있다.

1. **기본(blue) 테마**: 배경이 #262624 계열로, 팝업 17곳 톤 통일, 팝업 CTA·선택박스·테두리가
   시안 → 페리윙클 `#7AA2F7`. 이건 **의도된 변경**(오너 확정, C1 스와치 승인분).
2. **4테마 순환** (설정→Display): blue→orange→green→yellow에서 클립박스·컷경계 화살표·가위
   틴트·무음 레인·자막 레인·선택 갭·줌 배지·인식 텍스트가 한 몸으로 전환. blue 복귀 시 기존과 동일.
3. **화이트모드**: 액센트 채움 위 텍스트 가독성(`accentOnPrimary`로 바뀜).
4. **perf**: 스크럽/재생 시 회귀 없음(체감). LOD 저줌 A/B 목표 input p95 <30ms 측정 가능.
5. **키보드**: 편집모드에서 `<<`/`>>` → 정착 후 hide 누름이 첫 누름에 닫히는지.
6. 회귀: Display 탭 크래시(92 픽스) 유지.

**PASS 시 이 후보를 main으로 승격.** 그다음 kpd-main을 새 main 위로 rebase하면 phase 9개가
그 위에 다시 정렬된다.
