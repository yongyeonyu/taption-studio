# Taption 00.04.13 (422)

- Release app version: `00.04.13`
- Document version: `00.04.13-ios`
- App build number: `422`
- Candidate source: the local main commit introducing this note (DUPCAP1226 on 3ebc8fe7e, finalier-kit a86cd74).

## FINALiER 변경 사항

자동 자막 생성 시 경계에서 반복되는 문구를 정리합니다. 현재 자막의 글자 중 절반 이상이 앞이나 뒤 자막에 같은 순서로 나타나면 빨간 경고 삼각형을 표시합니다. 저장된 문구는 검사만으로 변경되지 않습니다.

## Evidence status

- Isolated Swift checks for generation, lint and severity ran before the cut. See `ios/Reports/DUPCAP1226/result.md`.
- Pending candidate gates include signed iPad build, over-install, app and data readback, recent project warning and popup checks. See `ios/Reports/DUPPAD1226/` for device evidence and checklist 2A for carried checks.
- No distribution requested.
