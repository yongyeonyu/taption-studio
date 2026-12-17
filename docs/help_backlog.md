# Help backlog

Notes for the final Help rewrite. One section per feature; each work thread appends its own. The app Help is not edited from here.

## Clip drag unification and timeline layers (LAYDRG1205: stage 1 in source 2026-12-05, not yet on a device; layers not implemented)

Owner decisions 2026-12-05: track count is unlimited, the separate Clip Edit
mode is deleted and clips reorder in place, drag unification ships before
layers. Plan: https://claude.ai/artifact/SR9jwCAAPApAViEcrxnpZQ. Source of
truth for stage 1: `ios/Reports/LAYDRG1205/result.md` (branch
`claude/project-thread-9xgkkm` until merged). Do not write Help from the
"later stages" list before that behavior ships.

Stage 1, Help will need to explain:

- Clip reorder on the main timeline: hold a clip's name bar for 0.4 s to lift
  it (one haptic tick, a highlighted copy follows the finger), drag sideways to
  change its order, release to place it. The other clips, the waveform and the
  subtitles shift live while dragging. A short drag without the hold still
  scrubs. Same rule as subtitle segments.
- Returning the clip to where it started, or lifting without moving, changes
  nothing and adds no undo step. One placed reorder is one undo step.
- Dragging into the left or right fifth of the screen scrolls the timeline at a
  fixed speed.
- If the new order breaks a transition between two clips, the app asks before
  removing that transition; Cancel puts the clips back.
- Not available while playing, while a batch job or an export locks the
  document, when there is only one clip, or (overview zoom) on clips whose name
  bar is not drawn: select the clip first or zoom in.
- The Clip Edit button (film with pencil) in the special column is gone, with
  its thumbnail panel. The row now holds only the transition button.
- Stale Help to rewrite: tour card "specialClipEdit" and hands-on step
  "clipReorder" still describe the Clip Edit button (`help.tutorial.core.*`,
  `help.practice.clipReorder.what`, `help.practice.clipReorder.point`). Only
  their anchors were changed so they no longer point at a missing button; the
  hands-on step still completes when the clip order changes.
- Keyboard: the existing move-clip-left/right shortcuts are unchanged.

Later stages (not implemented), Help will need to explain once shipped:

- Magnet: what a dragged piece sticks to (cut boundary, playhead, layer edge),
  that it holds until pulled clearly away, and the single haptic tick.
- Layers: overlay lanes (video, pictures) above the main clip, sound lanes
  (music, effects, narration) below, with no fixed limit on their number; how
  to add, move, trim and delete a piece.
- Moving a clip between the main track and an overlay lane.
- Overlay position and size on the preview (drag, two-finger pinch).
- Sound piece volume and fades.
- Vertical scrolling of lanes and folding a lane; lane header buttons (mute,
  hide, lock) are icon-only, so Help carries their meaning.
- Export: a project with layers is re-encoded where layers overlap; a project
  without layers keeps lossless smart-cut. Originals are never changed.
- Opening the same project in BOKKI Editor and back.

## Playback speed bar and search speeds (SPDSLD1205, implemented 2026-12-05, not yet on a device)

Source of truth: `docs/project_reference/boundaries/editor-timeline.md`
"Playback speed slider boundary", `ios/Reports/SPDSLD1205/result.md`.

Help will need to explain:

- Hold Play for one second: a speed bar appears next to the transport (below
  it when the bottom menu is at the top, above it otherwise). Hold Play for one
  second again to hide it. A short tap on Play still plays and pauses.
- Slide or tap on the bar to set the playback speed: right is faster, left is
  slower. This never follows the "Invert Trackpad Direction" setting.
- Range x0.1 to x4.0 in 40 equal steps of 0.1; x1.0 is normal speed. The bar
  shows the current value and marks x1.0, x2.0, x3.0 and x4.0.
- A finger on the bar changes only the speed; the trackpad under it does not
  move the playhead.
- The speed stays while the bar is hidden and while playback stops and
  starts. It returns to x1.0 when the app is launched again. It changes
  preview playback only: export and subtitle timing are not affected.
- Voices keep their pitch at every speed.
- The hare and tortoise buttons are gone.
- Fast search (double-tap on the trackpad, keep the second tap down, drag
  sideways): its top speed is Settings "Fast Search Maximum Rate" (x2 to x6),
  and its direction follows "Invert Trackpad Direction", like ordinary
  scrubbing.
- Slow search (hold a finger still on the trackpad, then drag): its speed is
  Settings "Detail Search Rate" (x0.1 to x1.0), and its direction follows
  "Invert Trackpad Direction". Before 2026-12-05 it ignored that setting and
  ran at a fixed speed.
- Minimal Help edits already made so nothing shipped is false: the playback
  row sentence (`help.tutorial.core.playback.body`) and the hands-on step
  "playbackSpeed" (was "searchMode"). Its animation
  (`help-touch-widget-slide-17`) still draws the old two-state toggle and
  should be redrawn as hold, then slide.

## 외부 AI (BYOA: 내 API 키로 Claude 연결) (FEAT-028, 소스에 있음, Release에서는 아직 닫혀 있음)

상태 2026-12-05: 1~3단계가 소스에 있고 시뮬레이터 단위 테스트까지만 확인했습니다.
AI 탭은 Release 빌드에서 닫혀 있고 Debug 실행 인자
`-FinalierExternalAIConnectionPreview`로만 열립니다. 화면·실제 키·실기기는 미확인이니,
탭을 여는 배치가 나갈 때 이 절을 화면과 대조한 뒤 도움말을 쓰세요. 기준 문서:
`docs/product_behavior/EXTERNAL_AI_CONNECTION_DESIGN.md`,
`docs/product_behavior/EXTERNAL_AI_SUBTITLE_REVIEW_POLICY.md`,
`docs/project_reference/boundaries/speech-analysis.md` "External AI connection boundary",
`ios/Reports/BYOA1130P1`, `BYOA1204P2`, `BYOA1204P3`의 `result.md`.

### 1. 연결

- 위치: 설정 > AI > 제공자 > "외부 AI 연결". Claude만 연결할 수 있고 나머지는 "추후 지원".
- Claude API 키를 공백 없이 한 줄로 입력하고 "키 저장". 저장 뒤에는 "키 교체", "키 삭제".
- 키는 iCloud 키체인에 저장되어 같은 Apple 계정으로 로그인한 기기와 동기화됩니다.
  프로젝트 파일이나 앱 설정에는 들어가지 않습니다.
- "연결 확인"은 사용자가 누를 때만 실행되고 자막 글을 보내지 않습니다
  (모델 조회 1회, 토큰 생성 없음). 성공하면 "연결됨: 모델 이름".
- 요금: 채팅 구독과 별개로 내 Anthropic API 계정에 청구됩니다.
- 코드: `ios/Taption/UI/Release/Features/ExternalAI/ExternalAIConnectionCoordinator.swift`,
  `ExternalAIConnectionSectionView.swift`, `ExternalAIConnectionStrings.swift`;
  `ios/Taption/Core/Release/ExternalAI/ExternalAICredentialStore.swift`,
  `ExternalAIClaudeTransport.swift`.

### 2. 프로젝트별 허용

- "이 프로젝트에서 외부 AI 허용" 스위치. 기본값 꺼짐.
- 저장된 프로젝트를 열어야 고를 수 있습니다.
- 이 기기에만 남는 설정이고 프로젝트 파일에는 저장되지 않습니다
  (다른 기기에서는 다시 켜야 함).
- 꺼져 있으면 다듬기·번역 검토는 아무것도 준비하거나 보내지 않습니다.
- 코드: `ios/Taption/Core/Release/ExternalAI/ExternalAIConsentStore.swift`.

### 3. 자막 다듬기

- 흐름: "자막 다듬기" → "보낼 내용 확인"(자막 개수·글자 수, "요금은 내 API 계정에
  청구됩니다") → 보내기 → 진행 n/m → 제안 목록에서 고를 줄 선택 → "n개 적용".
- 적용 전에는 아무것도 바뀌지 않습니다. 적용은 실행 취소 한 번으로 모두 되돌립니다.
- 글만 바뀝니다. 타이밍, 프레임, 화자는 그대로입니다.
- 마침표 규칙: 문장 끝 마침표는 지우고, 문맥상 필요한 "!", "?", "~"는 살립니다.
- 보낸 뒤 자막을 고치면 "자막이 바뀌어 적용하지 않았습니다. 다시 실행하세요."
- 코드: `ExternalAIPolishSession.swift`, `ExternalAIPolishSectionView.swift`,
  `ExternalAIPolishStrings.swift`; `Core/Release/ExternalAI/ExternalAIPolishTask.swift`,
  `ExternalAIPolishCoordinator.swift`, `ExternalAIClaudeTransport+Polish.swift`;
  적용은 `SubtitleBulkTextEditBridge`.

### 4. AI 번역 검토

- 위치: 번역 탭, 미리보기 트랙 카드 아래 "AI로 번역 검토". 번역이 켜져 있고 완료된
  최신 번역 트랙이 선택되어 있을 때만 나옵니다.
- 흐름은 다듬기와 같습니다: 보낼 내용 확인(줄 수·글자 수) → 보내기 → 진행 →
  수정 전/후 목록에서 선택 → 적용.
- 선택한 번역과 그 원본 자막을 함께 보냅니다. 바뀌는 것은 번역 글뿐이고, 원본 자막,
  타이밍, 화자는 그대로입니다.
- 실행 취소 한 번으로 적용 전 번역으로 돌아가고, 다시 실행으로 다시 적용됩니다
  (BYOA1204P3, 2026-12-05). 저장하면 그 시점의 번역이 저장됩니다.
- 적용 뒤 번역 언어를 지우거나 번역을 새로 만들면, 그 적용에 대한 실행 취소는
  번역을 건드리지 않고 지나갑니다.
- 보낸 뒤 번역이나 자막이 바뀌면 "번역이나 자막이 바뀌어 적용하지 않았습니다."
- 코드: `ExternalAITranslationReviewSession.swift`, `ExternalAITranslationReviewSectionView.swift`,
  `ExternalAITranslationReviewStrings.swift`;
  `Core/Release/ExternalAI/ExternalAITranslationReviewTask.swift`,
  `ExternalAITranslationReviewCoordinator.swift`;
  적용·실행 취소는 `ContentViewModel+SubtitleTranslation.swift`
  (`replaceReviewedSubtitleTranslationTrack`, `restoreSubtitleTranslationTexts`)와
  `UX/Release/SubtitleEditHistory.swift` (`SubtitleTranslationTextEdit`).

### 5. 보내는 것 / 보내지 않는 것

- 보내는 것: 허용한 프로젝트의 자막 글(번역 검토는 번역 글 + 원본 자막 글)뿐입니다.
- 보내지 않는 것: 영상, 소리, 프로젝트 파일. 연결 확인도 자막을 보내지 않습니다.
- 받는 곳은 `api.anthropic.com` 한 곳이고, 캐시·쿠키·자격 증명 저장 없이 보냅니다.
- **제공자 조건(출처, 2026-12-04 확인):**
  - 학습 금지: Anthropic Commercial Terms B항 "Anthropic may not train models on
    Customer Content from Services."
    <https://www.anthropic.com/legal/commercial-terms>
  - 보관: API 입력·출력은 30일 안에 삭제됩니다. 예외로 이용 정책 위반으로 표시된
    내용은 최대 2년 보관될 수 있습니다.
    <https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data>
  - 도움말에 쓸 때는 이 두 출처와 예외를 함께 적고, 약관이 바뀌었는지 출시 전에
    다시 확인합니다.
- 코드: `Core/Release/ExternalAI/ExternalAITransport.swift`
  (`ExternalAIEphemeralHTTPClient`), 감사 `ios/Scripts/audit_external_ai_subtitle_review_policy.py`.

### 6. 오류 메시지와 해결법

| 메시지 | 뜻과 해결 |
|---|---|
| 키 없음 / "먼저 API 키를 입력하세요." | 키를 입력하고 저장 |
| "키를 공백 없이 한 줄로 입력하세요." | 붙여넣은 키의 공백·줄바꿈 제거 |
| "저장된 키를 읽지 못했습니다…" | 기기 잠금을 풀고 다시 시도 |
| "제공자가 키를 거부했습니다…" | 키가 틀렸거나 폐기됨. Anthropic 콘솔에서 확인 후 "키 교체" |
| "이 키에는 이 요청을 보낼 권한이 없습니다." | 키의 권한·작업 공간 확인 |
| "API 계정에 결제 문제가 있다고…" | Anthropic 계정의 결제 수단·잔액 확인 |
| "이 계정에서는 해당 모델을 쓸 수 없습니다." | 계정의 모델 사용 권한 확인 |
| "요청이 너무 많습니다…" | 잠시 기다린 뒤 다시 실행 |
| "지금은 제공자 서비스를 쓸 수 없습니다…" / "제시간에 응답하지 않았습니다." | 나중에 다시 실행 |
| "인터넷에 연결되어 있지 않습니다." | 네트워크 연결 후 다시 실행 |
| "중간에 멈췄습니다. m개 중 n개 묶음을 마쳤습니다." | 끝난 묶음의 제안은 적용할 수 있음. 나머지는 다시 실행 |
| "자막이 바뀌어 적용하지 않았습니다…" / "번역이나 자막이 바뀌어…" | 보낸 뒤 내용이 바뀜. 다시 실행 |
| "먼저 '이 프로젝트에서 외부 AI 허용'을 켜세요." | AI 설정에서 프로젝트 허용을 켬 |

코드: `Core/Release/ExternalAI/ExternalAITransport.swift` (`ExternalAITransportFailure`),
문구는 위 세 `*Strings.swift`와 `Language/screens/video_analysis.json`.

## Subtitle segment look (SEGPRO1205, in `main` since PR #30, not yet on a device)

Owner chose "시안 B" 2026-12-05. Mockup: https://claude.ai/artifact/DckiyPL6PzkvLUmu1FJ2Ma.
Source of truth: `docs/product_behavior/SUBTITLE_SEGMENT_UX_SCENARIO.md` "Boundary arrows".

Help will need to explain:

- Handles (the end-caps with a small chevron) appear only on the selected
  segment and the one under the playhead. Other segments look clean, but their
  left and right edges can still be dragged to trim; the handle appears while
  the edge is pressed.
- The thin coloured stripe on the left of a segment is the speaker's colour.
  When the timeline is zoomed far out, segments become bars in that colour, so
  who speaks where is visible at a glance. No stripe when speakers are off or
  the line has no speaker.
- A dashed box is silence (no subtitle). Tapping it selects it and the outline
  turns solid.
- The small typing-effect mark sits at the top-left of a segment, above the
  left handle. Tapping it turns the effect on or off as before.

## Silence segments: resize with the arrows (SILARW1205)

- A silence segment has the same two edge arrows as a subtitle segment. They
  appear when the segment is wide enough for both.
- Drag an arrow inward: only the silence shrinks; the neighbouring subtitle
  stays and the freed time shows as a new silence segment.
- Drag an arrow outward: the silence grows and pushes its neighbour, like a
  subtitle arrow.
- The middle of the silence keeps its own actions: tap "+" to add a subtitle
  there, hold to move the silence.
- A silence segment too narrow for its arrows: zoom in first.
- Undo restores each change.

## 꾸미기: text stickers, emoji and handwriting (TXTDCR1205, in source 2026-12-08, not yet on a device)

- Where: subtitle style panel, 꾸미기 tab. Subtitles stay as they are; a
  sticker is a separate item on top of the video.
- Add: tap a text sticker, emoji or shape; it starts at the playhead and
  lasts three seconds. 자막으로 스티커 만들기 copies the caption under the
  playhead into a sticker over the same time; the caption stays.
- Edit on the video: tap to select, drag to move, pinch to resize, two-finger
  rotate; it snaps to the centre and to other stickers. The tab edits the
  selected sticker's text, colour, size, opacity and entrance animation, and
  can duplicate, bring forward/back, lock, keep or delete it.
- 손글씨: write with Apple Pencil or a finger (pen, pencil, marker, crayon,
  highlighter; colour and line width); 쓴 그대로 재생 replays it stroke by
  stroke at the speed it was written.
- 내 스티커: the bookmark keeps the selected sticker for every project; hold
  one to remove it.
- Export: stickers are burned into the exported video exactly as the
  preview shows them. Undo/redo covers every change.
- Emoji artwork: Microsoft Fluent Emoji (MIT), listed in the notices.

## 저장 공간 상세 (STRGBD1206, 2026-12-06)

도움말에 반영할 내용입니다. 도움말 본문은 아직 고치지 않았습니다.

- 위치: 설정 > 시스템 > "저장 공간 상세" 카드 ("음성 인식 모델 저장 공간" 아래).
- 보여 주는 것: 합계와 항목별 용량. 앱 본체, 설치된 모델 각각(Whisper 인식 모델,
  번역용 Qwen 모델, 화자 모델), 모델 부속 파일(토크나이저, 내려받는 중인 파일),
  Core ML 컴파일 캐시, 캐시, 임시 파일, 프로젝트와 문서, 기타 앱 데이터.
- 합계는 iPadOS 설정 > 일반 > iPad 저장 공간에 보이는 앱 용량과 거의 같습니다.
  기기가 실제로 차지한 크기(할당 크기)로 셉니다.
- 설치하지 않은 모델은 줄이 없습니다.
- 이 카드는 보기 전용입니다. 줄이는 방법은 기존 그대로입니다.
  - 모델: "미사용 모델 삭제" 또는 AI 설정에서 모델별 삭제.
  - 캐시, 임시 파일, Core ML 컴파일 캐시: "캐시 비우기" (Core ML 캐시는 다음 실행 때 정리될 수 있음).
  - 프로젝트와 문서: 프로젝트 브라우저에서 프로젝트 삭제.
- Core ML 컴파일 캐시는 모델을 처음 실행할 때 iPadOS가 만드는 파일이며, 지워도
  다음 실행 때 다시 만들어집니다(첫 실행이 느려짐).
- 코드: `Core/Common/Diagnostics/AppStorageBreakdown.swift`,
  `UI/Release/Features/StorageBreakdown/`, 문구 `Language/screens/settings.json`
  (`settingsStorageBreakdown*`).

## 카오모지 피커 (KAO1125A01, 377부터 앱에 있음; 괄호 경고 예외는 2026-12-08 소스)

도움말에 반영할 내용입니다. 도움말 본문은 여기서 고치지 않았습니다. 지금
도움말에는 자막 편집 6번째 장(`help-subtitle-editing-slide-6`)에 두 문장이 있습니다.

- 여는 곳: 자막을 입력하는 동안 화면 키보드 도구 줄의 웃는 얼굴 버튼. 키보드와
  커서는 그대로 있습니다.
- 찾기: 분류 10개(기쁨·웃음, 슬픔·눈물, 화남, 놀람·당황, 사랑·애정, 인사, 동물,
  액션, 기타, 퓨전)를 고르거나, 그 분류에서 많이 쓰는 태그를 누릅니다. 태그는
  모든 분류에서 찾습니다.
- 찾는 낱말 줄은 테두리와 커서가 있는 입력 중인 칸으로 보입니다. 누르는 칸이 아니고,
  키보드를 치면 바로 찾습니다(KAOFLD1209, 2026-12-09 소스).
- 글자로 찾기 (KAOSRC1208, 2026-12-08 소스, 388 다음 빌드부터): 창을 연 채로
  같은 키보드로 낱말을 치면 그 낱말로 찾습니다. 카오모지 글자, 태그, 분류
  이름에서 찾고, 문자 그림 탭에서는 그림 이름, 태그, 분류 이름에서 찾습니다.
  띄어 쓴 낱말은 모두 맞아야 합니다. 친 낱말은 창의 돋보기 옆과 자막 양쪽에
  보이고, 하나를 고르면 그 낱말이 고른 것으로 바뀝니다. 낱말을 치는 동안에는
  태그 칩이 숨습니다. 따로 누르는 검색 칸은 없습니다. 지금 도움말의
  "검색하거나"는 이 동작에 맞춰 "낱말을 쳐서 찾거나 태그를 눌러 찾거나"로
  고치면 됩니다. 이 방식은 대표님이 2026-12-08에 확정하셨습니다.
- 고르지 않고 닫기 (KAOCLR1208, 2026-12-08 소스, 388 다음 빌드부터): 창의 닫기
  버튼이나 도구 줄의 웃는 얼굴 버튼으로 고르지 않고 닫으면, 찾으려고 친 낱말이
  자막에서 지워지고 커서가 창을 열기 전 자리로 돌아갑니다. 창을 열기 전에 있던
  글자는 그대로입니다. 창을 연 채로 줄을 바꾸거나 24자 넘게 쓰면 찾는 낱말이
  아니라 자막으로 보고 지우지 않습니다. 자막 입력 자체를 끝내서 창이 닫힌
  경우에는 지우지 않습니다.
- 넣기: 하나를 누르면 커서 위치(선택한 글자가 있으면 그 자리)에 들어가고 창이
  닫힙니다. 되돌리기 한 번으로 빠집니다.
- 저장과 내보내기: 보통 자막 글자입니다. SRT로 내보냈다가 다시 가져와도 그대로입니다.
- 경고: 고른 카오모지의 괄호는 "괄호 포함" 경고를 띄우지 않습니다. 직접 쓴
  `(웃음)` 같은 괄호는 그대로 알립니다. 말줄임표 정리 규칙을 켜도 카오모지 안의
  …는 바뀌지 않습니다.
- 안 되는 경우: 외장 키보드를 쓰면 키보드 도구 줄이 없어서 피커도 없습니다.
- 태그는 한국어입니다. 영어 화면에서도 한국어 태그가 보입니다.
- 같은 창의 "문자 그림" 탭은 ART1125A01입니다.
- 데이터: fontvibe-kaomoji (CC BY 4.0), 도움말의 오픈소스 고지에 있습니다.

## 문자 그림 (ART1125A01, 2026-11-29 병합; 경고 예외는 2026-12-08 소스)

도움말에 반영할 내용입니다. 도움말 본문은 여기서 고치지 않았습니다. 지금 도움말에는
문자 그림 설명이 없습니다.

- 여는 곳: 자막 입력 중 키보드 도구 줄의 웃는 얼굴 버튼 > "문자 그림" 탭.
- 찾기: 분류 5개(동물, 얼굴·표정, 액션, 사물·음식, 인사·메시지)와 태그 칩. 모두 26개입니다.
- 넣기: 하나를 누르면 그림이 자기 줄들로 들어갑니다. 앞뒤 글자와는 줄이 나뉩니다.
  자막이 20줄을 넘게 되면 들어가지 않습니다.
- 모양: 그 자막만 고정폭 글꼴(D2Coding)로 그립니다. 다른 자막의 글꼴은 그대로입니다.
  그림 줄이 넘칠 때만 글자 크기를 줄이고, 그림 전체가 화면 높이의 80% 안에 들어옵니다.
  같은 자막에 있는 보통 문장은 글자를 줄이지 않고 여러 줄로 나뉩니다(ARTWRP1209,
  2026-12-09 소스).
  굵게와 화자 표시(아바타, 이름)는 그림에 붙지 않습니다.
- 그림으로 남는 조건: 그림의 줄을 한 줄까지만 고쳐도 그림으로 봅니다. 두 줄 이상
  고치면 보통 자막이 되어 앞 공백이 정리될 수 있습니다.
- 내보내기: 자막을 입힌 영상에서 모양이 그대로 나옵니다. SRT로 저장하면 "문자 그림은
  다른 앱에서 모양이 달라질 수 있다"는 안내가 뜹니다. FINALiER로 다시 가져오면 앞 공백이 유지됩니다.
  같은 안내가 Final Cut Pro 묶음(zip) 저장, 번역 SRT 내보내기, 대기열의 SRT 출력을
  마쳤을 때도 뜹니다(ARTSRT1208, 388 다음 빌드부터). 문자 그림이 없으면 뜨지 않습니다.
- 경고: 문자 그림 자막에는 글자 수, 줄 수, 괄호 같은 자막 경고가 뜨지 않습니다.
  화면에 나오는 시간이 너무 짧을 때만 알립니다.
- 텍스트 정리(공백 정리 등)는 문자 그림을 건드리지 않습니다.
- 글꼴: D2Coding 1.3.2 (SIL OFL 1.1), 도움말의 오픈소스 고지에 있습니다.

## 익명 사용 통계 (PHG1208A01, 2026-12-08 소스, 아직 기기 확인 전)

도움말에 아직 없는 내용입니다. 다음 도움말 개정 때 개인정보 항목에 넣습니다.

- 앱이 보내는 것: 앱 시작, 어느 화면에 들어갔는지, 끝난 기능(내보내기, 자동
  자막, 프로젝트 열기·저장, 설정 변경, 도움말 열기)과 그 결과, 사용자에게 보인
  실패의 종류, 오래 걸린 작업의 시간. 크기·길이·개수는 구간으로만 보냅니다.
- 보내지 않는 것: 영상·음성·자막 내용, 파일 이름과 경로, 프로젝트 이름, 화자
  이름, 위치, 광고 식별자. 화면 녹화(세션 리플레이)는 하지 않습니다.
- 식별: 설치할 때 만든 무작위 ID 하나. 계정이나 기기 식별자와 연결하지 않습니다.
- 문제 신고는 그대로입니다: 사용자가 동의하고 보낼 때만, 신고마다 새 무작위 ID.
- 끄기(대표님 결정 2026-12-08): 설정 > 시스템 > "익명 사용 통계 보내기". 기본은
  켜짐입니다. 끄면 그 자리에서 전송이 멈추고 앱을 다시 켜도 꺼진 상태가
  유지됩니다. 다시 켜면 이어서 보냅니다. 직접 보내는 문제 신고는 이 스위치와
  별개입니다.
- 문제 신고 안내 문장을 "이 신고 자료는 동의하고 보내기나 파일 공유를 누른
  뒤에만 전송됩니다."로 바꿨습니다(신고에 한정된 문장임을 분명히 함). 도움말에
  같은 뜻의 문장이 있으면 다음 개정 때 맞춥니다.

## 클라우드 음성 인식, 베타 (FNR1207A01, 2026-12-08 소스, 실제 호출·기기 확인 전)

도움말에 아직 없는 내용입니다. 다음 도움말 개정 때 자동 자막과 개인정보 항목에 넣습니다.

- 기본은 기기 내 인식이고 아무것도 보내지 않습니다. 클라우드 인식은 사용자가
  직접 켤 때만 씁니다(베타).
- 켜는 곳: 설정 > 시스템 > "클라우드 음성 인식 (베타)"(ELB1212A01, Cartesia·ElevenLabs). 자기 Cartesia API
  키를 넣어 저장하고(키는 이 기기의 키체인에만 보관) "자동 자막에 Cartesia
  사용"을 켭니다. 켤 때 "오디오가 Cartesia 서버로 전송됩니다"를 확인합니다. 키가
  없으면 "키 필요"로 보이고 켤 수 없습니다.
- 쓸 때: 자동 자막을 시작하면 매번 "오디오를 Cartesia로 보낼까요?"를 묻습니다.
  "보내기"는 영상에서 뽑은 오디오만 보냅니다(영상, 파일 이름, 프로젝트 이름은
  보내지 않음). "기기에서 인식"을 누르면 평소처럼 기기에서 인식합니다. 처음
  "보내기"를 누른 프로젝트는 그 프로젝트의 클라우드 인식에 동의한 것으로
  기록됩니다.
- 실패하면(네트워크 없음, 키 거부, 사용 한도, 응답 지연, 서버 오류) 한 줄 안내와
  함께 기기 내 인식으로 다시 진행합니다.
- 자막 대기열 작업은 항상 기기 내 인식입니다.
- 알릴 것: Cartesia 약관상 계정에서 제외 요청을 하지 않으면 오디오와 결과가
  보관되고 모델 개선에 쓰일 수 있습니다. 무보관은 Cartesia Enterprise 계정만
  가능합니다. Cartesia 요금은 사용자의 Cartesia 계정에 부과됩니다.
- 도움말의 "미디어는 기기를 떠나지 않습니다" 계열 문장은 "기본은 기기 내 처리,
  클라우드 인식을 켜고 보내기를 누를 때만 오디오 전송"으로 고쳐야 합니다.

## 맞춤법 교정에 기기 내 언어 모델 사용 (QWNOPN1208, 2026-12-08 소스, 실기기 확인 전)

도움말에 아직 없는 내용입니다. 다음 도움말 개정 때 맞춤법 검사 항목에 넣습니다.

- 자동 자막이 끝나면 지금처럼 맞춤법이 의심되는 낱말에 물결 밑줄이 생깁니다.
  번역용 로컬 모델(Qwen3)을 받아 둔 기기에서는 이어서 그 모델이 자막을 한 번 더
  읽고, 고칠 낱말을 같은 밑줄로 더합니다.
- 모든 처리는 이 기기 안에서만 하고 아무것도 보내지 않습니다.
- 글을 자동으로 바꾸지 않습니다. 밑줄 낱말을 눌러 제안을 고를 때만 바뀌고,
  실행 취소로 되돌릴 수 있습니다.
- 모델을 받지 않았거나 메모리가 4GB보다 적은 기기에서는 기존 검사만 동작합니다.
- 띄어쓰기나 구두점만 고치면 되는 줄은 고칠 자리에 강조색 점선 밑줄이 생깁니다
  (맞춤법은 빨간 물결 밑줄). 누르면 "지금 줄"과 "고친 줄"을 함께 보여 주고
  "수락"을 누를 때만 바뀝니다. "무시"를 누르면 그 제안만 사라집니다. 한꺼번에
  모두 수락하는 버튼은 없습니다.
- 줄 제안은 글자와 순서를 바꾸지 않습니다. 낱말을 바꾸거나 뜻을 고쳐 쓰는 제안,
  문자 그림과 이모티콘이 든 줄의 제안은 보이지 않습니다.
- 제안 하나를 적용하면 지금은 다른 밑줄도 함께 사라집니다(다음 자동 자막 때 다시
  검사). 고칠지 정해야 합니다.
- 교정 팝업 아래에 한 줄 안내가 나옵니다. 모델이 없으면 "제안을 더 받으려면 자동
  자막 메뉴의 번역 탭에서 로컬 언어 모델(약 1GB)을 받으세요. 모든 처리는 이
  기기에서 하며 아무것도 전송하지 않습니다.", 모델이 있으면 "이 기기의 로컬 언어
  모델 제안이 포함됩니다. 아무것도 전송하지 않습니다." 메모리가 4GB보다 적은
  기기에는 안내가 나오지 않습니다.

## 이모티콘 캔버스 (EMOCNV1209, 2026-12-09 소스, 실기기 확인 전)

도움말에 아직 없는 내용입니다. 위 "꾸미기" 항목의 "자막 스타일 패널, 꾸미기 탭"
설명은 이 항목으로 바뀝니다(탭은 없어졌습니다).

- 어디: 글로벌 캔버스 바로 아래 한 줄. 스티커, 말풍선, 손글씨가 시간 순서대로
  막대로 보입니다. 가로 위치는 위 글로벌 캔버스와 같습니다(영상 전체가 한 줄).
- 겹치는 항목은 줄을 나누어 쌓입니다(최대 4줄, 그 이상은 마지막 줄을 함께 씀).
- 종류 구분: 글자 스티커, 말풍선, 그림 스티커, 손글씨, 도형이 밝기와 작은 그림으로
  구분됩니다.
- 추가: 줄 오른쪽 끝의 더하기 버튼(①)을 누르면 자막 목록 자리에 추가 메뉴가
  나옵니다(현재 자막으로 스티커, 손글씨, 내 스티커, 글자 스티커, 이모지, 도형).
  고르면 재생 위치에 들어가고 선택됩니다.
- 수정: 막대를 누르면 선택되고, 자막 목록 자리에 수정 메뉴가 나옵니다(내 스티커에
  저장, 복제, 맨 앞/맨 뒤, 잠금, 삭제, 글자, 색, 크기, 불투명도, 등장 효과).
  영상 위의 스티커를 눌러도 같은 메뉴가 나옵니다.
- 돌아가기: 메뉴 왼쪽 위의 뒤로 버튼(②)을 누르거나 영상의 빈 곳을 누르면 자막
  목록으로 돌아갑니다.
- 시간 옮기기: 막대 가운데를 끌면 길이는 그대로 시간만 옮겨집니다. 막대가 충분히
  넓을 때 양 끝을 끌면 그쪽 길이가 바뀝니다. 손을 떼면 한 번에 적용되고 실행
  취소 한 번으로 되돌아갑니다.
- 한계: 이 줄은 영상 전체를 한 줄에 보여 주므로 긴 영상에서는 막대가 좁고, 끌어서
  맞추는 정밀도가 낮습니다. 잠근 항목과 자막에 붙은 항목은 끌 수 없습니다.
  줄 오른쪽 끝 더하기 버튼 아래에 놓인 막대는 영상 위에서 눌러 선택합니다.
  터치 위젯이 아주 낮은 화면(키보드 편집 화면 포함)에서는 이 줄이 보이지 않습니다.
- 사진·GIF 파일 넣기는 아직 없습니다.

## Cohere Transcribe 음성 인식 엔진, 베타 (CTR1208A03, 2026-12-08 소스, 2026-12-10 시뮬레이터 확인·출시 빌드 공개, 실기기 확인 전)

도움말에 아직 없는 내용입니다. 다음 도움말 개정 때 자동 자막 항목에 넣습니다.

- 2026-12-10부터 출시 빌드에서 보입니다(대표님 2026-12-09 결정). 설정의 AI
  탭은 계속 닫혀 있고, Cohere는 자동 자막 메뉴로 옮겼습니다.
- 기본 음성 인식 모델을 받지 않았어도 Cohere 모델만 받아 켜면 자동 자막이
  시작됩니다. 단, Cohere가 실패했을 때 돌아갈 기본 모델이 없으면 그 실행은
  실패로 끝나고 사유가 표시됩니다.
- App Store 영향(대표님 확인 필요, 변경은 대표님 몫): 설명·새 기능 문구에
  "선택형 기기 내 인식 엔진(베타)"을 넣을지; 심사 노트에 모델을 앱 밖에서
  내려받는다는 점(Nano 약 530MB, 2.0 약 4.3GB, 사용자가 누를 때만)을 적을지.
  개인정보 라벨은 영향 없음으로 봅니다(오디오를 보내지 않고, 다운로드는 모델
  파일을 받기만 함).

- 기본 음성 인식 엔진은 그대로입니다. Cohere Transcribe는 사용자가 직접 켤
  때만 쓰는 기기 내 엔진입니다(베타). 오디오는 어디로도 보내지 않습니다.
- 켜는 곳: 아래 메뉴의 자동 자막 > "자동 자막" 탭, 음성 인식 모델 목록 아래
  "Cohere Transcribe (베타)". 모델 두 개가
  보입니다. "Cohere Transcribe 2.0 Nano"(다운로드 약 530MB)와 "Cohere
  Transcribe 2.0"(다운로드 약 4.3GB). "다운로드"로 받은 뒤 "자동 자막에 …
  사용"을 켭니다. 한 번에 한 모델만 켤 수 있습니다. "삭제"로 받은 파일을
  지웁니다.
- "Cohere Transcribe 2.0"은 메모리 12GB 이상 기기에서만 고를 수 있습니다. 그
  밖의 기기에는 "이 모델은 메모리가 12GB 이상인 기기가 필요해서 이 기기에서는
  고를 수 없습니다."가 보이고 다운로드 버튼이 없습니다.
- 저장 공간이 모자라면 다운로드를 시작하지 않고 안내합니다. 받은 파일이
  검증에 실패하면 지우고 안내합니다.
- 한계(선택 화면에도 적혀 있음): 자막 시각은 말한 구간의 시작과 끝을
  따릅니다. 컷할 때 자막을 정확한 단어에서 나누는 것처럼 단어 단위 시각이
  필요한 기능은 이 엔진으로 만든 자막에서 쓸 수 없습니다. 한 구간 안에 문장이
  여러 개면 문장 경계 시각은 글자 수 비례 추정입니다.
- 실패하면(모델 없음·검증 실패, 기기 미지원, 발화 구간을 찾지 못함, 인식
  오류) 한 줄 안내와 함께 기본 엔진으로 다시 진행합니다. 모델이 일부 구간에서
  인식을 일찍 멈추면 "Cohere가 N개 구간에서 인식을 일찍 멈췄습니다. 해당
  자막을 확인해 주세요."를 보여 줍니다.
- 자막 대기열 작업은 항상 기본 엔진입니다. 클라우드 인식(Cartesia)을 보내기로
  확인한 실행에서는 Cartesia가 우선합니다.
- 오픈소스 고지에 "Cohere Transcribe 2.0 models"(Apache-2.0)가 추가됐습니다.

## PADINK1216 · 손글씨 터치패드 (소스 반영, 기기 확인 전)

영상에서 이모티콘 캔버스의 추가 메뉴로 손글씨를 열면 재생을 멈춥니다.
하단 터치패드에 손가락 하나나 Apple Pencil로 쓰면 영상에 바로 보입니다.
두 손가락으로 좌우로 밀면 필기 영역이 이동합니다. 확인하면 현재 위치에
한 항목으로 추가되며 취소하면 버립니다. 영상이 없으면 전체 화면에 씁니다.
