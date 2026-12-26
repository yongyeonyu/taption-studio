# Taption 00.04.14 (423)

- Release app version: `00.04.14`
- Document version: `00.04.14-ios`
- App build number: `423`
- Candidate source: the local main commit introducing this note (EMOTRM1227 on 085c95937, finalier-kit a86cd74).

## FINALiER 변경 사항

중복 자막만 경고할 때는 타이밍 겹침 안내를 표시하지 않습니다. 짧은 이모티콘도 선택한 뒤 양끝을 끌어 길이를 조절할 수 있습니다. 이모티콘이 겹친 곳을 누르면 미리보기와 시간 범위로 편집할 항목을 선택할 수 있습니다.

## Evidence status

- Isolated Swift behavior checks passed before the cut. See `ios/Reports/EMOTRM1227/result.md`.
- Signed build, iPad over-install, data readback, BMW 740 warning and emoticon gesture checks pending at cut.
- No distribution requested.
