DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T012458Z-cpd
TIMESTAMP=2026-07-07T01:24:58Z
COMMITS=c712c0143,80304c136

```
DEX_REVIEW_READY
역할: 크피디
범위: 연결된 iPad automation 로그 기반 자막 편집 UX 두 건 (owner 직접 요청) — 경계 드래그 무음 갭 처리 + 무음 삭제 리플

로그 취득: 실기기 app 컨테이너에서 pull
- `xcrun devicectl device copy from ... --source tmp/TaptionTemporaryWorkspace/Diagnostics`
- Automation/latest.jsonl (~9MB) 분석. iCloud TaptionLogs 폴더는 비어 있음.

수정 파일:
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift
- ios/Taption/UI/Release/ContentViewModel+SilenceSegmentEdit.swift
- ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift
- ios/TaptionTests/UI/ContentViewModelTests+Edit.swift

결론:
owner가 직접 지시한 두 가지 자막 타임라인 편집 동작을 구현·커밋했습니다. 둘 다 자막 타이밍 편집(비디오/NLE 클립 컷팅 아님)이며 로그로 재현 확인 후 수정했습니다.

findings:

[1] 경계 드래그: 무음 갭 넘어 스냅 시 덮치기 오발 (commit c712c0143)
- 증거: `subtitle_boundary_drag_release_resolved`에서 `single_gap_attachment_frame` 설정 + `final_target_source="single_gap_attachment"`인데도 `is_overwrite_triggered=true`, `result="merge_popup_requested"`, `overwritten_segment_ids` 존재.
- 원인: 프리뷰 경로(+Drag.swift:192)는 `singleGapAttachmentFrame != nil`이면 overwrite proposal을 nil로 막지만("single silence gap close must preview as a plain snap"), 릴리즈 경로(:475)는 이 게이팅 없이 finalTargetFrame에서 proposal을 무조건 재계산 → 프리뷰는 스냅, 릴리즈는 덮치기 팝업의 불일치.
- 수정: 릴리즈도 `singleGapAttachmentFrame != nil && finalTargetSource == "single_gap_attachment"`이면 releaseProposal=nil로 게이팅 → 무음 갭 무시하고 이웃 자막 경계로 스냅-확장만. singleEdgeMove cursor override 케이스는 finalTargetSource 조건으로 배제.
- 테스트: finishBoundaryDragAcrossSingleGapToNextSubtitleSnapsWithoutOverwritePopup 추가(단독 통과, exit 0).

[2] 무음 삭제: 양옆 자막 있을 때 리플-클로즈 (commit 80304c136)
- owner 결정(AskUserQuestion): 트리거=기존 무음 삭제 버튼, 당기는 방식=오른쪽만 왼쪽에 붙이기.
- 수정(SilenceSegmentEdit.swift deleteSilenceSegmentByAbsorbingSubtitleNeighbors의 .absorbBetweenSubtitles): 기존 midpoint absorb(양쪽 늘려 흡수, 타임라인 길이 유지) → 리플로 교체. 왼쪽 자막 고정, 오른쪽 자막+이후 전체를 무음 길이만큼 앞으로 이동(delta = right.start - left.end), 이후 세그먼트 간격 보존, 타임라인 축소. 텍스트/길이 보존.
- 범위 제한: "양옆의 자막세그먼트" 문구 반영해 한쪽 이웃만 있는 leading/trailing(.absorbIntoNext/.absorbIntoPrevious)은 기존 stretch-to-edge 유지. 인접 gap-row 병합 경로(persisted)도 미변경.
- 로그: `ripple_delta_frames` 필드 + `mode="ripple_right_to_left"` 추가.
- 테스트: 기존 absorb 테스트를 리플 기대값으로 갱신(deleteSubtitleRowOnGeneratedSilenceSegmentRippleClosesGapPullingRightNeighborLeft), 다중 세그먼트 spacing 보존 테스트 추가. leading/trailing/adjacent-gap 기존 테스트 3개 그대로 통과.

검증:
- 앱 빌드 exit 0(기존 libvlc 링커 경고만).
- [2] 무음 관련 테스트 5개 개별 통과.
- [1] 신규 테스트 및 인접 기존 테스트 단독 통과. 단, SubtitleFrameTrackGestureManagerTests 스위트는 병렬 실행 시 시뮬레이터 부트스트랩 크래시("kill before establishing connection")로 기존부터 flaky — 제 변경 stash한 baseline에서도 full-suite에서 동일 실패, 개별 실행은 exit 0/65 오감. 개별 통과로 확인.

defer / 덱스 확인 포인트:
- [1] 릴리즈 게이팅이 singleEdgeMove(세그먼트 이동) 경로와 상호작용하지 않는지 최종 확인(현재 finalTargetSource 조건으로 배제). git diff로 프리뷰/릴리즈 대칭성 검토 권장.
- [2] 리플로 타임라인이 축소되면서 비디오 길이는 고정 → 마지막 자막 뒤 trailing silence gap이 커지는데(자막 타이밍만 이동, 컷팅 아님), 이 UX가 의도인지 확정. 신규 테스트는 inter-subtitle 간격 보존만 assert.
- [2] 함수명 deleteSilenceSegmentByAbsorbingSubtitleNeighbors가 between 케이스에선 이제 리플이라 명칭이 부분적으로 오해 소지(단일 이웃 케이스는 여전히 absorb). 최소 diff 위해 개명 보류 — 필요시 후속.
- 기존 SubtitleFrameTrackGestureManagerTests 스위트 병렬 flakiness는 이번 변경과 무관한 test-infra 이슈(.serialized 도입 등 별도 항목 후보).
- 이 두 커밋은 owner 직접 승인 동작이라 KPD가 바로 랜딩. build/behavior 증거는 위와 같고, broad simulator regression은 미확장.
```
