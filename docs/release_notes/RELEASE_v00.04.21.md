# Taption 00.04.21 (430)

- Release app version: `00.04.21`
- Document version: `00.04.21-ios`
- App build number: `430`
- Candidate source: the main commit containing this checkpoint, based on dec3846a1.

## FINALiER 변경 사항

- 자막과 무음 구간이 많은 프로젝트에서 컷 경계를 맞추고 클립을 이동할 때 반복 계산과 메모리 복사를 줄였습니다.
- 자막 수정안에서 시작이나 종료 시간이 생략되면 기존 시간과 비교해 실제로 달라진 내용만 제안합니다.
- 테마별로 선택한 자막, 재생 버튼과 팝업의 글자와 배경 대비를 개선했습니다. 재생 헤드 옆 문구는 설정에서 켜고 끌 수 있습니다.
- 음성 입력을 시작하지 않고 편집 화면을 닫을 때 재생 중인 오디오 설정을 유지합니다.
- BOKKI BYOA 연동 모듈을 1.0.1로 업데이트했습니다.

## Evidence status

- TestFlight candidate with finalier-kit 8862a0d. Prior source checks are recorded in RFOPT1229A and MAIN1229A1.
- Verify the version checkpoint, subtitle timing, theme contrast, playhead state, voice input and the 896 KB Release stack gate on this commit.
- Verify the signed archive and IPA against the candidate revision, then confirm Apple processing and Internal group visibility. See ios/Reports/TF4301229A/result.md.
- Physical iPad checks for editing, playback, audio recovery and project reopening remain open. App Store review and public release are separate.
