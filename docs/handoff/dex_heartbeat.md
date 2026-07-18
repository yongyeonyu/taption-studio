# Dex 하트비트

ts=2026-07-18T08:02:10Z
status=UI360_LANDSCAPE_SHARED_ANCHOR_IMPLEMENTED_FOCUSED_BUILD_PASS_XCUI_FIXTURE_FAIL
main_sha=2f39545d5
branch=kpd/ui360-editmode-nav-rowtransfer
branch_sha=2f39545d5
version=01.03.27 (359); version files untouched
worktree=dirty_expected; product 2 + layout test + XCUI; prior docs and staged deterministic XCUI preserved
완료=subtitle editor+ruler+waveform maxX snapped to videoPlayer.minX; lower subtitle segments+global canvas stop at moving control rail; zoom/special+lower surfaces follow videoStartX right; player right edge fixed and left restore clamped to default maximum width
focused=38/38 PASS; ios/Reports/TestResults/ui360-landscape-shared-anchor-focused-20260718T0811.xcresult
generic_build=PASS; ios/Reports/Logs/ui360-landscape-shared-anchor-generic-20260718T0807.log
xcui=0/1 FAIL before frame assertions; Missing active subtitle text input after force-software-keyboard and pencil fallback; ios/Reports/TestResults/ui360-landscape-shared-anchor-xcui-r3-20260718T0804.xcresult
판별=359 edit-session fixture/precondition failure, not layout coordinate failure; 3 attempts then stop
validate_version=PASS 01.03.27
diff_check=PASS
비접촉=SubtitleMultilineTextInputView; AppVersion/pbxproj/release/version pins; main/kpd-main
다음=KPD review+ui360 keyboard/session integration+01.03.28(360) bump/merge/push; Dex focused/XCUI/generic/device/install/readback

ts=2026-07-18T07:39:33Z
status=V359_DEVICE_LOG_ROOT_CAUSE_CONFIRMED_UI360_KPD_RETRY_REQUIRED
main_sha=2f39545d5
branch=kpd/ui360-editmode-nav-rowtransfer
branch_sha=2f39545d5
version=01.03.27 (359)
worktree=staged_test_only_TaptionUITests_30_lines; product_diff=0
기기=iPad Pro 12.9-inch 6th generation / 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
readback=PASS com.taption.app 01.03.27 (359); ios/Reports/DeviceReadback/taption-359-20260718T072014Z.json
실기기로그=ios/Reports/Automation/20260718-163012-ipad-359-input.jsonl; ios/Reports/Automation/20260718-163012-ipad-359-latest.jsonl
세션=F305DEC4-C5B6-42D7-A5A1-BE5A7E6012F3
원인=cursor_suspended_for_playback 직후 normal_fallback→blur_dropped_to_normal→keyboard 498→0→498→정지 restore_cancelled_no_live_editing_session; live subtitleEditor session이 재생 route 판정에서 누락
행전환=focus_transfer_completed 후에도 keyboard 498→0→498 실기기 플리커; target active input 전환 XCUI FAIL
focused=38/38 PASS; ios/Reports/TestResults/ui359-keyboard-focused-20260718T072057Z.xcresult
row_transfer_xcui=0/1 FAIL; ios/Reports/TestResults/ui359-scroll-flicker-xcui-20260718T072135Z.xcresult
kpd_one_shot=20260718T073439Z 요청; 3분 이상 stdout/제품변경 0으로 안전 종료; runtime json/err 0 byte
다음=KPD가 359 위 ui360(01.03.28/360) 재생 edit-route/session 유지 + stop caret + << >> + row-transfer flicker 수정 후 Dex focused/XCUI/generic/device/install/readback

ts=2026-07-17T19:25:13Z
status=UI_BATCH3_BRANCH_PUSHED_BUILD_PASS_READY_FOR_KPD_REVIEW
main_sha=a9cb284e0
branch=dex/ui-batch-3
branch_sha=12edbcfe0
branch_base=f28f6ed2f
version=01.03.12 (344); 버전 파일 비접촉
worktree=clean_after_branch_push; main fast-forwarded without rebasing UI branch
완료=상단 이중 예약여백 제거; pad 중앙/가로 2pt divider 통일; 비디오 메뉴 아래 여백 제거; 시간쌍 좌우 7pt 대칭; NLE 클립 화살표 waveform 중앙 정렬; 비디오 시간/프레임 배지 98x30 좌하단 밀착; 도움말 상·하단 본문 배경 통일; 마커 깃발을 경고 아이콘 14pt 열에 정렬
커밋=699e2a700 ui(batch3-1): align pad panel chrome and overlays; 12edbcfe0 ui(batch3-2): align row and clip boundary controls
targeted_xcresult=ios/Reports/Tests/v344-ui-batch3-targeted-m5-20260718T0428.xcresult; xcresult 7 executed / 7 PASS / 0 FAIL / 0 SKIP
broad_focused=ios/Reports/Tests/v344-ui-batch3-focused-m5-r2-20260718T0424.xcresult; 104 executed / 103 PASS / 1 FAIL / 0 SKIP
선재FAIL=NLEClipStripTimelineLayoutTests.subtitleEditorFollowsActiveSubtitleDuringPlaybackWithoutPublishingSelection(); origin/main의 현재 조건부 playback centering 코드와 구 소스 핀 불일치, 이번 변경 파일/화살표 동작과 무관하여 수정 안 함
generic_build=PASS (generic/platform=iOS)
시각확인=ios/Reports/Snapshots/v344-ui-batch3-empty-editor-settled-20260718T0431.png; simulator empty-project에서 중앙/가로 divider 연결 및 상단 이중 예약여백 제거 확인
main전진=UI 브랜치 push 후 origin/main에 a9cb284e0 l10n 인프라 커밋 추가 확인; 지시대로 UI 브랜치 rebase 안 함
비접촉=SubtitleStylePanelView/Export/Presets/하단메뉴/AppUILocalization/AppUIStrings/language/version gates
기기점유=v344 readback 이후 iPad 명령 0 유지
다음=KPD review·dedup·345 통합 및 버전 게이트 대기

ts=2026-07-17T19:11:32Z
status=UI_BATCH_SCOPE_DECLARED_IMPLEMENTATION_BRANCH_NEXT
main_sha=4ea281238
version=01.03.12 (344)
worktree=clean_before_ui_branch
branch_target=dex/ui-batch-3
완료=v344 generic/device build·install·launch·readback PASS; 이후 iPad 명령 0
UI범위=패드 편집기 상단 예약 여백 제거; 패널 중앙/가로 경계선 통일; 비디오 메뉴-화면 사이 여백 제거; 자막 시간쌍 좌우 내측여백 대칭; NLE 클립 화살표를 자막 화살표 크기·중앙축에 정렬; 비디오 시간/프레임 배지 최소화 후 ㄴ핸들 모서리에 부착; 도움말 상·하단 배경을 본문 배경과 통일; 자막행 마커 깃발을 중복 경고 느낌표 열에 정렬
예정파일=ios/Taption/UX/Common/EditorWidgetLayoutTypes.swift; ios/Taption/UI/Release/EditorWidgetLayoutHandleView.swift; ios/Taption/UI/Release/EditorCanvasView+Widgets.swift; ios/Taption/UI/Release/VideoPlayerPanelView.swift; ios/Taption/UI/Release/VideoPlayerPanelOverlays.swift; ios/Taption/UI/Release/SubtitleEditorRowComponents.swift; ios/Taption/UI/Release/VideoTimelinePanels.swift; ios/Taption/UI/Release/Components/Help/HelpScreenView.swift; 인접 focused tests
비접촉=SubtitleStylePanelView.swift; Export/Presets; 하단 메뉴바; AppUILocalization/AppUIStrings; language/*.json; 버전 파일
협업=코드는 main에 직접 넣지 않고 dex/ui-batch-3로 push; KPD가 345에서 dedup·게이트
기기점유=금지 유지; 오너가 v344 직접 테스트 중

ts=2026-07-17T18:53:00Z
status=v344_INSTALLED_READBACK_PASS_OWNER_TESTING_UI_BATCH_IN_PROGRESS
main_sha=076967dd2
version=01.03.12 (344)
worktree=clean_after_build_fix_commit
기기=iPad Pro 12.9-inch 6th generation / 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
검증=validate_version PASS; generic/device build PASS; install PASS; launch PASS; readback com.taption.app 01.03.12 (344) PASS
컴파일조치=EditorCanvasView 대형 modifier 식을 editorContent 중간 바인딩으로 분리; 제품 동작·버전 불변
빌드로그=ios/Reports/Logs/device-build.log
설치로그=ios/Reports/Logs/device-install.log; ios/Reports/Logs/device-launch.log
readback=ios/Reports/Logs/v344-main-e9f03e6c1-readback.json
기기점유=readback 직후 종료; 이후 재설치·자동화·스팟 포함 추가 기기 명령 금지
진행=오너가 취합한 UI 전체 배치를 최신 main 위에서 기기와 분리해 구현 중

ts=2026-07-17T18:04:57Z
status=v342_INSTALLED_PENCIL_XCUI_FIXTURE_LOADED_SELECTOR_FAIL_OWNER_TESTING
main_sha=398f9a87b050f1a4f26a119792f41db5bb7f4978
version=01.03.10 (342)
worktree=clean_before_handoff
기기상태=iPad install·launch·readback PASS 유지; readback 이후 기기 명령 0
fixture=기본 bench mp4/srt 경로는 missing; 읽기 가능한 local mp4 + 첫 cue '시청해주셔서 감사합니다' SRT를 simulator launchd env로 명시
xcui=연필 1건 xcresult 기준 0 PASS / 1 FAIL / 0 SKIP; SRT 로드는 성공했으나 Missing first subtitle text
판별=AX preview에는 '시청해주셔서 감사합니다' 존재; row.subtitle_segment.1은 StaticText가 아니라 Other(label='Select subtitle row')로 합쳐져 테스트 셀렉터와 불일치
xcresult=ios/Reports/Tests/v342-main-398f9a87b-pencil-fixture-simenv-20260718T0303.xcresult
첨부=ios/Reports/Tests/v342-main-398f9a87b-pencil-fixture-simenv-attachments-20260718T0304
환경정리=simulator TAPTION_UI_TEST_BENCH_VIDEO/SRT unset readback 완료
코드조치=없음; 기기 추가 점유 없음

ts=2026-07-17T17:56:44Z
status=v342_INSTALLED_READBACK_PASS_OWNER_HAS_IPAD
main_sha=d0dcd12cea894e54950d06968531fd6576c0a3a2
version=01.03.10 (342)
worktree=clean_before_handoff
오너신호=재설치 승인; fixture 재실행보다 설치 우선
기기=iPad Pro 12.9-inch 6th generation / 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
검증=validate_version PASS; device build PASS; install PASS; launch PASS; readback com.taption.app 01.03.10 (342) PASS
설치로그=ios/Reports/Logs/v342-main-d0dcd12ce-install-ipad-20260718T0254.log
readback=ios/Reports/Logs/v342-main-d0dcd12ce-readback-20260718T0255.json
기기점유=readback 직후 종료; 오너 직접 테스트 중이므로 재설치/자동화/스팟 포함 추가 기기 명령 금지
잔여=연필 XCUI fixture 쌍 확인·단독 재실행은 시뮬레이터에서만 진행

ts=2026-07-17T17:47:46Z
status=v342_NEW_XCUI_1_OF_2_PASS_SCREEN_EDITOR_NOT_GLOBAL_INSTALL_HELD
main_sha=e5c5fbebedb100fa23fed4de75b31d2195c3f967
test_fix_sha=3558e3bb7fdbcfbf3c277aaadb8ecdb98b895709
version=01.03.10 (342)
worktree=clean_before_handoff
검증=validate_version PASS; generic/platform=iOS Debug device build PASS
시뮬키보드=shutdown→boot→bootstatus→15초 대기; ConnectHardwareKeyboard=false/readback 0
xcui=3 executed / 1 PASS / 2 FAIL / 0 SKIP; 신규 2건은 스크럽 PASS·연필 FAIL(Missing first subtitle text)
screen_editor_probe=기존 testTrackpadSpecialAreaWholeBoxTogglesPlaybackState는 screen.editor 게이트 통과 후 Play→Pause assertion에서 FAIL; 따라서 전역 미노출 아님
연필실패판별=테스트 기대 row1 label '감사합니다'; 실제 AX row1 label 'Fallback subtitle' — panel gate는 정상 통과
빌드로그=ios/Reports/Logs/v342-main-e5c5fbebe-generic-device-build-20260718T0244.log
xcresult=ios/Reports/Tests/v342-main-e5c5fbebe-new2-global-probe-20260718T0245.xcresult
첨부=ios/Reports/Tests/v342-main-e5c5fbebe-new2-global-probe-attachments-20260718T0247
코드조치=없음; 추가 재실행 없음; full TaptionTests 미실행
기기=342 generic/device 빌드 준비 PASS; 설치/실행/readback 0, 오너 승인까지 install hold

ts=2026-07-17T17:33:46Z
status=v342_XCUI_TIMEOUT_PIN_RETRY_FAIL_INSTALL_HELD
main_sha=d5270fa24640a9326dd4d0dbfe3aa5dfa33e9c76
test_fix_sha=f06d47d929be870b049b837f2c56b2476c9a11ba
version=01.03.10 (342)
worktree=clean_before_handoff
검증=validate_version PASS; generic/platform=iOS Debug device build PASS
시뮬키보드=shutdown→boot→bootstatus→15초 대기; ConnectHardwareKeyboard=false/readback 0
xcui=신규 2건 xcresult 기준 0 PASS / 2 FAIL / 0 SKIP; 둘 다 8초 후 Missing screen.editor
판별=실패 AX hierarchy에는 panel.subtitle_editor·label.video.time 00:00 / 00:08 등 완전 로드된 에디터 자식이 있으나 screen.editor identifier는 0건
빌드로그=ios/Reports/Logs/v342-main-d5270fa24-generic-device-build-20260718T0227.log
xcresult=ios/Reports/Tests/v342-main-d5270fa24-new-xcui-20260718T0229.xcresult
첨부=ios/Reports/Tests/v342-main-d5270fa24-new-xcui-failure-attachments-20260718T0233
코드조치=없음; 재실행 추가 없음; full TaptionTests 미실행
기기=342 generic/device 빌드 준비 PASS; 설치/실행/readback 0, 오너 승인까지 install hold

ts=2026-07-17T17:17:24Z
status=v342_FOCUSED_PASS_XCUI_FAIL_AFTER_STABILIZED_RETRY_INSTALL_HELD
main_sha=169aa8ffd8237c0cfee3734ca21db69eff7b7af9
version=01.03.10 (342)
worktree=clean_before_handoff
빌드=validate_version PASS; KPD compile fix-forward 9df4c2ec8 후 generic/platform=iOS Debug device build PASS
focused=요청 82/82 PASS; ui-batch2 19개 중 stale pin 1 FAIL 뒤 KPD e9c9e7ac9 pin fix와 delta 1/1 PASS; 최종 고유 셀렉터 101/101 PASS(누적 102 executed / 101 PASS / superseded 1 FAIL)
시뮬키보드=shutdown→boot→bootstatus→15초 대기 후 ConnectHardwareKeyboard 명시 false, readback 0
xcui_초기=9 total / 0 PASS / 3 FAIL / 6 expected SKIP
xcui_안정화재시도=3 total / 0 PASS / 3 FAIL; 연필 토글·스크럽 종료 각 Missing screen.editor, 재생 시간 전진 label timeout 동일
첨부=xcresult launch/failure attachment 0개(manifest empty); 종료 캡처는 simulator Home; 앱 AX 로그에는 label.video.time=00:00 / 00:08 존재·screen.editor 부재
xcresult=ios/Reports/Tests/v342-main-9df4c2ec8-requested-focused-20260718T0225.xcresult; ios/Reports/Tests/v342-main-9df4c2ec8-ui-batch2-final-focused-20260718T0230.xcresult; ios/Reports/Tests/v342-main-e9c9e7ac9-transport-hold-delta-20260718T0245.xcresult; ios/Reports/Tests/v342-main-169aa8ffd-xcui-stabilized-retry-20260718T0255.xcresult
증거=ios/Reports/Snapshots/v342-xcui-stabilized-retry-failed-20260718T0258.png; ios/Reports/Logs/v342-main-169aa8ffd-xcui-stabilized-retry-app-20260718T0258.log
코드조치=없음; full TaptionTests 미실행
기기=342 generic/device 빌드 준비 PASS; 설치/실행/readback 0, 오너 승인까지 install hold

ts=2026-07-17T17:07:09Z
status=v342_BUILD_PASS_FOCUSED_PARTIAL_FAIL_XCUI_FAIL_INSTALL_HELD
main_sha=9df4c2ec8ce6a0c26ee2d273be49d4a8fe62c31d
version=01.03.10 (342)
worktree=clean_before_handoff
빌드=최초 9ab1d93cf UInt64/UUID compile FAIL; KPD fix-forward 9df4c2ec8 후 validate_version + generic device build PASS
focused=requested 82/82 PASS; ui-batch2 final 18/19 PASS(0.5s 복원과 0.32s 고정 source 기대 불일치 1 FAIL); 합계 100 PASS/1 FAIL
시뮬키보드=ConnectHardwareKeyboard 명시 false, readback 0
xcui=9 total; 0 PASS / 3 FAIL / 6 expected SKIP
xcui_fail=신규 연필 토글·스크럽 종료 각 Missing screen.editor; 재생 시간 전진 label timeout
빌드로그=ios/Reports/Logs/v342-main-9df4c2ec8-generic-device-build-20260718T0220.log
xcresult=ios/Reports/Tests/v342-main-9df4c2ec8-requested-focused-20260718T0225.xcresult; ios/Reports/Tests/v342-main-9df4c2ec8-ui-batch2-final-focused-20260718T0230.xcresult; ios/Reports/Tests/v342-main-9df4c2ec8-keyboard-xcui-20260718T0235.xcresult
코드조치=없음; full TaptionTests 미실행
기기=342 설치/실행/readback 0; 오너 승인까지 install hold

ts=2026-07-17T16:57:40Z
status=v342_COMPILE_FAIL_AWAITING_KPD_FIX_FORWARD
main_sha=e7e94fe50a533e6bf532d3b332c38bab4234e3b0
source_sha=9ab1d93cf
version=01.03.10 (342)
worktree=clean_before_handoff
검증=validate_version PASS; generic/platform=iOS Debug device build FAIL
오류=SharedEditorBottomMenuViews.swift:56-57 removalTasks UUID key에 UInt64 entryID 사용
빌드로그=ios/Reports/Logs/v342-main-9ab1d93cf-generic-device-build-20260718T0215.log
focused_xcui=앱 모듈 컴파일 실패로 실행 전; xcresult 실행 테스트 수 0
시뮬키보드=XCUI 실행 전 단계이므로 아직 변경하지 않음
코드조치=없음; KPD fix-forward 요청
기기=342 설치/실행/readback 0

ts=2026-07-17T16:13:59Z
status=v340_FOCUSED_PASS_XCUI_PARTIAL_FAIL_INSTALL_HELD
main_sha=9890666228baa923e32aa28bc3ef6cf6e6742955
version=01.03.08 (340)
worktree=clean_before_handoff
빌드=validate_version PASS; generic/platform=iOS Debug device build PASS
focused=requested 76/76 PASS + ui-batch2 final 19/19 PASS = 95/95 PASS
xcui=3 executed; 1 PASS / 2 FAIL(행 탭 선택-only PASS; 재생 시간 전진 timeout; 소프트키보드 미표시)
빌드로그=ios/Reports/Logs/v340-main-989066622-generic-device-build-20260718T0125.log
xcresult=ios/Reports/Tests/v340-main-989066622-requested-focused-20260718T0131.xcresult; ios/Reports/Tests/v340-main-989066622-ui-batch2-final-focused-20260718T0135.xcresult; ios/Reports/Tests/v340-main-989066622-simulator-xcui-spots-20260718T0140.xcresult
코드조치=없음; full TaptionTests 미실행
기기=340 설치/실행/readback 0; 오너 승인까지 install hold, 338 readback 이후 추가 기기 명령 0

ts=2026-07-17T16:05:45Z
status=v340_COMPILE_FAIL_SAME_BLOCKER
main_sha=c7026a495c5512bb321e801da940bf2e0c269355
version=01.03.08 (340)
worktree=clean_before_handoff
검증=validate_version PASS; generic/platform=iOS Debug build FAIL
오류=EditorCanvasView+Widgets.swift:783 TimelineInteractionCallbacks onKeyboardReturnCommit 인자 위치 불일치(339과 동일)
빌드로그=ios/Reports/Logs/v340-main-c7026a495-generic-device-build-20260718T0120.log
시뮬레이터=컴파일 차단으로 340 focused/XCUI 실행 전; 실행 테스트 수 0
코드조치=없음; KPD fix-forward 재요청
기기=338 readback 이후 추가 명령 0; 340 설치 0

ts=2026-07-17T16:02:53Z
status=v339_COMPILE_FAIL_AWAITING_KPD_FIX_FORWARD
main_sha=0fb6abb34930db4219cebc364d05311fc0af0343
source_sha=d2eef3128
version=01.03.07 (339)
worktree=clean_before_handoff
검증=validate_version PASS; generic/platform=iOS Debug build FAIL
오류=EditorCanvasView+Widgets.swift:783 TimelineInteractionCallbacks 호출의 onKeyboardReturnCommit 인자 위치가 새 시그니처와 불일치
빌드로그=ios/Reports/Logs/v339-main-d2eef3128-generic-device-build-20260718T0115.log
시뮬레이터=앱 모듈 컴파일 실패로 339 focused/XCUI 실행 전 차단; full TaptionTests 미실행
코드조치=없음(KPD 지시대로 fix-forward 요청)
기기=338 readback 이후 추가 기기 명령 0; 339 설치/실행/readback 0
이전338증거=requested focused 76/76 PASS + ui-batch2 19/19 PASS; XCUI spot 1/3 PASS, 2 FAIL은 DEX_handoff 상세 참조

ts=2026-07-17T15:52:52Z
status=v338_INSTALLED_OWNER_HAS_IPAD
main_sha=3180dd31db7346f05dc1522b8dde5a2cebea52c1
version=01.03.06 (338)
worktree=clean_before_heartbeat
기기=iPad Pro 12.9-inch 6th generation / 4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E
검증=validate_version PASS; device build PASS; install PASS; launch PASS; readback com.taption.app 01.03.06 (338) PASS
빌드로그=ios/Reports/Logs/v338-main-3180dd31d-device-build-20260718T0045.log
설치로그=ios/Reports/Logs/v338-main-3180dd31d-device-install-20260718T0045.log
실행로그=ios/Reports/Logs/v338-main-3180dd31d-device-launch-20260718T0045.log
readback=ios/Reports/Logs/v338-main-3180dd31d-readback-20260718T0050.json
기기점유=readback 직후 종료; 오너 사용 중이므로 재설치/자동화/스팟 포함 추가 기기 명령 금지
다음=시뮬레이터 focused 및 가능한 XCUI 스팟만 진행; FAIL은 수정 없이 회신

ts=2026-07-17T15:32:15Z
status=UI_BATCH2_IMPLEMENTATION_PASS_AWAITING_KPD_REVIEW
branch=dex/ui-batch2
branch_sha=1a6b2121d6ebdbe5703b2c51735cbb22d6d9b95d
branch_base=origin/main@29072b4e742aab58836bbae102ad7823ff134147
worktree=clean
완료=1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17
진행=없음
막힘=없음
검증=항목별 focused xcresult 누적 200/200 PASS; 최종 합동 focused 19/19 PASS; generic iOS build PASS; validate_version 01.03.05 PASS
xcresult=ios/Reports/Tests/ui-batch2-items1-9-20260717T2352.xcresult; ios/Reports/Tests/ui-batch2-items2-6-12-14-16-20260718T0020.xcresult; ios/Reports/Tests/ui-batch2-item10-theme-20260718T0055.xcresult; ios/Reports/Tests/ui-batch2-item11-20260718T0130.xcresult; ios/Reports/Tests/ui-batch2-item13-final-20260718T0246.xcresult; ios/Reports/Tests/ui-batch2-item15-20260718T0235.xcresult; ios/Reports/Tests/ui-batch2-item17-20260718T0255.xcresult; ios/Reports/Tests/ui-batch2-item17-tint-20260718T0300.xcresult; ios/Reports/Tests/ui-batch2-final-focused-20260718T0310.xcresult
빌드로그=ios/Reports/Logs/ui-batch2-generic-build-20260718T0315.log
스크린샷=ios/Reports/Snapshots/ui-batch2-final-landscape-20260718T0330.png; ios/Reports/Snapshots/ui-batch2-theme-settings-delayed-20260718T0342.png
기기=미실행; KPD review→main merge→version bump 후 install/readback/owner UX spot 요청 대기
버전파일=AppVersion.swift/pbxproj/RELEASE/version-pin test 무변경
main이동=origin/main이 작업 시작 29072b4e7→최종 docs 기준 8e3aac853로 이동; 전용 규칙에 따라 feature branch rebase하지 않음

ts=2026-07-17T14:46:46Z
status=UI_BATCH2_IN_PROGRESS
branch=dex/ui-batch2
branch_sha=cc70b22d7e4228f173f94bbd88422537f7099c81
branch_base=origin/main@29072b4e742aab58836bbae102ad7823ff134147
worktree=clean
완료=1,2,3,4,5,6,7,8,9,12,14,16
진행=10,11,13,15,17
막힘=없음
검증=items1-9 focused 67/67 PASS; items2,6,12,14,16 focused 84/84 PASS
xcresult=ios/Reports/Tests/ui-batch2-items1-9-20260717T2352.xcresult; ios/Reports/Tests/ui-batch2-items2-6-12-14-16-20260718T0020.xcresult
실패증거=ios/Reports/Tests/ui-batch2-items2-6-12-14-16-20260718T0015.xcresult (기존 render-spine test 호출의 신규 opacity 인자 compile 호환 실패, default 인자로 수정 후 PASS)
스크린샷=최종 통합 배치에서 생성 예정
main이동=origin/main이 작업 시작 29072b4e7→9b458a95c→b03d90d3f로 이동; 오너/KPD 규칙에 따라 feature branch rebase하지 않음

ts=2026-07-17T13:34:07Z
status=v337_SEGMENT_BAND_PASS
version=01.03.05 (337)
main_sha=a1099f27d
worktree=clean_before_handoff
target_sha=merged-main@8c87d1be9
작업=세그먼트 8초 초과~60초 이하 aggregated fill delta 검증 PASS 회신
검증=focused xcresult 9/9 PASS; 실기기 시각 하네스 xcresult 1/1 PASS; 8초·18초·180초·subtitle-only 캡처 판독 PASS
기기=iPad build/install/launch/readback 01.03.05 (337); 18초 밴드 모든 자막 bar 표시, 180초 저줌 유지
이벤트=docs-only PASS handoff 후 KPD 배치 종결/3자 싱크 확인을 60초 polling 대기

ts=2026-07-17T13:19:14Z
status=v336_NEW_MAIN_DELTA_PASS
version=01.03.04 (336)
main_sha=f1156f753
worktree=clean_before_handoff
target_sha=merged-main@d77b6afa3
작업=stale layout pin 수정 및 신규 main 합류분 실기기 delta 검증 PASS 회신
검증=stale-pin xcresult 1/1 PASS; 모델 행 fill r3 1/1 PASS; Settings-over-Recent 및 빈 캔버스 각 PASS
기기=iPad 01.03.04 (336) readback; Small 다운로드 시작→행 fill→Cancel, legacy bottom download bar 없음
이벤트=docs-only PASS handoff 후 세그먼트 정적 렌더 소실 조사 후속 SHA 60초 polling 대기

ts=2026-07-17T13:05:06Z
status=v336_AE_FAIL
version=01.03.04 (336)
main_sha=761e58841
worktree=clean_before_handoff
target_sha=merged-main@7cedb6218
작업=오너 A-E 상단바 및 가위 Save-clobber 판별 검증 완료 FAIL 회신
검증=focused xcresult 169 executed 168 PASS/1 stale-layout-expectation FAIL; generic build PASS; 가위 identifier Save 1/1 PASS; 빈 캔버스 1/1 PASS
기기=iPad 01.03.04 (336) install/launch/readback; A-E 화면 PASS; Save+4.2초 파랑 유지, loaded=0/saved=1/updated=1 후 revert 없음
이벤트=docs-only handoff 후 KPD 수정 SHA 60초 polling 대기; 롱프레스는 Split Subtitle 팝업으로 들어가 자동 증거 미확보

ts=2026-07-17T12:39:06Z
status=v336_FINAL_DELTA_FAIL
version=01.03.04 (336)
main_sha=e42c8db42
worktree=clean_before_handoff
target_sha=merged-main@2527e7565
작업=설정 진입 user-default clobber 제거 SHA 가위 delta 실기기 재검증 FAIL 회신
검증=가위 interaction harness xcresult 1/1 PASS이나 제품 Save 유지 FAIL; 빈 캔버스 spot xcresult 1/1 PASS
기기=iPad 01.03.04 (336) install/launch/readback; entry auto-apply 0건·카테고리 왕복 유지 PASS, Save에서 subtitle→clip 재기록 FAIL
이벤트=docs-only FAIL handoff 후 KPD 후속 fix-forward 60초 polling 대기

ts=2026-07-17T12:23:42Z
status=v336_FIX_FORWARD_FAIL
version=01.03.04 (336)
main_sha=3bbd26dbe
worktree=clean_before_handoff
target_sha=merged-main@6f7cdbb19
작업=가위 stale-settings fix-forward delta 실기기 재검증 FAIL 회신
검증=가위 interaction harness r2 xcresult 1/1 PASS이나 제품 Save 유지 FAIL; 빈 캔버스 spot xcresult 1/1 PASS
기기=iPad 01.03.04 (336) install/launch/readback PASS; Subtitle Slice 적용 후 3.009초 만에 clip과 locale 옛 값으로 동시 복귀
이벤트=docs-only FAIL handoff 후 KPD 후속 fix-forward 60초 polling 대기

ts=2026-07-17T12:04:26Z
status=v336_MERGED_MAIN_FAIL
version=01.03.04 (336)
main_sha=1057c6a3a
worktree=clean_before_handoff
target_sha=merged-main@dc6b26b66
작업=v335+v336 통합 리뷰 수정본 전체 검증 완료 FAIL 회신
검증=focused xcresult 144/144 PASS; generic build PASS; visual 3/3 harness PASS이나 가위 제품 색상 FAIL; regression 4 executed 3 PASS/1 FAIL, Cancel r2 0/1 PASS
기기=iPad 01.03.04 (336) install/launch/readback; 저줌/빈 캔버스/파형/rename/playback/Canvas popup PASS; 가위 subtitle→clip 자동 복귀 및 project browser Cancel 미닫힘 재현
이벤트=docs-only FAIL handoff 후 KPD fix-forward 60초 polling 대기; Apple Pencil/실제 2·3손가락 물리 증거는 미증명

ts=2026-07-17T11:30:57Z
status=v335_REVERIFY_FAIL
version=01.03.03 (335)
main_sha=69ab20e04
worktree=clean_before_handoff
target_sha=origin/kpd-ux-batch2@b6de67577
작업=v335 수정 SHA 재검증 FAIL 회신; main은 검증 중 v335+v336 verify-after merge되어 fix-forward 필요
검증=focused xcresult 84/84 PASS; generic build PASS; top rail/dark low zoom/empty canvas/waveform PASS; scissors tint FAIL
기기=iPad 01.03.03 (335) readback; settings Subtitle Slice 선택·Save 후와 0.7초 long press 후 모두 가위 노랑
이벤트=v336 후속 검증 중단; docs-only FAIL handoff 후 KPD fix-forward SHA 60초 polling 대기

ts=2026-07-17T11:09:34Z
status=synced_334_holding
version=01.03.02 (334)
main_sha=34cb9a985
worktree=clean_before_handoff
target_sha=origin/kpd-ux-batch2@1613cfccb
작업=v335 검증 완료 FAIL 회신; 오너 hold에 따라 main·로컬·iPad 334 재동기 후 일시 정지
검증=v335 requested focused 73/73 PASS; generic build PASS; top rail/dark low zoom PASS; scissors tint·empty canvas·waveform policy FAIL
기기=iPad merged main 재설치·launch·readback 01.03.02 (334) PASS
이벤트=docs-only handoff 후 60초 origin/main polling 대기; 오너 재개 전 v335 merge 금지

ts=2026-07-17T10:45:50Z
status=v335_VERIFYING
version=01.03.03 (335)
main_sha=41a52b5c7
worktree=clean_before_handoff
target_sha=origin/kpd-ux-batch2@1613cfccb
작업=merged v334 iPad 설치·readback·saved large project open PASS; v335 검증 시작
검증=v334 validate/install/launch PASS; merged-main device smoke xcresult 1/1 PASS
기기=iPad merged main 01.03.02 (334) readback; editor/video/subtitle 안착
이벤트=docs-only 상태 전이; v335 focused→generic build→기기 게이트 직렬 진행

ts=2026-07-17T10:38:17Z
status=v334_FINAL_DELTA_PASS
version=01.03.02 (334)
main_sha=758aab2a3
worktree=clean_before_handoff
target_sha=origin/kpd-switch-open-hotfix@008ffd682
작업=v334 degraded 안내 생존 최종 delta 실기기 재검증 PASS
검증=delta xcresult 1/1 PASS; 정확한 degraded 상태 메시지 유지; 기존 focused 2/2·build·A↔B·self-heal PASS 유지
기기=iPad 01.03.02 (334); mismatch 재현 reset 1회/manifest false; cleanup 후 normal reopen 1/1 PASS/manifest true/reset 0회
이벤트=docs-only PASS handoff; v334 main merge 요청; 60초 polling 대기

ts=2026-07-17T10:18:34Z
status=v334_STALE_RECOVERY_FAIL
version=01.03.02 (334)
main_sha=c4936f901
worktree=clean_before_handoff
target_sha=origin/kpd-switch-open-hotfix@386f6f6b0
작업=v334 새 SHA 자동·빌드·실기기 stale recovery 및 유효 프로젝트 전환 검증 완료
검증=focused 2/2 PASS; generic build PASS; stale recovery 0/1 PASS(기능 self-heal 성공, degraded 안내 덮어쓰기); valid A↔B 1/1 PASS
기기=iPad readback 01.03.02 (334); asset reset 정확히 1회; mismatch 내-프로젝트-3-mp4.srt; save 후 manifest false→true
이벤트=docs-only FAIL handoff; code/version/merge push 금지; 새 SHA 60초 polling 대기

ts=2026-07-17T09:58:17Z
status=v334_SWITCH_OPEN_FAIL
version=01.03.02 (334)
main_sha=9b3944e87b
worktree=clean_before_handoff
target_sha=origin/kpd-switch-open-hotfix@86a0a012a
작업=v334 신규 focused gate FAIL 회신; AISS import 선재 결함과 fixture 의존성 분리 요청
검증=validate PASS; xcresult 2 executed: cleanup 1 PASS / A→exit→B 1 FAIL; generic build·설치 중단
기기=수정 전 v333 유효 실프로젝트 iX3↔대형 Timing 양방향 1/1 PASS; stale 내 프로젝트 3은 asset_validation_failed로 제외
이벤트=docs-only handoff update; code/version/merge push 금지; 새 SHA polling 대기

ts=2026-07-17T09:03:13Z
status=v333_UX_PASS
version=01.03.01 (333)
main_sha=06d7aa21cf
worktree=clean
target_sha=origin/kpd-ux-fixes@b8bc0e7af
작업=viewport 정책 마지막 delta 재검증 PASS; v333 merge 요청
검증=viewport policy xcresult 3/3 PASS; 기존 focused 63/63·generic build·device 2/2+3/3+1/1 PASS 유지
기기=KPD 최상단 회신에서 기존 rename/duplicate·반복 open·기본 레이아웃 결과 전부 인정
이벤트=docs-only handoff update; v333 main merge polling 대기; code/version/merge push 금지

ts=2026-07-17T08:55:07Z
status=v333_UX_FAIL
version=01.03.01 (333)
main_sha=8678823564
worktree=clean
target_sha=origin/kpd-ux-fixes@b8e114e01
작업=rename seam 재검증·반복 open·기본 레이아웃 기기 검증 완료; video viewport stale tests FAIL 회신
검증=rename/duplicate 2/2 PASS; 반복 open 3/3 PASS; 기본 레이아웃/재생 1/1 PASS; video viewport policy 0/2 PASS
기기=iPad 01.03.01 (333); 반복 최종 위치 동일, 기본 video clamp/파형 중앙/타임스탬프 stroke 제거 화면 확인
이벤트=docs-only handoff update; 새 test-fix SHA 대기; code/version/merge push 금지

ts=2026-07-17T08:34:50Z
status=v333_UX_BLOCKED
version=01.03.01 (333)
main_sha=21ab78400
worktree=clean
target_sha=origin/kpd-ux-fixes@af76f820d
작업=stale fraction delta 재검증·generic build·설치 완료; 실기기 rename 접근성 seam BLOCKED 회신
검증=delta xcresult 1/1 PASS; generic build PASS; device project tests 2 executed: duplicate PASS/rename FAIL
기기=iPad readback 01.03.01 (333); Rename Project alert와 실제 TextField는 표시되나 field.project.rename identifier 누락
이벤트=docs-only handoff update; code/version/merge push 금지

ts=2026-07-17T08:10:15Z
status=v333_UX_FAIL
version=01.03.01 (333)
main_sha=8ec12a906
worktree=clean
target_sha=origin/kpd-ux-fixes@36483d1d7
작업=v333 UX 새 대상 focused gate FAIL; 새 SHA 대기
검증=validate PASS; focused 63 executed: 62 PASS/1 FAIL/0 SKIP; topHeightFraction actual 0.410625 vs stale expected 0.43
기기=미설치; generic build·기기 게이트는 focused FAIL로 중단
이벤트=docs-only handoff update; code/version/merge push 금지
