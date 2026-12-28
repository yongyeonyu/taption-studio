# Taption 00.04.20 (429)

- Release app version: `00.04.20`
- Document version: `00.04.20-ios`
- App build number: `429`
- Candidate source: the main commit containing this checkpoint.

## FINALiER 변경 사항

- 빈 자막과 자막 사이의 빈 구간을 같은 방식으로 편집합니다. 빈 구간을 삭제하면 앞 자막이 다음 자막 시작까지 늘어납니다. 직접 나눈 공백은 맞닿은 경계만 합칩니다.
- 빈 구간에서 입력을 시작하고 취소하면 자막이 추가되지 않습니다. 길이를 조절할 때 관련 없는 빈 구간은 프로젝트에 저장하지 않습니다.
- 기존 프로젝트의 자막과 공백 경계를 보존하고 SRT와 화자 정보의 순서와 시간을 맞춥니다.
- 캐릭터와 소품 조합을 구분하고 직선, 화살표, 여행, 식사, 프레임, 라벨 등 새 스티커 148종을 추가했습니다. 지역 명소에서 국내외 777곳을 검색할 수 있습니다.

## Evidence status

- TestFlight candidate with finalier-kit 8862a0d. Source checks are recorded in GAPUNI1228, STKMIX1228 and PLNSYN1228.
- Verify the version checkpoint, sticker resources, subtitle edits, project round trips and the 896 KB Release stack gate on this commit.
- Verify the signed archive, IPA identity, Apple processing and internal group visibility separately. See ios/Reports/TFGAP1228A/result.md.
- Physical iPad checks for keyboard input, touch editing, sticker placement and playback remain open. App Store review and public release are separate.
