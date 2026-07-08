DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260707T002947Z-cpd
TIMESTAMP=2026-07-07T00:32:21Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260707T002947Z-cpd.json

I have what I need for both scope items: the Execution Grouping section (ACTION_ITEMS.md lines 144-262) and the two dirty files in full. Here is my bounded handoff.

DEX_REVIEW_READY
역할: 크피디
범위: ACTION_ITEMS grouping + current dirty false-confidence review

읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (lines 1-868 only; grouping section 144-262 fully read, item defs 869-1550 unread)
- ios/Taption/UI/Release/SubtitleFrameTrackGestureManager+Drag.swift (full)
- ios/TaptionTests/UI/SubtitleFrameTrackGestureManagerTests.swift (full)
- (grep) singleEdge/singleEdgeMove owner map across ios/Taption

결론:
- 두 개의 dirty 테스트가 "green tautology"로 퇴화해 false confidence 위험이 있습니다. 이름은 positive-behavior(Prefers/Keeps)를 보증한다고 말하지만, 각자의 인라인 코멘트가 "new strict contract"에서 흥미로운 분기가 skip되고 그냥 candidateTargetFrame을 반환한다고 자백합니다. 즉 회귀가 나도 통과합니다.
- ACTION_ITEMS grouping 자체 구조(A-F)는 일관되나, live-item count와 order 목록이 어긋납니다(16 vs 15). Group 배치에서 item 15가 어떤 그룹에도 명시되지 않습니다.
- Bash/Edit 미사용(계약 준수). git diff를 직접 못 돌려서, 아래 test 코멘트가 committed인지 uncommitted 부분인지는 단정하지 않습니다. 다만 두 파일 모두 `M` 상태이고 현재 파일 내용 기준 false-confidence 위험은 실재합니다.

findings:
1. [test / false-confidence, HIGH] SubtitleFrameTrackGestureManagerTests.swift:7 `finishBoundaryDragPrefersRawSingleGapCloseOverSmoothedOverwriteProposal`
   - raw=60, candidate=61, magnet off. `correctedBoundaryDragFinishFrame`의 guard(+Drag.swift:913)는 `resolveForDrag(targetFrame: candidate=61) != nil`을 요구하는데, 코멘트(line 33)가 인정하듯 61은 proposal을 만들지 않아 guard가 실패 -> candidate(61) 즉시 반환. 결과적으로 single-gap-attachment/raw-vs-smoothed 본문(+Drag.swift:928-969)이 이 테스트에서 dead code. `#expect(finalTargetFrame == 61)`은 이름이 약속한 "smoothed overwrite proposal보다 raw single-gap close를 선호" 로직을 전혀 검증하지 못함. 그 경로가 깨져도 green.
2. [test / false-confidence, HIGH] SubtitleFrameTrackGestureManagerTests.swift:78 `finishBoundaryDragKeepsSingleGapAttachmentWhenMagnetSnappingIsEnabled`
   - raw=66, candidate=67, magnet on. 코멘트(line 104)가 "67 does not produce a proposal, correction skipped, returns candidate 67 directly"라고 자백. 즉 실제로 single-gap "attachment"를 keep하는 게 아니라 candidate를 pass-through. 이름/의도와 동작이 불일치. 이 테스트는 line 292 `...DoesNotSnapOneFrameOvershoot...`(negative test)와 동일한 pass-through를 검증할 뿐, positive attachment 보증 아님.
   - 공통 tell: positive-named 두 테스트(7, 78)가 negative-named 테스트(292, 321)와 실행상 구별 불가. 회귀 가드로서 가치 소실.
3. [docs / grouping consistency, MED] ACTION_ITEMS.md:56-57 vs 128-142
   - 헤더 `remaining live action item count: 16`, `current active order: 1 / 16`인데 `order:` 목록은 15개(1 nle-render ... 15 commercial-nle-editing-ux-adoption)만 열거. 16번째 live item이 목록에서 누락됐거나 count가 stale. 어느 쪽이든 큐 count에 대한 false confidence.
4. [docs / grouping gap, LOW] ACTION_ITEMS.md 144-262
   - blocker index는 0-13(14개)만 존재 -> order item 1-14만 커버. item 15 `commercial-nle-editing-ux-adoption`는 blocker 항목도 없고 Group A-F 배치 문장에도 명시적으로 소속되지 않음(Group E는 item 11 `nle-project-compatibility-and-multiclip-editing`만 지명). item 15의 그룹/오너 귀속이 불명확.

defer:
- [verify, 덱스 직접] preview vs release single-gap 입력 프레임 비대칭: `updateBoundaryDrag`는 `singleGapAttachmentFrameIfNearOneGapClose(requestedFrame: adjustedTargetFrame)`(+Drag.swift:183, post-snap), `finishBoundaryDrag`는 `requestedFrame: targetFrame`(+Drag.swift:439, raw)로 계산. 코멘트(475-483)는 "preview path의 gating을 mirror한다"고 하지만 입력 프레임이 adjusted vs raw로 다름. raw != adjusted인 경계 근처에서 preview는 attachment를 보여주고 release는 raw로 계산해 miss(또는 그 반대)할 여지. 현재 테스트(line 219, target 2056 -> 2057)는 raw==adjusted 지점만 커버해 이 비대칭을 못 잡음. 확정 버그로 단정하지 않음 -- 회귀 케이스 하나로 저비용 구분 실험 권장.
- [read gap] ACTION_ITEMS.md 869-1550 미열람. grouping 범위는 144-262로 완결이나, count(16) 해소 정보가 뒷장에 있을 수 있음. 3번 finding은 뒷장 확인 후 최종 판정 필요.

덱스 확인 포인트:
- finding 1,2: 이름/의도를 지키려면 (a) candidate가 실제로 proposal을 만드는 raw/candidate 조합으로 fixture를 바꿔 correction 본문을 통과시키거나, (b) "strict contract"가 이 경로를 의도적으로 죽인 것이라면 테스트를 negative-semantics 이름으로 재명명하고 dead-branch를 별도 테스트로 신규 커버. 현 상태 유지는 회귀 무방비.
- finding 3: order 목록을 16개로 맞추거나 count/active-order 표기를 15로 정정 -- 소스오브트루스 count 불일치 해소.
- finding 4: item 15의 Group 귀속/ blocker 인덱스 명시 여부 결정.
- defer 비대칭: raw != adjusted 경계 회귀 테스트 추가 여부.
- 계약상 KPD는 파일 미수정/stdout 전용. git diff/build/test 미실행(Bash 차단). committed vs uncommitted 구분은 덱스가 `git diff -- <두 파일>`로 확정 요망.
