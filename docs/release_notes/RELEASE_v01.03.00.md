# RELEASE v01.03.00

Release app version: `01.03.00`
Document version: `01.03.00-ios`
App build number: `332`

Status: `KNOB_CLEANUP_CANDIDATE` / `NOT_UPLOADED`

## Source scope

- Rebase: feature commit `5f7b5fbe8` cherry-picked onto v331 baseline `main` (`90556feea`).
  The original branch's own v01.02.99 bump commit was dropped — that number is taken by the
  Dex baseline; this candidate re-bumps fresh to 01.03.00 (332).
- Merge conflicts: none. Source-pin anchors re-verified statically after the pick (39/39 present).

## 변경 — 오너 지시 3건 (전부 "가벼운 수정")

세 건 다 같은 성격이다: **컨트롤이 있는데 동작을 볼 수 없어서 고장난 것처럼 보이던 것**,
또는 값이 화면까지 닿지 않던 것.

### 1. 다이아몬드 핸들 위치 메뉴 삭제, 양쪽 고정
기본값이 이미 `.both`라 사실상 아무도 안 옮기던 노브를 치웠다.
`DiamondHandlePosition` 열거형과 `DiamondHandlePresentationPolicy`를 **통째로 삭제** —
설정이 그 정책의 유일한 입력이라 `resolve()`가 `(true, true)` 외엔 반환할 수 없었다.
대조: `WaveformResolution`은 **유지**했다. `DeviceResourceProfile`과
`AdaptiveEditorPresentationQuality`가 아직 쓴다. **같은 모양의 요청, 정반대 결론 — grep이 갈랐다.**

### 2. VAD 모드/고급 메뉴 삭제, 0~20 프리셋 하나만(기본 10)
범위가 **이미 0~20 기본 10**이었다. 마이그레이션 없음 — 저장된 3은 전과 똑같은 의미다.

**진짜 위험은 다른 데 있었고 하마터면 나갈 뻔했다.** `.custom` 열거형 케이스를 그냥 지웠다면
저장된 `"custom"`에서 `decodeIfPresent`가 **throw** → `EditorInterfaceSettingsStore`가 `try?`로
삼키고 기본값 반환 → **VAD를 커스터마이즈했던 바로 그 사용자들의 무관한 설정 전부**(액센트 테마,
줌 윈도우, 자석, 트랙패드 방향)가 **조용히 초기화**됐을 것이다.
열거형이 아니라 **코딩키 층에서** 고쳤다: 키를 선언하지 않으면 요청하지 않고, 요청하지 않으면
throw할 수 없다. 새 테스트로 박제했다.

프로젝트 복원이 `.custom`을 하드코딩하던 것도 제거 — `presetLevel(matching:)`이 곡선 위 블롭에서
저장된 레벨을 되찾고, 곡선 밖이면 10으로 폴백한다.

**의도적 기능 손실**: WebRTC VAD mode 0은 어떤 프리셋으로도 도달 불가(`preset()`은 mode 1/2/3만
생성). 오너가 단순화를 확정했다.

### 3. 재생 중 선택 크롬 제거, 정지 시 복귀
v322가 이미 평범한 재생 경로에서 했고, 오너의 "**~도** 삭제"는 그 게이트를 빠져나가던 경우였다.
**자막을 탭한 뒤 재생하면** `editingSubtitleID != nil`이 되면서 게이트가 열려 스트립이 재생을
따라갔다 — 가장 흔한 흐름이고, 신고된 그것이다. 루프 재생은 계획에 없던 **네 번째 페인트 id**로
샜다.

페인트 전용이다: `usesLocalizedPlaybackVisualTransaction`은 **손대지 않았고**(캐시 4개가 읽는다),
팔로우 경로는 라이브 버스를 그대로 읽어서 자동 스크롤과 플레이헤드는 무영향이다.
오너에게 **이전 지시(편집모드 하이라이트 즉시 전환)를 뒤집는다**고 알렸고, 그래도 진행을 택했다.

## 검증
- 게이트 5(추가 발견): `TaptionTests.swift`의 `versionMatchesCurrentReleaseCheckpoint`가 버전을 핀함 —
  01.03.00/332로 갱신 (v332 1차 검증에서 FAIL로 발견, 이후 버전 범프 체크리스트에 편입)
- KPD 정적: 변경 파일 전체 `swiftc -parse` PASS · JSON/plist lint PASS · `Color.cyan` 0 ·
  `validate_version.sh` PASS(01.03.00) · 삭제한 심볼의 잔존 참조 0(주석·레거시 테스트만 정당하게 남음)
- **build-unverified** — 빌드/기기 검증은 Dex

## Dex 검증 게이트 (가벼운 것 → 무거운 것)
1. **설정 → 다이아몬드 핸들 행이 사라졌는지**, 그리고 자막 경계에 **다이아몬드가 위아래 둘 다** 뜨는지.
2. **설정/영상분석 팝업에서 VAD 모드 버튼·고급 버튼이 사라지고**, 0~20 스테퍼만 남았는지.
3. **⚠️ 최우선 회귀**: 이전 빌드에서 VAD **"사용자 설정"을 골랐던 기기**에서, 업데이트 후 설정이
   **깨지지 않고 그대로 열리는지**(액센트 테마·줌·자석 등이 초기화되지 않았는지). 이게 이번 후보의
   가장 위험한 지점이다.
4. **재생 중 자막 세그먼트 스트립·에디터 행에 선택색이 전혀 안 뜨는지** — 특히 (a) 자막을 탭해서
   편집세션을 연 뒤 재생 (b) 루프 재생. **정지하면 플레이헤드 위치에 하이라이트가 돌아오는지.**
5. **재생 중 자동 스크롤과 플레이헤드는 그대로 동작하는지**(색만 없애고 팔로우는 살렸다).
