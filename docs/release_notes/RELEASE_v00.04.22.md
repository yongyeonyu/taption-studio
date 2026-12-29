# Taption 00.04.22 (431)

- Release app version: `00.04.22`
- Document version: `00.04.22-ios`
- App build number: `431`
- Candidate source: the main commit introducing this checkpoint on top of f93d2f69f.

## FINALiER 변경 사항

- 프로젝트와 설정을 저장할 때 기존 폴더 이름의 대소문자를 그대로 사용합니다. 두 폴더에 서로 다른 자료가 있으면 각각 보존합니다.
- 일괄 자막 작업에서 같은 초에 같은 크기로 바뀐 SRT 파일도 다시 확인합니다.
- 클립 재정렬 시 자막이 분할되지 않고 원래 식별자가 모두 유지되는 경우 반복 계산을 줄였습니다.
- 이모티콘 캔버스에서 스티커 구간을 짧게 눌러 편집하거나 겹친 항목을 선택하는 동작을 개선했습니다.
- 자르기와 삭제에 관한 한국어 및 영어 도움말 제목을 보완했습니다.

## Evidence status

- iPad verification candidate with finalier-kit 8862a0d. PATH1229A1 records pre-cut simulator checks and round trips on copies of existing projects.
- Verify the version checkpoint, signed build, device backup, installed version and launch provenance for the same commit.
- On iPad verify project and settings preservation, save and reopen, subtitle timing, canvas selection, grid, stickers, bubble typography and hardware export. Record executed tests and remaining checks in PAD431QA01.
- Device interaction, listening and external service checks require individual evidence. This cut does not include a distribution upload.
