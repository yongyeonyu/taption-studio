# Taption 00.04.19 (428)

- Release app version: `00.04.19`
- Document version: `00.04.19-ios`
- App build number: `428`
- Candidate source: the local candidate commit containing this checkpoint.

## FINALiER 변경 사항

- 스티커 42개 분류에 3,641개를 제공하고 겹친 이모티콘에서 바로 편집하거나 삭제할 수 있습니다.
- 말풍선을 텍스트 효과로 옮기고 글꼴과 크기, 줄바꿈에 맞춰 표시합니다.
- 중복 자막과 짧은 자막의 검사 및 자동 생성 처리를 개선하고 무음 삭제 시 앞 자막을 늘립니다.
- 중단된 번역의 원문을 검증해 이어받고 누락된 Apple 번역 응답을 다시 요청합니다.

## Evidence status

- iPad device candidate with local finalier-kit 8862a0d. See ios/Reports/PAD428QA01/result.md.
- Verify signing, installed provenance, project preservation, sticker groups, bubble sizing and font changes on iPad.
- Pending field checks for caption generation, gap edits and translation recovery.
