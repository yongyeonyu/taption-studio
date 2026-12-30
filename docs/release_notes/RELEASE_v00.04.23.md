# Taption 00.04.23 (432)

- Release app version: `00.04.23`
- Document version: `00.04.23-ios`
- App build number: `432`
- Candidate source: the main commit introducing this checkpoint on top of 7aae4d2a3.

## FINALiER 변경 사항

- 클립을 줄이면 잘린 구간을 음영으로 표시합니다. 재생 헤드와 눈금은 잘린 프레임을 건너뛰고 다음 클립에서 이어집니다.
- 클립을 옮기면 연결된 자막과 이모티콘도 함께 이동합니다. 클립을 선택하고 체인 아이콘을 누르면 기준 클립과 시작 위치를 바꾸거나 개별 또는 전체 항목의 재생 시각을 고정할 수 있습니다.
- 클립을 줄일 때 가려진 자막과 이모티콘은 길이를 다시 늘리면 복원됩니다. 연결 상태와 숨겨진 구간을 프로젝트와 편집 기록에 보관합니다.

## Evidence status

- iPad verification candidate with finalier-kit 8862a0d. TRIM1230B1 and LINK1230B1 record pre-cut checks. The latter includes nine package copies and host-side trim, reorder, restore and pin checks.
- PAD432QA01 must verify the checkpoint, signature, build provenance, backup, installation, version readback and launch against this same commit.
- On a duplicate iPad project, check clip reordering, both trim edges, partially and fully hidden cues and artwork, length restoration, save and reopen, then compare rendered video and SRT timestamps to the playable timeline.
- Physical interaction and export require separate evidence. This cut includes no distribution upload.
