# UI 문자열 로컬라이즈 (비-도움말)

앱의 **비-도움말** UI 문자열은 여기서 언어별로 편집한다. (도움말/온보딩 산문은 별도:
`Core/Common/Help/` — 건드리지 않음.)

## 구조

```
language/
  <lang3>/                 # 3자리 언어 코드 폴더: kor, jpn, eng, spa, ...
    <lang3>_<namespace>.json
```

- `<lang3>` → Apple `.lproj` 매핑은 `ios/Scripts/build_localization.py`의 `LANG_FOLDER_TO_LPROJ`
  (kor→ko, jpn→ja, zho→zh-Hans …).
- 한 언어의 문자열은 여러 namespace 파일로 나눠 authoring한다(메인 메뉴부터). 파일 형식:

```json
{
  "schemaVersion": 1,
  "languageID": "ko",
  "namespace": "main.menu",
  "entries": [
    { "key": "menu.file", "source": "File", "target": "파일" }
  ]
}
```

- `source` = 영어 원문(베이스). `key` = 뷰가 쓰는 안정적 네임스페이스 키(있으면).
  한 entry는 런타임 `.strings`에 최대 두 줄을 만든다: `"key" = "target";` 과 `"source" = "target";`.
  (뷰가 `uiText(AppUIStrings.x)`=source 조회, 또는 `text(key:source:)`=key 조회 둘 다 지원)

## 워크플로

1. 문자열을 해당 `language/<lang3>/*.json`에서 편집(또는 새 namespace 파일 추가).
2. `python3 ios/Scripts/build_localization.py write` → `Resources/<lproj>.lproj/Localizable.strings` 재생성.
3. `python3 ios/Scripts/build_localization.py check` → 커밋 전 JSON↔.strings 일치 확인(CI 게이트용).
4. `python3 ios/Scripts/build_localization.py report` → 언어별 미번역(gap) 목록. **번역된 언어는 스킵,
   없는 항목만 채운다.** 번역은 **정적으로 커밋**(런타임/네트워크 번역 없음).

## 마이그레이션(점진)

`build_localization.py`는 **overlay**다: 기존 `.strings`를 베이스로 두고 JSON 항목을 덮어쓴다.
따라서 아직 JSON으로 안 옮긴 레거시 `.strings` 줄은 절대 사라지지 않는다. namespace 단위로
하나씩 JSON에 옮기고 regenerate하면 diff가 딱 그 namespace만 나온다. `.strings`가 현재 진실이며
JSON은 그것과 일치하도록 seed되어 있다(드리프트 발견 시 `check`가 잡는다).
