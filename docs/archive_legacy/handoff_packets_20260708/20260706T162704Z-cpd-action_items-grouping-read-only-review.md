DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T162704Z-cpd
TIMESTAMP=2026-07-06T16:30:04Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T162704Z-cpd.json

역할: 크피디
범위: ACTION_ITEMS grouping read-only review
읽은 파일:
- AGENTS.md
- docs/agent_communication/cooperation.md
- docs/planning_queue/ACTION_ITEMS.md (전체 1356줄, live 15항목 + owner decision queue)

결론:
- 권장 실행 그룹 수: **6개 fan-out 그룹 (A–F)** + 병렬 배치에 넣지 않는 독립 트랙 4개(9/11/13/14/15).
- 9개 intake 중 신규 top-level이 필요한 것은 사실상 없음. 7개는 기존 live item의 sub-slice로 흡수되고, 2개(double-tap center, video-player resize)만 좁은 신규 UI item으로 두되 기존 editor-layout owner 파일 안에서 처리 → top-level 중복 없음.
- 그룹화 기준은 "공유 owner 파일 + 공유 device-proof harness + 의존 순서"다. keyboard/VAD/project-open은 각각 owner 파일이 겹쳐서 병렬 편집 충돌을 막으려면 한 그룹으로 묶어 순서 게이트를 둬야 한다.

findings:

[GROUP A] 성능 spine + 입력 + 실기기 lag harness
- 포함 slug: `nle-render-engine-restructure-retained-surfaces`(1), `touch-latency-procreate-class-input-pipeline`(2)
- 흡수 intake: "real-iPad lag log benchmark harness" → 신규 top-level 금지. 이미 item1 slice-6a와 item2 remaining-action에 os_signpost/CADisplayLink touch-to-photon 측정 게이트로 존재. 두 item의 공통 측정 기반으로 편입.
- 함께 가능한 이유: TimelineSnapshot/TimelineRenderClock/FrameInput/TimelineTrackHostView owner 파일 공유, 측정 harness가 둘의 go/no-go 선행조건.
- 의존성: slice-1 spine go/no-go가 전체 프로그램 게이트. lag harness(측정)가 tuning 주장보다 먼저 land해야 함. item2의 physical UITouch closure는 slice-6a input fast-path와 반드시 동일 run에서 증명.
- proof boundary: connected-iPad 120Hz playhead(zoom>1) flag-on CPU<=flag-off, physical `touch_event_source=ui_touch`, touch-to-photon p95 개선, publish/fan-out 카운터 무증가. release proof 없음.
- 분배: Dex=engine/input 구현·deletion manifest·device proof / 보조1=public UIKit coalesced·predicted touch API + desktop paint parity audit / 보조2=FrameInput mailbox·snapshot hit-test·XCTMemoryMetric zero-growth 테스트 / 보조3=connected-iPad touch-to-photon + 120Hz proof checklist / 크PD=touch publish path·model-mutation 경계·DragPreviewClock 삭제 게이트 file-scoped review / device proof=필수(연결 iPad) / release proof=2회 device pass 전까지 없음.

[GROUP B] 키보드 동작 클러스터
- 포함 slug: `ipad-keyboard-spurious-popup-stuck-dismissal`(4), `restore-external-keyboard-input-regression`(5), `hardware-keyboard-inline-subtitle-edit-mode`(6)
- 흡수 intake: "keyboard hide while cursor active", "edit-mode keyboard visibility stabilization" → 신규 top-level 아님. (6)의 "first responder 유지 + software-lift 억제" 및 (4)의 dismissal 경계 sub-slice로 편입.
- 함께 가능한 이유: owner 파일 공유(EditorCanvasView+Keyboard, EditorTextInputNavigationController, KeyboardNavigationOverlayPolicy, SubtitleMultilineTextInputView, VideoTimelinePanels), 동일 first-responder/keyboard-height 정책, 동일 device-proof harness(실외장 키보드 + keyboard_height/text_focus 로그).
- 의존성: **순서 필수** — (5) 기존 외장키보드 route 복원 먼저 → (6) no-layout-lift inline edit 위에 얹기. (4)는 두 작업과 cross-check(새 first-responder resign이 stuck/retention 깨지지 않게). "hide while cursor active"는 (6) 억제 정책과 동일 게이트라 (6) 뒤.
- proof boundary: connected-iPad 실제 Magic/BT 키보드로 segment/timeline·editor-text 전 route + mid-session connect/disconnect + 외장키보드 미연결 control run. release proof 없음.
- 분배: Dex=repro·responder-chain fix·focus/lift 정책·device proof / 보조1=GCKeyboard connect/disconnect + segment/timeline shortcut route 감사 / 보조2=editor text-mode first-responder + keyboard-height/simulated-lift 테스트 매트릭스 / 보조3=실외장키보드 visual/log proof checklist / 크PD=first-responder starvation·overlay mounting·editor-mode resign·software-lift 억제 경계 read-only review / device proof=실외장키보드 필수 / release proof=없음.

[GROUP C] VAD / cut-boundary / silence
- 포함 slug: `manual-vad-menu-and-explicit-speech-region-detection`(7), `manual-vad-cut-boundary-detection-ruler-snap-and-stt-alignment`(8)
- 흡수 intake: "VAD menu video cut boundary option" → (8)의 VAD-triggered pioneer/follower cut sub-slice와 동일, 그대로 편입(중복 아님). "silence overwrite bypass" → 잠정 편입하되 defer 참조(범위 모호).
- 함께 가능한 이유: VAD 파이프라인·ContentViewModel+MediaOpen/+Waveform·cut-boundary detector·overwrite/merge 의미론 공유.
- 의존성: (7) manual VAD trigger 존재 확인 → (8) cut-boundary가 그 trigger 위에 build. cut_exact>cut_detected>VAD 권한 순서 보존, saved exact/user boundary non-overwrite 불변.
- proof boundary: connected-iPad no-auto-VAD·popup-confirm-only·multiclip 편집 후 overlay sync + non-30fps(예: 59.94) frame semantics + hard-cut/pan-fade veto. release proof 없음.
- 분배: Dex=detector wiring·persistence merge·focused test·device proof / 보조1=pioneer/follower + frame semantics desktop parity 감사 / 보조2=AVAsset source-fps·exact-frame verification 테스트 / 보조3=connected-iPad manual VAD+cut proof checklist / 크PD=threshold authority·audio-support-only·no-overwrite merge 경계 read-only review / device proof=필수 / release proof=없음.

[GROUP D] 프로젝트 open 체감속도 + Photos 앨범 reopen 복원(P0)
- 포함 slug: `project-open-time-to-interactive-and-browser-tap-feedback`(3), `photos-album-project-reopen-video-restore-regression`(10)
- 흡수 intake: "photos album project reopen P0 escalation" → (10)은 이미 P0 live. 신규 아님, 우선순위 확인만.
- 함께 가능한 이유: 둘 다 `ContentViewModel+ProjectImports.loadAISSProject` 및 project-open 경로를 편집 → 병렬 충돌 방지 위해 한 그룹에서 조율.
- 의존성: **proof 경계는 분리 유지** — (10)=album 비디오 복원 correctness(막힘 P0), (3)=perceived speed/pressed feedback. 같은 파일을 만지므로 (10) 복원 로직 확정 후 (3) progressive 분리를 얹어 회귀 방지.
- proof boundary: (10) 실기기 album-backed reopen 성공 체인(project_photo_video_restored → nle_photo_library_runtime_asset_attached → composition rebuild, player ready); (3) tap→interactive shell / tap→first subtitle paint / main-thread stall 분리 로그 + row pressed feedback. release proof 없음.
- 분배: Dex=(10) diagnose/patch/device proof + (3) progressive open/pressed-row 구현·device proof / 보조1=ph:// identifier 연속성 + background parse 단일 decode parity / 보조2=permission·limited-library recovery 테스트 매트릭스 + open timing signpost 필드 / 보조3=connected-iPad reopen checklist + browser/home pressed-state QA / 크PD=failure-routing 경계·main-thread parse 경계·security-scope lifetime·pressed-style no-model-mutation read-only review / device proof=필수(두 item 각각 별도 row) / release proof=없음.

[GROUP E] NLE multiclip 편집 + main playback clip op
- 포함 slug: `nle-project-compatibility-and-multiclip-editing`(12)
- 흡수 intake: "main playback scissors cut current clip at playhead" → (12)의 commercial cut-edit / clip-delete route staged affordance와 동일 owner 계열(SegmentTimelineBlockView+Gestures, TimelineDiamondHandleView, VideoTimelinePanels, NLE gesture policy)로 편입. 신규 top-level 대신 (12) sub-slice.
- 함께 가능한 이유: NLE clip 모델·gesture policy·clip 길이/split 어포던스 공유, 동일 batched connected-device touch proof.
- 의존성: 매끄러운 어포던스는 GROUP A(retained highlight/handle layer + slice-6a mailbox)에 의존 — clip-length staged affordance는 subtitle-track sub-slice 5 + slice-6a 뒤. scissors split은 clip 모델 측 먼저 가능하나 시각 어포던스는 retained engine 게이트 뒤 flag+deletion manifest.
- proof boundary: batched connected-iPad multiclip touch(visible controls·unified waveform/clip move·subtitle slice·X/clip-delete·scissors split at playhead) + non-30fps frame semantics + touch-to-photon. release proof 없음.
- 분배: Dex=staged trim/split semantics·retained-layer 통합·test·device proof / 보조1=NLE adjustment/merge state 매트릭스 / 보조2=frame semantics·cut-boundary snapping·split 경계 checklist / 보조3=connected-iPad visual/accessibility proof checklist / 크PD=no-mutation armed state·scissors split model 경계·retained-engine 의존 read-only review / device proof=필수 / release proof=없음.

[GROUP F] Editor layout/interaction 신규 좁은 item
- 포함 intake(신규 좁은 item 2개, 기존 editor-layout owner 파일 안에서): "double-tap edit centers selected subtitle", "video-player resize pushes main playback controls"
- 함께 가능한 이유: 둘 다 EditorCanvasView / EditorWidgetLayout / VideoTimelinePanels layout·interaction, paint/layout 위주 저위험, 동일 visual device proof. keyboard/clip 모델과 분리해 GROUP B/E 편집 충돌 방지.
- 의존성: 낮음. double-tap center는 selection→scroll-to-center navigation(모델 무변경); resize-push는 EditorWidgetLayout 제약(비디오 player resize가 main playback control을 밀지 않도록). GROUP B 키보드 lift 경로와 겹칠 수 있어 layout 변경은 B와 순서 조율.
- proof boundary: connected-iPad visual — double-tap 시 선택 자막이 뷰 중앙 정렬, video-player resize 시 main playback control 위치 유지. paint/layout only, no model mutation, accessibility identifier 불변. release proof 없음.
- 분배: Dex=layout/navigation 구현·device visual proof / 보조1=EditorWidgetLayout 제약·center-scroll 경로 감사 / 보조2=layout snapshot/geometry 테스트 / 보조3=connected-iPad visual QA checklist / 크PD=no-model-mutation·accessibility-id 안정·keyboard-lift 상호작용 경계 read-only review / device proof=필수 / release proof=없음.

[독립 트랙 — 이번 병렬 fan-out에서 제외 권장]
- `recognition-model-lifecycle-hardening`(9): Medium manifest/checksum/download/relaunch device proof 트랙. owner 파일·proof가 VAD와 달라 단독 Dex 트랙 유지. STT 겹침 있으나 GROUP C에 합치면 proof 경계 혼탁.
- `app-store-closeout`(11): owner/account 결정 — delegate 금지, release proof는 여기서만 존재 가능(계정 UI).
- `ipad-portrait-refinement-and-iphone-support`(13), `high-tier-stt1-stt2-vad-ensemble`(14), `rnnoise-audio-noise-reduction`(15): P2 roadmap, 별도 fail-closed proof 게이트. 활성 P0 배치와 병렬로 열지 말 것.

defer:
- "silence overwrite bypass" 범위 모호 — 3가지 해석 가능: (a) Auto Caption/STT publish가 침묵 구간 기존 자막을 덮어쓰지 않게 bypass, (b) 저장된 exact/user cut boundary overwrite bypass(=item8 non-overwrite와 중복), (c) silence-region 색 언어(item12 palette purple 충돌). 잠정 GROUP C에 두었으나 **덱스가 owner에게 어느 overwrite인지 확인** 후 최종 배치 권장. (b)라면 신규 아님(item8 흡수), (a)면 GROUP C publish 경로 sub-slice, (c)면 GROUP E palette 결정.
- GROUP A lag harness는 물리 UITouch 없이는 item2를 닫지 못함(waste ledger: simulator drag inadmissible) — harness는 측정 게이트일 뿐 closure 아님을 명시.
- 신규 좁은 item 2개(GROUP F)의 정식 top-level 등재 여부는 덱스 결정. 크PD는 read-only라 ACTION_ITEMS 편집하지 않음 — 등재는 덱스가 직접.

덱스 확인 포인트:
1. 6그룹(A–F) fan-out 수용 여부, 독립 트랙 4개(9/11/13/14/15) 병렬 제외 동의 여부.
2. "silence overwrite bypass" 해석 owner 확인 → GROUP C vs item8 vs item12 최종 배치.
3. GROUP F 2개 신규 좁은 item을 정식 live로 등재할지, 아니면 item12/editor-interaction 하위로 흡수할지 결정(크PD는 문서 미편집).
4. GROUP D에서 (3)/(10) 같은 loadAISSProject 파일 병렬 편집 순서 — (10) 복원 로직 확정 후 (3) progressive 분리 얹는 순서 고정 필요.
5. GROUP A slice-1 go/no-go device proof 전에는 GROUP E clip-length/scissors 시각 어포던스가 retained-engine 게이트에 묶임 — E의 착수 범위를 model-side로 제한할지 확인.
6. dirty worktree 보존함, 파일 미수정, 앱 문구 영어 유지, release/commit 판단 없음.
