# Taption 00.04.24 (433)

- Release app version: `00.04.24`
- Document version: `00.04.24-ios`
- App build number: `433`
- Candidate source: the main commit introducing this checkpoint on top of 29c9f3f20.

## FINALiER 변경 사항

- 클립을 줄이면 잘린 구간을 음영으로 표시합니다. 재생 헤드와 눈금은 잘린 프레임을 건너뛰고 다음 클립에서 이어집니다.
- 클립을 옮기면 연결된 자막과 이모티콘도 함께 이동합니다. 클립을 선택하고 체인 아이콘을 누르면 기준 클립과 시작 위치를 바꾸거나 개별 또는 전체 항목의 재생 시각을 고정할 수 있습니다.
- 클립을 줄일 때 가려진 자막과 이모티콘은 길이를 다시 늘리면 복원됩니다. 연결 상태와 숨겨진 구간을 프로젝트와 편집 기록에 보관합니다.
- 클립 순서를 바꿀 때 기존 컷에 걸친 자막이 불필요하게 두 번 나뉘던 문제를 수정했습니다. 일반 이동과 편집 미리보기에서 같은 기준으로 자막을 처리합니다.

## Evidence status

- iPad verification candidate with finalier-kit 8862a0d. MOVCAP1230 recorded 23 host checks and compared 25 editing states on a duplicate project. Both move paths yielded 461 exported cues. Restoring the clip lengths and order reproduced the original SRT bytes.
- PAD433QA01 must verify the version checkpoint, signing, source revision, backup, installation, readback and launch on the same candidate.
- On an iPad project duplicate, verify clip reordering, both trim edges, subtitle and artwork movement, partial and full hiding, restoration, save and reopen. Inspect the actual rendered video and SRT against the playable timeline.
- Physical interaction and device exports need separate evidence. No distribution upload is included.
