# Taption Language 편집 안내

앱 안에서 사용자에게 보이는 메뉴, 버튼, 안내문, 접근성 문구와 도움말은
`Language/screens/*.json`에서 화면별로 편집합니다.

## 폴더

```text
Language/
  README.md
  screens/
    home.json
    projects.json
    timeline.json
    subtitles.json
    subtitle_style.json
    video.json
    video_analysis.json
    voice.json
    settings.json
    import_export.json
    help.json
    common.json
    internal.json
```

각 항목은 다음 형태입니다.

```json
{
  "variable": "editorHomeMenuTitle",
  "source": "Home",
  "eng": "Home",
  "kor": "홈",
  "jpn": "N/A",
  "spa": "N/A",
  "fra": "N/A",
  "deu": "N/A",
  "por": "N/A",
  "hin": "N/A",
  "zho": "N/A"
}
```

- `variable`: 코드와 연결되는 고유 변수명입니다. 변경하지 않는 것을 권장합니다.
- `source`: 기존 코드가 조회할 때 쓰는 안정적인 원문 값입니다. 변경하지 마세요.
- `eng`: 영어 베이스입니다. 반드시 실제 문구가 있어야 합니다.
- `kor`: 한국어입니다. 유료 한국어 공개 후보에서는 모든 shipping 및
  accessibility 문구가 사람이 작성·검수된 값이어야 합니다.
- `jpn`, `spa`, `fra`, `deu`, `por`, `hin`, `zho`: 각각 일본어, 스페인어,
  프랑스어, 독일어, 포르투갈어, 힌디어, 중국어(간체)용 ISO 639-2 3글자
  prefix입니다.
- `N/A`: 직접 번역이 아직 없다는 뜻입니다. 화면에는 `N/A`가 노출되지
  않습니다. 내부 개발 후보와 한국어 이외의 미완성 언어에서는 영어가 먼저
  표시되고 Apple 온디바이스 번역 결과를 캐시할 수 있습니다. 런타임 번역은
  유료 한국어 공개 후보의 copy 정본이나 검수 증거가 될 수 없습니다.
- `{value1}`, `{value2}`, `{count}`, `{filename}` 같은 표시는 실행 중 실제
  파일명·개수·오류 내용이 들어가는 자리입니다. 문장 안에서 위치는 옮겨도
  되지만 삭제하거나 이름을 바꾸면 실제 값이 빠지므로 그대로 유지합니다.

도움말 항목에는 `kind`, `topicID`, `slideID`, `imageName` 같은 화면 구성
필드가 추가로 있습니다. 번역 문구만 바꿀 때는 언어 필드만 편집하면 됩니다.

## 편집 후 반영

```bash
python3 ios/Scripts/build_localization.py write
python3 ios/Scripts/build_localization.py check
python3 ios/Scripts/build_localization.py report
```

`report`에서 public shipping 언어의 `N/A`가 0인지 별도로 확인합니다. 현재
공개 우선 언어는 영어와 한국어입니다.

`write`는 앱 번들용 `.strings`와 `LanguageCatalog.json`을 만듭니다.
생성된 `ios/Taption/Resources/*` 파일은 직접 편집하지 않습니다.

새 기능이나 도움말을 추가한 뒤 누락된 항목을 화면 파일에 자동으로 보태려면:

```bash
python3 ios/Scripts/seed_language_catalog.py
```

이 명령은 기존 `eng`/`kor` 및 예약 언어 값을 덮어쓰지 않고, 새 변수만
추가합니다. 이후 화면 분류와 문구를 검토하고 `write`를 실행합니다.
