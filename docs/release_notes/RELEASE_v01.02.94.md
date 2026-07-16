# RELEASE v01.02.94

Release app version: `01.02.94`
Document version: `01.02.94-ios`
App build number: `326`

Status: `THEME_FAMILY_CANDIDATE` / `NOT_UPLOADED`

## 4테마 색-패밀리 시스템 (오너 지시)
테마 전환 시 단일 액센트만이 아니라 **기능 색 계열 전체가 함께 이동** (보색 설계):

| 계열(구 색) | blue(기존과 동일) | orange | green | yellow |
|---|---|---|---|---|
| 프라이머리/자막 | #7AA2F7 | #FF9E64 | #9ECE6A | #E0AF68 |
| 클립강조(구 노랑) | yellow | #7DCFFF | #BB9AF7 | #7AA2F7 |
| 무음(구 보라) | #BF5AF2 | #F7768E | #73DACA | #FF9E64 |
| 정보(구 시안) | cyan | #73DACA | #7DCFFF | #2AC3DE |

- 적용 경로: 팔레트 라우팅(accentSecondary/selectedGap*/recognizedVoice/신규 infoAccentColor·clipEmphasisAccent) + **EditorAccentThemeRuntime** 미러(스태틱 컨텍스트: 클립 선택박스·컷 경계 화살표·가위 틴트·클립 점프 액센트 12곳 무변경 추종) + 글로벌 캔버스 레인·줌 배지 직결.
- blue 테마는 기존 색 **완전 보존**(기본 룩·가위 핀 불변) — EditorAccentThemeRoleTests로 박제.
- 잔여: 하드코딩 시안 ~125곳 전면 스윕은 C1 후속 문서대로 별도 진행.

## Dex 게이트
- 설정→Display에서 4테마 순환: 클립박스/가위/무음레인/자막레인/선택갭/줌배지/인식텍스트가 **한 몸으로** 바뀌는지. blue 복귀 시 기존과 픽셀 동일.
- v325 집계 게이트 전부 유효 (이 후보가 v325를 포함·대체).
