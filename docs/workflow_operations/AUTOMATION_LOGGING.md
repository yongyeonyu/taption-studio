# 자동 테스트와 Codex용 로그 정책

## 목표
- 대표님이 직접 모든 화면을 누르지 않아도 Codex가 UI/UX를 대신 검증한다.
- 로그는 사람이 읽기 좋은 문장보다 Codex가 다음 작업에서 빠르게 판단할 수 있는 구조화 데이터로 남긴다.
- 대표님께는 핵심 결론만 보고하고, 세부 로그는 `Reports/` 아래에 보관한다.

## 필수 원칙
- 모든 주요 UI 컨트롤에는 안정적인 `accessibilityIdentifier`를 붙인다.
- 모든 주요 UX 상태 변경은 구조화 로그 이벤트로 남긴다.
- 자동 테스트는 UI를 실제로 눌러서 검증하는 경로와 Core/UX를 직접 검증하는 경로를 모두 가진다.
- 스냅샷은 대표님 확인용이면서 Codex가 레이아웃 회귀를 판단하는 근거로도 사용한다.

## 로그 형식
- 기본 포맷은 JSON Lines다.
- 앱 실행 중 기본 저장 위치는 앱 sandbox temp의 `tmp/TaptionTemporaryWorkspace/Diagnostics/Automation/latest.jsonl`이다.
- 테스트와 자동화 실행에서는 `AISS_AUTOMATION_LOG_PATH` 환경 변수로 저장 위치를 지정할 수 있다.
- 프로젝트 루트에서 수집한 자동화 로그는 `Reports/Automation/<timestamp>-<device-label>-latest.jsonl`에 보관한다.
- 이벤트는 한 줄에 하나만 쓴다.

예시:
```json
{"event":"file_open_requested","screen":"home","kind":"srt","path_tail":"sample.srt","timestamp":"2026-05-19T02:10:00+09:00"}
{"event":"srt_loaded","segment_count":42,"first_start":0.0,"last_end":183.2,"status":"ok"}
{"event":"video_loaded","duration":184.0,"filename":"sample.mp4","status":"ok"}
{"event":"player_play_toggled","from":"paused","to":"playing","time":0.0}
{"event":"playback_active_subtitle_synced","current_frame":90,"index":2,"status":"ok"}
{"event":"playback_performance_sample","current_frame":90,"process_cpu_percent":8.4,"process_rss_bytes":123456789,"pressure_stage":"normal","status":"ok"}
{"event":"subtitle_boundary_drag_started","segment_id":"...","edge":"end","behavior":"paired_boundary","display_fps":120,"status":"ok"}
{"event":"subtitle_segment_move_started","segment_id":"...","display_fps":120,"status":"ok"}
{"event":"help_opened","screen":"help","topic":"quick-start","topic_count":11,"status":"ok"}
{"event":"srt_export_requested","ad_placement":"srt_export","purchase_state":"free","ad_required":true,"ad_format":"short_interstitial","required_watch_seconds":0,"status":"ready"}
{"event":"subtitle_video_export_requested","ad_placement":"subtitle_video_export","purchase_state":"free","ad_required":true,"ad_format":"rewarded_30s","required_watch_seconds":30,"status":"ready"}
{"event":"export_state_changed","mode":"subtitle_video","state":"exporting","current_frame":900,"total_frames":5400,"status":"ok"}
{"event":"export_completed","mode":"subtitle_video","output_filename":"sample_subtitle_video.mp4","status":"ok"}
{"event":"remove_ads_entitlement_restore_started","product_id":"com.soseolgayumossi.easycaption.removeads","entitlement":"remove_ads","context":"launch","status":"started"}
{"event":"remove_ads_transaction_updates_started","product_id":"com.soseolgayumossi.easycaption.removeads","entitlement":"remove_ads","status":"listening"}
{"event":"purchase_state_changed","entitlement":"remove_ads","state":"active","source":"storekit","purchase_state":"remove_ads","ads_removed":true}
{"event":"remove_ads_storekit_result","product_id":"com.soseolgayumossi.easycaption.removeads","status":"purchased","context":"transaction_update","entitlement":"remove_ads","entitlement_state":"active","source":"storekit","purchase_state":"remove_ads","ads_removed":true,"srt_export_ad_required":false}
{"event":"ad_adapter_result","provider":"placeholder","placement":"srt_export","ad_format":"short_interstitial","ad_unit_id":"test.srt_export.short_interstitial","status":"completed","required_watch_seconds":0,"purchase_state":"free","context":"srt_export"}
{"event":"srt_export_completed","filename":"sample_00.srt","subtitle_count":42,"save_action":"save_as","save_mode":"file_exporter","status":"ok"}
{"event":"aiss_project_final_srt_saved","project_filename":"sample.aissproj","filename":"final.srt","subtitle_count":42,"reference_track_count":2,"status":"ok"}
{"event":"recent_project_recorded","filename":"sample.aissproj","recent_count":1,"status":"ok"}
{"event":"recent_project_opened","filename":"sample","status":"requested"}
{"event":"recent_project_unavailable","filename":"missing","recent_count":0,"status":"missing"}
{"event":"companion_folder_access_prompt_presented","status":"requested"}
{"event":"companion_folder_access_granted","folder":"Captions","status":"ok"}
{"event":"companion_folder_access_cancelled","status":"cancelled"}
{"event":"companion_folder_access_failed","reason":"permission denied","status":"error"}
{"event":"subtitle_style_updated","font_family":"Apple SD Gothic Neo","font_size":42,"alignment":"center","text_color":"#FFFFFF","border_color":"#000000","border_width":1,"shadow_enabled":false,"background_enabled":true,"background_color":"#000000","background_opacity":50,"background_radius":10,"background_margin":10,"background_width":0,"status":"ok"}
{"event":"subtitle_row_deleted","index":2,"remaining_count":6,"status":"ok"}
{"event":"subtitle_segments_merged","left_segment_id":"...","right_segment_id":"...","dragged_segment_id":"...","covered_segment_id":"...","target":"previous","proposed_start_frame":0,"proposed_end_frame":60,"presentation":"boundary","status":"ok"}
{"event":"subtitle_segment_overwrite_applied","keep_segment_id":"...","deleted_segment_id":"...","target":"next","presentation":"segmentLongPress","status":"ok"}
{"event":"video_info_opened","filename":"sample.mp4","resolution":"3840x2160 | 59.94fps","duration":184.0,"fps":59.94,"total_frames":11029,"container":"MOV","codec":"HEVC / H.265","bitrate_bps":24500000,"audio":"1 track | AAC | 2 ch | 48.0 kHz","pixel_format":"420V","chroma":"4:2:0","color_primaries":"BT.2020","transfer":"PQ (ST 2084)","ycbcr_matrix":"BT.2020 | Video range","hdr":"HDR10 / PQ","status":"ok"}
{"event":"video_frame_jump_previewed","target_frame":1200}
{"event":"video_frame_jump_cancelled","restored_frame":1080}
{"event":"voice_input_segment_created","segment_id":"...","start_frame":75,"end_frame":78,"text_length":19,"status":"ok"}
{"event":"voice_input_segment_creation_failed","start_frame":30,"end_frame":31,"reason":"minimum_span","status":"invalid_range"}
{"event":"voice_input_transcription_started","segment_id":"...","index":2,"status":"started"}
{"event":"voice_input_transcription_stopped","segment_id":"...","index":2,"status":"stopping"}
{"event":"voice_input_transcription_applied","segment_id":"...","index":2,"text_length":15,"source":"Apple Speech (on-device)","status":"ok"}
{"event":"voice_input_transcription_failed","segment_id":"...","reason":"on_device_recognition_unavailable","status":"error"}
{"event":"voice_input_transcription_cancelled","segment_id":"...","index":2,"status":"cancelled"}
{"event":"voice_input_vad_segments_applied","requested_segment_count":3,"mapped_segment_count":3,"inserted_segment_count":2,"rejected_overlap_count":1,"first_start":0.5,"last_end":4.4,"source":"Apple Speech (on-device)","status":"partial"}
{"event":"voice_input_vad_segments_failed","requested_segment_count":2,"mapped_segment_count":2,"rejected_overlap_count":2,"reason":"overlap","status":"error"}
{"event":"voice_input_live_vad_started","detector":"WebRTC VAD (BSD)","status":"started"}
{"event":"voice_input_live_vad_stopped","detector":"WebRTC VAD (BSD)","detected_segment_count":2,"status":"stopping"}
{"event":"voice_input_live_vad_applied","detector":"WebRTC VAD (BSD)","detected_segment_count":2,"inserted_segment_count":2,"source":"Apple Speech (on-device)","status":"ok"}
{"event":"voice_input_live_vad_failed","reason":"microphone_permission_denied","detector":"WebRTC VAD (BSD)","detected_segment_count":0,"status":"error"}
{"event":"voice_input_live_vad_cancelled","detector":"WebRTC VAD (BSD)","detected_segment_count":1,"status":"cancelled"}
{"event":"trackpad_zoom_tool_used","tool":"zoom_in","scale":1.5,"fit_to_view":false,"status":"ok"}
{"event":"trackpad_special_action_used","action":"play","control":"playback_toggle","status":"ok"}
{"event":"editor_settings_updated","invert_trackpad_direction":true,"white_mode_enabled":true,"text_size_step":2,"text_scale_factor":1.1,"status":"ok"}
{"event":"subtitle_quantization_overlap_corrected","context":"srt_load","corrected_count":3,"fps":29.97,"status":"ok"}
{"event":"speech_auto_caption_applied","source":"Apple Speech","segment_count":42,"first_start":0.0,"last_end":183.2,"status":"ok"}
```

## UI 식별자 규칙
- 화면: `screen.home`, `screen.editor`
- 화면: `screen.home`, `screen.editor`, `screen.help`, `screen.paywall`
- 버튼: `button.open_file`, `button.open_project`, `button.recent_project.<index>`, `button.help`, `button.help.close`, `button.help.topic.<id>`, `button.exit`, `button.player.play_pause`, `button.player.seek_zero`, `button.video.frame_jump`, `button.video.frame_jump.decrement`, `button.video.frame_jump.increment`, `button.video.frame_jump.digit.<digit>`, `button.video.frame_jump.clear`, `button.video.frame_jump.delete`, `button.video.frame_jump.cancel`, `button.video.frame_jump.ok`, `button.video.info`, `button.voice_input`, `button.voice_input.mark_start`, `button.voice_input.create_segment`, `button.voice_input.live_vad`, `button.voice_input.cancel`, `button.voice_input.start_listening`, `button.voice_input.stop_listening`, `button.voice_input.cancel_speech`, `button.voice_input.start_live_vad`, `button.voice_input.stop_live_vad`, `button.export_srt`, `button.subtitle_style`, `button.settings`, `button.settings.text_size.decrease`, `button.settings.text_size.increase`, `button.purchase.remove_ads`, `button.purchase.restore`
- 하단 메뉴 버튼의 accessibility value는 `normal` 또는 `selected`로 표시하며, 선택된 메뉴 텍스트는 형광 핑크로 렌더링한다.
- 키보드 편집 바: `bar.keyboard_edit`, `button.keyboard_edit.settings`, `label.keyboard_edit_prompt`, `button.keyboard_edit.apply`
- 패널: `panel.subtitle_editor`, `panel.video_player_surface`, `panel.video_player_placeholder`, `panel.timeline`, `panel.waveform`, `panel.subtitle_track`, `panel.touch_widget_popup`, `popup.settings`
- 설정 제어: `toggle.settings.invert_trackpad_direction`, `toggle.settings.white_mode`, `label.settings.text_size.value`
- 패널: `panel.ad.banner`, `panel.ad.export_gate`, `panel.recent_projects`, `panel.help.topic_list`, `panel.help.topic_detail`, `panel.voice_input_boundary`, `panel.voice_input_speech`, `panel.voice_input_live_vad`, `panel.keyboard_navigation`
- overlay: `overlay.voice_input_live_vad`
- Speaker assign: `button.speaker_assign.<speaker_id>` in the subtitle editor. Timeline segment speaker lane/badge display is disabled in the current touch-editing build.
- 자막 에디터 편집: `field.subtitle_segment_text.<index>`
- 자막 에디터 scrollbar는 accessibility-hidden visual overlay로 표시한다. 검증은 `list.subtitle_segments`, `row.subtitle_segment.<index>`, simulator snapshot, and `SubtitleEditorPanelLayoutMetricsTests`로 한다.
- 저장 전 변경 표시: 마지막 저장 baseline 이후 subtitle length가 실제로 바뀐 row의 time tag는 fluorescent pink, text가 바뀐 자막 row와 timeline segment text는 fluorescent yellow로 표시한다. 단순 위치 재배치처럼 duration이 그대로인 timing change는 pink marker를 넓게 퍼뜨리지 않는다. 일반 SRT export 성공 또는 `.aissproj` final.srt direct save 성공 후 marker는 사라진다.
- 타임라인 핸들/편집: `handle.subtitle_arrow.start`, `handle.subtitle_arrow.end`, `handle.diamond.start`, `handle.diamond.end`, `handle.playhead_slice`, `handle.editor_layout.horizontal`, `handle.editor_layout.vertical`, `handle.keyboard_navigation.move`, `tile.subtitle_segment.<index>`, `field.subtitle_timeline_text.<index>`, `control.subtitle_text_slice`, `trackpad.timeline`, `button.trackpad.playPause`, `button.trackpad.zoom_in`, `button.trackpad.zoom_out`, `button.trackpad.show_ten_seconds`, `button.trackpad.fit_timeline`, `button.keyboard_navigation.up`, `button.keyboard_navigation.down`, `button.keyboard_navigation.left`, `button.keyboard_navigation.right`. Arrow handle accessibility value is `normal`, `selected`, or `merge preview`. Diamond handle accessibility value is `normal` or `selected` because it now serves attached-boundary joint movement only, and the `handle.diamond.*` identifiers are present only when that subtitle edge is actually attached to a neighbor. The subtitle/video vertical split handle and the subtitle/timeline horizontal split handle stay gray, expose separate resize labels, and nearby ruler/canvas drags keep their own gesture ownership. The touch widget now splits into a dotted main trackpad surface plus a plain right special touch area for quick actions, so special-area taps must never begin trackpad pan/pinch/playhead gestures. While keyboard-visible text editing is active, the floating keyboard-navigation overlay appears outside the keyboard; subtitle-editor mode enables all four arrow buttons, while timeline inline edit keeps `button.keyboard_navigation.up/down` visible but gray-disabled. Playhead visual state is fluorescent green in resting/selected mode and fluorescent purple in moving mode, and the visible waveform/subtitle playhead markers now use the same narrow rectangular handle language.
- 자막 스타일: `popup.subtitle_style`, `button.subtitle_style.tab.text`, `button.subtitle_style.tab.effect`, `button.subtitle_style.tab.background`, `button.subtitle_style.font_menu`, `button.subtitle_style.font.<font_id>`, `button.subtitle_style.apply`, `button.subtitle_style.reset`, `preview.subtitle_style`
- 텍스트/상태: `label.status`, `label.version`, `label.player.time`, `label.video.position`, `label.video.time`, `label.video.frame`, `label.video.frame_jump_input`, `label.video.frame_jump_preview`, `label.video.info`, `label.video.filename`, `label.video.info.file`, `label.video.info.resolution`, `label.video.info.fps`, `label.video.info.duration`, `label.video.info.frames`, `label.video.info.current`, `label.video.info.container`, `label.video.info.codec`, `label.video.info.bitrate`, `label.video.info.audio`, `label.video.info.pixel_format`, `label.video.info.chroma`, `label.video.info.color_primaries`, `label.video.info.transfer`, `label.video.info.ycbcr`, `label.video.info.hdr`, `label.voice_input.current`, `label.voice_input.start`, `label.voice_input.duration`, `label.purchase.state`, `label.help.version`
- 팝업/입력: `popup.video.frame_jump`, `popup.video.info`, `popup.subtitle_split`, `popup.silence_playhead_add`, `button.silence_playhead_add.previous`, `button.silence_playhead_add.next`, `popup.subtitle_merge`, `popup.subtitle_selection_actions`, `button.subtitle_merge.overwrite`, `button.subtitle_merge.merge`, `button.subtitle_selection_action.merge`, `button.subtitle_selection_action.overwrite`, `button.subtitle_selection_action.move`, `button.subtitle_selection_action.delete`
- 리스트/행: `list.subtitle_segments`, `row.subtitle_segment.<index>`
- 자막 행 상태: `row.subtitle_segment.<index>`의 accessibility value는 `ok`, `active`, `overlap`, `active overlap` 중 하나다.
- `label.video.position`, `panel.timeline`, `panel.subtitle_track`은 같은 frame-locked player position 값을 노출해 플레이어 시간과 타임라인 playhead 동기화를 검증한다.
- 광고 placement 값은 `home_banner`, `help_banner`, `srt_export`, `video_export`, `subtitle_video_export` 중 하나를 쓴다.
- 구매 상태 값은 `free` 또는 `remove_ads`이며, 광고 제거 entitlement는 `remove_ads`로 기록한다.
- StoreKit Testing 결과 상태 값은 `product_loaded`, `product_unavailable`, `purchased`, `restored`, `not_purchased`, `pending`, `user_cancelled`, `revoked`, `unverified`, `failed` 중 하나를 쓴다.
- StoreKit result `context` 값은 `manual_purchase`, `manual_restore`, `launch`, `transaction_update` 중 하나를 쓴다.
- 광고 adapter provider 값은 `placeholder` 또는 `admob`이다. 현재 top banner는 `admob`, export gate는 `placeholder` provider를 사용한다.
- 광고 adapter result 상태 값은 `skipped`, `ready`, `completed`, `unavailable`, `failed` 중 하나를 쓴다.
- Free 상태의 top banner live SDK path는 `admob_home_banner_blocked`, `admob_home_banner_request`, `admob_home_banner_loaded`, `admob_home_banner_failed`, `admob_home_banner_impression` 이벤트를 남긴다. 공통 필드는 `placement`, `provider`, `format`, `status`, `ad_unit_id`, `ad_width`, `ad_height`이고, blocked는 `reason=consent_not_ready|root_view_controller_missing`, failed는 `error_domain`, `error_code`, `message`를 함께 기록한다.

## Late-June Edit-Mode Trace Contract

이번 01.00.13 edit-mode stabilization 이후, 키보드/팝업/플레이헤드 회귀를 볼 때는 아래 이벤트와 필드를 우선 확인한다. 로그를 늘릴 때도 reset성 로그를 무작정 추가하지 말고, action 순서와 owner target이 보이도록 남긴다.

- `keyboard_hide_request_context`
  - 필수 필드: `editing_session_target_id`, `editing_timeline_subtitle_id`, `selected_subtitle_id`, `active_subtitle_id`, `pending_explicit_keyboard_hide`, `visible_text_input_available`, `has_active_text_input_registration`, `has_focused_text_input_registration`
  - 목적: 화면 밖 row나 remount 상태에서도 explicit hide가 visible `UITextView`가 아니라 edit session target 기준으로 처리되는지 확인한다.
- `cursor_visibility_context`
  - 필수 필드: `editing_session_target_id`, `cursor_visible`, `row_visible`, `timeline_viewport_offset_x`, `scroll_offset_y`, `keyboard_height`
  - 목적: 커서가 화면 밖으로 벗어난 뒤 좌/우 refresh가 있어야만 keyboard hide가 먹는지 구분한다.
- `timeline_scrub_edit_cursor_sync`
  - 필수 필드: `target_frame`, `selected_before`, `selected_after`, `active_before`, `active_after`, `editing_target_before`, `editing_target_after`, `sync_source`
  - 목적: 플레이헤드 이동 시 subtitle segment highlight와 subtitle editor cursor가 같은 target으로 따라가는지 확인한다.
- `timeline_user_navigation_boundary_guard`
  - 필수 필드: `is_boundary_drag_keyboard_preservation_active`, `guarded_deferred_focus_cancel`, `guarded_transient_release`, `navigation_reason`
  - 목적: boundary drag 중 normal navigation teardown이 edit-mode state를 떨어뜨리지 않는지 확인한다.
- `keyboard_will_hide_context`
  - 필수 필드: `active_text_view_is_first_responder`, `retention_text_field_is_first_responder`, `editing_session_target_id`, `preservation_elapsed_ms`, `is_playing`
  - 목적: keyboard hide가 user intent인지, boundary/playback/focus-transfer 중 발생한 side effect인지 구분한다.
- `touch_widget_popup_layout`
  - 필수 필드: `popup_kind`, `keyboard_height`, `effective_keyboard_height`, `container_already_keyboard_reduced`, `available_rect`, `popup_rect`, `clamped_by_keyboard`
  - 목적: overwrite/merge/delete popup이 root overlay 안에서 키보드 영역을 침범하지 않는지 확인한다.
- `subtitle_merge_proposal_popup_confirmed`
  - 필수 필드: `action`, `presentation`, `keep_segment_id`, `covered_segment_ids`, `editing_session_target_before`, `editing_session_target_after`
  - 목적: `overwrite`, `merge`, `delete` commit 후 edit-mode session이 `.normal`로 내려가지 않는지 확인한다.
- `playback_toggle_context`
  - 필수 필드: `from_state`, `to_state`, `current_frame`, `selected_subtitle_id`, `active_subtitle_id`, `editing_session_target_id`, `preserved_editing_session`
  - 목적: edit-mode playback이 일반모드 active subtitle sync를 공유하면서 text focus/session teardown을 유발하지 않는지 확인한다.

성공 기준:

- boundary drag 세션 중 `keyboardWillHide`가 증가하지 않는다.
- overwrite/merge/delete popup rect가 keyboard rect와 겹치지 않는다.
- playback start/stop 및 playhead navigation 후 `selected_subtitle_id`, `active_subtitle_id`, `editing_session_target_id`가 의도한 target으로 reconcile된다.

## 첫 기능 자동 검증 범위
- 앱 시작 시 `app_launched` 이벤트가 남는다.
- 에디터 화면 진입 시 `screen_viewed` 이벤트가 남는다.
- 홈 화면에서 `Open File` 버튼이 존재한다.
- 상단 1줄 `panel.ad.banner`는 Free 상태의 Home/Editor 전역에서 표시되고, `Remove Ads` active 상태에서는 hidden presentation으로 전환되어 SDK banner request를 보내지 않는다.
- `Save`를 누르면 Free/Remove Ads 모두에서 `panel.ad.export_gate` save summary가 먼저 표시되고, changed subtitle counts와 current/save-as filenames가 노출된다.
- save summary에는 visible `Cancel` 버튼이 없고, 바깥 tap이 dismiss/cancel 역할을 맡는다.
- Free 상태에서만 사용자가 `Save` 또는 `Save As`를 고른 뒤 `ad_adapter_result`가 `completed`로 기록되고 direct save 또는 iOS document exporter가 이어진다.
- `Remove Ads` active 상태에서도 같은 save summary가 보이지만 banner/short save/export ad decision은 `none`/skipped로 유지된다.
- 샘플 SRT를 로드하면 자막 에디터 패널에 타임코드와 텍스트가 표시된다.
- 자막 에디터에서 순번/시간 태그 탭과 자막 텍스트 single tap은 선택과 playhead 동기화만 수행하고, 자막 텍스트 double tap만 `field.subtitle_segment_text.<index>` 편집 상태로 전환해 키보드를 표시한다. 자막 텍스트 편집 중 `Shift+Enter` 또는 소프트 키보드 줄바꿈은 한 자막 안에서 최대 2줄까지만 허용하고, 자막 에디터 row는 명시적 2줄 텍스트에 맞춰 높이를 늘린다.
- 비디오가 로드된 상태에서는 하단 `button.voice_input`이 보이고, 탭하면 `panel.voice_input_boundary`가 열린다. 이 패널은 현재 frame과 임시 start boundary를 표시하고, 사용자가 gap 안에서 `Mark Start`와 `Create Segment`를 사용해 placeholder `Voice input pending` subtitle을 만든다. 첫 pass에서는 Speech Recognition이나 Microphone permission을 요청하지 않는다.
- 샘플 영상을 로드하면 비디오 플레이어 패널이 loaded 상태가 된다.
- 플레이어 최소 메뉴에서 재생/일시정지와 0초 이동이 호출된다.
- 플레이어의 두 줄 시간/프레임 badge를 누르면 `popup.video.frame_jump`가 열리고, system keyboard 없이 popup 안 numeric pad와 좌우 1프레임 버튼으로 목표 프레임을 조정한다. 첫 숫자 입력은 현재 frame 전체 선택 상태를 대체하며, 변경 중에는 뒤의 video player가 즉시 preview seek를 수행하고 `video_frame_jump_previewed`를 남긴다. `OK`는 `video_frame_jump`로 commit하고, `Cancel` 또는 dimmed background tap은 원래 frame으로 exact restore하며 `video_frame_jump_cancelled`를 남긴다.
- 플레이어 우측 파일 이름/정보 영역(`button.video.info`)을 누르면 `popup.video.info`가 열리고, 파일명, 해상도, FPS, duration, 총 frame, 현재 time/frame, container, codec, bitrate, audio, pixel format, chroma, color primaries, transfer, YCbCr, HDR를 표시한다. 상세창은 닫기 버튼 없이 dimmed background tap으로 닫고 `video_info_opened` 이벤트를 남긴다. 중앙 재생/일시정지 overlay는 이 정보 버튼 영역을 덮으면 안 된다.
- Voice boundary panel에서 유효한 gap range가 만들어지면 `button.voice_input.create_segment`가 활성화되고, commit 시 `voice_input_segment_created`가 `start_frame`, `end_frame`, `text_length`와 함께 기록된다. 겹침이나 0.1초 미만 range는 `voice_input_segment_creation_failed`와 `reason=overlap|minimum_span`으로 남긴다.
- 선택된 `Voice input pending` placeholder가 있을 때 하단 `button.voice_input`을 다시 누르면 `panel.voice_input_speech`가 열린다. `button.voice_input.start_listening`을 눌렀을 때만 Speech Recognition/Microphone permission을 요청하고, live session 시작/정지/적용/실패/취소는 각각 `voice_input_transcription_started`, `voice_input_transcription_stopped`, `voice_input_transcription_applied`, `voice_input_transcription_failed`, `voice_input_transcription_cancelled`로 남긴다.
- Speech panel은 `label.voice_input.segment`, `label.voice_input.speech_duration`, `label.voice_input.source`, `label.voice_input.transcript`를 노출한다. `Stop` 뒤 finalized transcript는 같은 subtitle segment timing에 적용되고, 실패나 cancel은 placeholder를 그대로 남겨 retry할 수 있어야 한다.
- Voice boundary panel에서 `button.voice_input.live_vad`를 누르면 `panel.voice_input_live_vad`가 열린다. panel은 `label.voice_input.live_vad_duration`, `label.voice_input.live_vad_segment_count`, `label.voice_input.live_vad_detector`, `label.voice_input.live_vad_source`를 노출하고, `button.voice_input.start_live_vad` / `button.voice_input.stop_live_vad`로 session을 제어한다. `Voice Capture` dismiss는 visible cancel button이 아니라 full-screen `overlay.voice_input_live_vad` outside tap이 맡는다.
- 현재 live path는 `WebRTC VAD (BSD) -> Apple Speech (on-device) -> VoiceInputVADSegmentMapper -> gap-safe subtitle insert`다. `Start`는 `voice_input_live_vad_started`, `Stop`은 `voice_input_live_vad_stopped`, apply/fail/cancel은 각각 `voice_input_live_vad_applied`, `voice_input_live_vad_failed`, `voice_input_live_vad_cancelled`를 남겨야 한다.
- Voice VAD mapping/apply slices should continue to log `voice_input_vad_segments_applied` or `voice_input_vad_segments_failed` with requested/mapped/inserted/rejected counts so detector backend changes 이후에도 seam failure point를 구분할 수 있어야 한다.
- 자막 에디터/비디오 플레이어 사이에는 세로형 `handle.editor_layout.horizontal`이 있고, 비디오 플레이어 하단 중앙에는 가로형 `handle.editor_layout.vertical`이 있다. 두 handle 모두 gray rectangular bar로 표시되며, 실제 handle 자체를 drag할 때만 split resize가 시작된다. 첫 설치는 항상 기본 split으로 시작하고, 너무 작은 자막 에디터/비디오/세그먼트 영역은 minimum-size clamp로 막는다.
- 재생/스크럽 중 현재 프레임 기준 활성 자막이 계산되고, 무음 구간은 활성 자막 overlay로 표시되지 않는다.
- 자막 리스트는 선택 row를 가운데로 스크롤한다. 자막 세그먼트/다이아몬드 터치 편집은 현재 위치를 유지하고 자동 중앙 이동을 하지 않는다. 재생 중에는 활성 playback row를 자동 하이라이트하고, 텍스트 편집이나 split/merge 팝업 중에는 자동 스크롤로 커서를 빼앗지 않는다.
- 에디터 전역 두 손가락 탭은 기존 `subtitle_edit_undone` / `subtitle_edit_undo_unavailable` 경로로 Undo를 호출하고, 세 손가락 탭은 기존 `subtitle_edit_redone` / `subtitle_edit_redo_unavailable` 경로로 Redo를 호출한다. 이 gesture layer는 window에 붙고 `cancelsTouchesInView=false`를 유지해 기존 드래그/탭/키보드 입력을 막지 않는다.
- 자막 세그먼트 split은 플레이헤드를 분리할 프레임에 둔 뒤 `handle.playhead_slice` 직사각형 핸들을 아래로 내려 시작한다. waveform lane의 visible playhead도 같은 폭의 rectangular handle language를 사용한다. 플레이헤드는 resting/selected 상태에서 raised fluorescent-green visual state를 사용하고, trackpad `press-to-arm` purple move state 또는 waveform scrub으로 실제 이동 중일 때는 fluorescent-purple moving state로 바뀌며 diamond controls와 겹치지 않게 waveform segment line 쪽에 배치된다. 자막 본문 드래그는 비활성화하고, 하단 `trackpad.timeline` 영역이 timeline pan/pinch를 담당한다. split 팝업은 `panel.touch_widget_popup` 안의 `popup.subtitle_split`으로 열리고, 원문 텍스트 슬라이스 컨트롤(`control.subtitle_text_slice`)로 좌우 텍스트 분리 위치를 조정한다. 무음 구간 split 선택은 subtitle track 위 `popup.silence_playhead_add` inline choice로 표시되며, 왼쪽/오른쪽 `button.silence_playhead_add.previous` / `button.silence_playhead_add.next`가 플레이헤드 기준 이전/다음 silence side를 만든다. 화살표 밖을 누르면 취소된다. 터치 위젯 edit popup 또는 silence inline choice가 열려 있는 동안 `trackpad.timeline`의 accessibility value는 popup active 상태를 노출하고 trackpad pan/playhead-drag/pinch gesture는 멈춘다.
- 자막 세그먼트 merge 팝업의 `merger`는 데스크탑 화살표 정책처럼 드래그한 자막 ID를 유지한 채 제안된 프레임 범위로 커밋하며, 이전 자막을 덮은 현재 자막은 `이전 텍스트 + 현재 텍스트` 순서로 합쳐진다. Arrow merge/overwrite 후보를 잡으면 active handle은 형광 초록 상태를 유지하고, covered target subtitle은 원래 길이로 복귀한 뒤 fluorescent green 50% dimming으로 표시된다. `popup.subtitle_merge`는 `button.subtitle_merge.overwrite`와 `button.subtitle_merge.merge`만 노출하고 outside tap으로 취소한다. Diamond는 이 popup을 열지 않는다.
- 선택된 자막 세그먼트를 long-press하면 anchor border가 fluorescent red로 바뀌고, 좌우 drag가 threshold를 넘으면 이전/다음 자막이 같은 fluorescent-red range selection에 추가된다. release 후 `popup.subtitle_selection_actions`는 `Merge`, `Overwrite`, `Move`, `Delete`를 보여주고, `Merge` / `Overwrite`는 2개 이상 선택일 때만 활성화된다. `Move`는 현재 live action이며 `subtitle_selection_move_started` / `subtitle_selection_moved`를 남기고, single 또는 multi selected subtitles를 하나의 clip block처럼 duration 유지 상태로 재배치한다. 이동 중 선택 block edge가 다른 subtitle edge에 닿으면 fluorescent-purple insertion cursor가 보이고, drop 후 surrounding subtitle timing과 subtitle editor ordering이 같은 frame-first 규칙으로 다시 정렬된다.
- 타임라인 자막 세그먼트의 `field.subtitle_timeline_text.<index>` 편집도 한 자막 안에서 최대 2줄 줄바꿈을 허용하며, 자막 세그먼트 내부 speaker badge/lane은 표시하지 않는다.
- 플레이어 시간 badge, waveform playhead, 자막 segment playhead는 `TimelinePlayerSync`가 만든 같은 프레임 값을 기준으로 움직인다.
- SRT/project/video metadata load 이후 1프레임 미만의 subtitle overlap은 FPS 양자화 오차로 보고 앞 자막 end를 뒤 자막 start에 맞춘다. 실제 1프레임 이상 겹치는 구간은 계속 overlap 상태로 남겨 editor와 segment track에서 빨간색으로 표시한다.
- 웨이브폼/타임라인 scrub seek는 오래된 pending seek를 취소하고, 영상 FPS와 기기 display FPS 기준의 preview tolerance를 써서 드래그 중 프레임 기준 UI가 뒤처지지 않게 한다.
- 자막 화살표와 다이아몬드 드래그 시작 로그는 기기 `display_fps`를 기록한다. UI 프리뷰는 드래그 중 자막 모델 전체를 매번 저장하지 않고 frame-range preview를 display refresh cadence로 갱신한 뒤, 손을 뗄 때 실제 자막 timing을 커밋한다. 자막 세그먼트 트랙은 `SubtitleSegmentRenderWindow`로 화면 주변 구간만 SwiftUI hit/edit 뷰로 유지하고, segment chrome은 비동기 `Canvas` 2D 레이어에서 그려 긴 파일에서 자막 간 이동 시 offscreen view 재구성을 피한다. `trackpad.timeline`은 터치 포인트를 표시하고 한 손가락 pan, 한 손가락 `0.2초` press-to-arm 뒤 이어지는 playhead movement mode, 두 손가락 pinch zoom, 의도적인 pinch-fit을 담당한다. 한 손가락 pan은 기본적으로 viewport center subtitle을 따라가며, focus가 바뀔 때마다 `subtitle_selection_playhead_synced` 경로로 playhead를 그 subtitle start frame에 맞춘다. global canvas viewport가 파일 왼쪽/오른쪽 끝에 clamp된 뒤에도 남은 drag를 같은 방향 edge focus로 바꿔 subtitle editor와 segment selection을 first/last subtitle까지 계속 이동시키고, 그동안 playhead도 같은 규칙으로 새 focus subtitle start frame을 따른다. purple playhead movement mode가 활성화되면 accessibility value에 armed 상태가 반영되고 pinch zoom은 일시 정지된다.
- 글로벌 캔버스 scrub은 `timeline_navigation_scrubbed` 이벤트로 최종 `target_frame`을 기록한다. 드래그 중 preview seek는 `TimelineScrubSeekCoalescer`가 확대된 긴 영상에서 12/8/6fps adaptive cadence로 줄이고, waveform/ruler/fallback lane은 현재 viewport 구간만 비동기 Canvas 계층에서 그려 긴 영상 확대 상태의 offscreen rendering을 피한다. Video preview는 프록시 파일을 만들지 않고 AVPlayerItem 표시 전용 1280x720 maximum-resolution hint를 사용하며, `AISS_VIDEO_PREVIEW_720P_HINT=0`으로 비교 실행할 수 있다. Subtitle segment chrome은 기본 GPU-friendly drawing group 경로를 사용하되 `AISS_SUBTITLE_SEGMENT_DRAWING_GROUP=0`으로 비교 실행할 수 있다.
- `playback_performance_sample` 이벤트는 재생 시작/재생 중 간격/정지 시점의 현재 프레임, 기기 display FPS, 앱 process CPU, RSS/virtual memory, available memory ratio, pressure stage를 기록한다.
- `trackpad_zoom_tool_used` 이벤트는 우측 상단 trackpad zoom widget 탭이 실제로 tool action으로 도달했는지 기록하며, `tool`은 `zoom_in`, `zoom_out`, `show_ten_seconds`, `fit_timeline` 중 하나다.
- `trackpad_special_action_used` 이벤트는 우측 special touch area의 quick action이 실제로 도달했는지 기록하며, 현재 `action`은 `play` 또는 `pause`, `control`은 `playback_toggle`이다.
- `waveform_load_started` 이벤트는 waveform 추출/cache build가 background task로 시작됐는지 기록한다.
- `waveform_loaded` 이벤트는 원본 peak 수, `WaveformLowResolutionCache` level 수, async 여부, elapsed ms를 함께 기록해 렌더링 전 저해상도 캐시 생성 여부를 검증한다.
- `waveform_fallback_enabled` 이벤트는 오디오 waveform이 비어 있어도 frame ruler와 subtitle segment 편집을 계속 사용할 수 있는 fallback timeline이 켜졌는지 기록한다.
- `panel.timeline` accessibility value는 원본 peak 수, cache level 수, waveform loading/fallback state를 함께 노출해 cache-backed 2D waveform 렌더 경로와 비동기/fallback 상태를 검증한다.
- 같은 이름 SRT + 영상은 한 프로젝트 상태로 묶인다.
- `.aissproj`에서 열린 자막 저장은 editable `final.srt`만 갱신하고, STT1/STT2 reference track 파일은 쓰기 대상에서 제외한다.
- `.aissproj`가 성공적으로 열리면 `recent_project_recorded`가 남고, Home의 `panel.recent_projects`에서 다시 열면 `recent_project_opened`가 남는다. 접근할 수 없는 최근 프로젝트는 제거하고 `recent_project_unavailable`을 기록한다.
- Help 화면이 열리고 현재 구현된 기능이 설명된다.
- Help 화면은 `screen.help`, `panel.help.topic_list`, `panel.help.topic_detail`, `label.help.version`으로 검증한다.
- Help content covers Quick Start, Open Files, Edit Subtitles, Video Player, Timeline, Export, Free and Pro, current limits, and ad boundaries.
- Subtitle style updates use the bottom Style button, desktop text/effect/background groups, touch-friendly font menu and swatches, text-size one-step controls, text-width background by default, optional manual `background_width`, live rounded background preview, video overlay preview, and `subtitle_style_updated` logs.
- 무료 상태에서는 SRT export에 `short_interstitial`, video/subtitle-video export에 `rewarded_30s` 광고 결정이 나오고, 광고 제거 상태에서는 모든 placement가 `none`으로 억제된다.
- top banner는 real AdMob SDK 경로를 사용하고, export gate는 `AdMobAdServing` protocol과 placeholder adapter가 placement별 test ad unit request/result를 만든다. 이 경계는 광고 SDK를 붙여도 편집 UI와 광고 정책을 흔들지 않기 위한 것이다.
- 앱 시작 시 Remove Ads current entitlement를 한 번 확인하고, 실행 중 StoreKit transaction update listener가 구매/취소/환불성 변경을 `MonetizationState`에 반영한다.
- `RemoveAds.storekit` local product, StoreKit purchase/restore/current-entitlement result mapping, transaction update mapping, and `remove_ads_storekit_result` logs are covered before real App Store Connect products are attached.
- `ExportStateModel` defines payloads for future video/subtitle-video export logging: `video_export_requested`, `subtitle_video_export_requested`, `export_state_changed`, `export_progress_updated`, `export_completed`, `export_failed`, and `export_cancelled`, with filename tails only and no full user file paths.

## 보고 방식
- 대표님 보고: 성공/실패, 스냅샷 경로, 다음 작업 1개만 짧게.
- Codex용 로그: 자세한 상태, 카운트, 파일명, 타임코드, 실패 원인을 JSONL로 저장.
- 실패 시에는 `Reports/Automation/latest_failure.json`에 마지막 실패 이벤트와 추천 디버그 경로를 저장한다.
- 필요 시 사용한 모델/추론 강도 상승 이유는 대표님 보고에 한 줄만 남긴다.
- 세부 추론 과정은 로그에 남기지 않고, 재현 가능한 입력/출력/오류/검증 결과만 남긴다.

## 금지
- 로그에 전체 파일 경로, 개인정보, 긴 SRT 본문 전체를 그대로 남기지 않는다.
- 대표님께 긴 빌드 로그를 그대로 보내지 않는다.
- UI 변경을 자동화 편의성만으로 임의 변경하지 않는다.
