DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T195444Z-cpd
TIMESTAMP=2026-07-06T19:59:23Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T195444Z-cpd.json

I have enough to complete the review. Here is my read-only finding report.

---

DEX_REVIEW_READY
역할: 크피디
범위: Group D Photos project reopen hotfix false-confidence review on latest main b5023dd42 (runtime centered on 989b9e900)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md (부트스트랩/계약)
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift (loadAISSProject, restorePhotoLibraryVideoForProjectLoad, attachPhotoLibraryProjectVideo, shouldRestorePhotoLibraryVideoDirectlyForProjectLoad, projectLevelPhotoRuntime* helpers)
- ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift (attachNLEPhotoLibraryRuntimeAsset, canAttach* helpers, scheduleNLEMultisourcePlayerRebuild, nle_multisource_composition_rebuild_completed, logNLEMultisourcePlayerReadyWhenAvailable, reattachNLEPhotoLibraryRuntimeAssets)
- ios/Taption/UI/Release/ContentViewModel+Waveform.swift (beginMediaLoadSession, shouldPreserveProjectOpenWaveformSurfaceForMediaLoad, reloadWaveformAndSpeechRegionsForNLEMultisourceComposition, scheduleDeferredWaveformStart)
- ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift (prepareLoadedMediaPlayerIfNeeded)
- ios/Scripts/analyze_photos_project_reopen_log.py, ios/Scripts/run_photos_project_reopen_log_gate.sh, ios/Scripts/test_analyze_photos_project_reopen_log.py (존재 확인)
- docs/planning_queue/ACTION_ITEMS.md (`photos-album-project-reopen-video-restore-regression` boundary rows ~112–225, 1276–1443)

결론:
전반적으로 이 배치의 방어 설계는 건전합니다. 특히 analyzer가 `project_photo_video_restored`나 direct-picker 성공, `player != nil`을 reopen 종결 증거로 인정하지 않고, same-trace `nle_multisource_player_ready` + `item_status=ready_to_play`를 별도로 요구하는 부분이 false-confidence를 잘 막습니다. 다만 앱 로그 방출측(runtime)에 세 가지 false-confidence 잔여 위험이 있고, 이것은 코드 버그가 아니라 "로그만 보고 통과로 오독할 수 있는" 위험입니다. 아래 답변 참조.

findings:

1) 프로젝트-로컬 ph://clip_* fan-out이 mixed-source clip에 하나의 Photos asset을 잘못 붙일 수 있는가
- 부분적 위험 있음(설계상 대부분 차단, 잔여 경계 존재).
- fan-out 진입은 `shouldRestorePhotoLibraryVideoDirectlyForProjectLoad`가 true일 때만이고, 실제 attach 대상은 `attachNLEPhotoLibraryRuntimeAsset(attachesUnidentifiedPhotoClips:true, sourceIdentities:, clipIDRoots:)`에서 결정됩니다.
- 핵심 안전장치: `projectLevelPhotoRuntimeSourceIdentitiesForDirectRestore` / `projectLevelPhotoRuntimeClipIDRootsForDirectRestore`가 split root가 정확히 1개(`splitRoots.count == 1`)로 collapse될 때만 허용 set을 반환하고, 아니면 빈 set을 반환 → mixed-source면 fan-out 비활성.
- 진짜 다른 ph:// identifier를 가진 clip은 `clipIdentifierCandidates`가 non-empty → `canAttachProjectLocalPhotoIdentifierClip` 경로로 가고, 실제 photo identifier는 `clip_`/`_cut_` root가 없어 `projectLocalPhotoIdentifierRoot`가 nil → 거부됨. 정상.
- 잔여 위험: `canAttachUnidentifiedProjectPhotoClip`는 `allowedSourceIdentities`에 file-URL 기반 source identity까지 포함할 수 있습니다(`unidentifiedVideoClipSourceIdentities`는 file clip도 수집). 프로젝트에 "단일 파일에서 잘라낸 unidentified file clip들 + 프로젝트 레벨 photo identifier"만 있는 경우 splitRoots가 1로 collapse되어, 한 Photos asset이 file-backed clip에 attach될 수 있는 이론적 경계가 있습니다. 실사용에서는 clip ID가 UUID 기반이라 서로 다른 source가 우연히 1 root로 collapse될 확률은 낮지만, root 추출이 휴리스틱(`_cut_[0-9]+$` strip + 확장자 strip)이라 증명 없이 "안전하다"고 단정하면 안 됩니다.
- 즉, "일반적 mixed-source에서 오부착은 count>1 guard로 차단"이지만 "단일-root로 collapse되는 unidentified 집합"이라는 좁은 경계는 로그로 반드시 확인해야 합니다(현재 로그는 attach된 clip만 기록, skip/거부 이유 및 각 clip의 source identity를 남기지 않음 → 오부착을 로그만으로 판별 불가).

2) NLE runtime attach 실패인데 `project_photo_video_restored`가 여전히 ok로 찍힐 수 있는가
- 예, 찍힐 수 있습니다(핵심 false-confidence 지점).
- `runtimeAttachmentStatus`는 `projectVideoClipCount == 0 || attachedClipCount == projectVideoClipCount`이면 "ok"입니다. 이 값은 **동기적으로** `attachNLEPhotoLibraryRuntimeAsset` 반환 직후 계산됩니다. 실제 composition rebuild와 player readiness는 이후 async Task(`scheduleNLEMultisourcePlayerRebuild`)에서 일어나므로, "ok"는 오직 "nleRuntimeAssetByClipID 딕셔너리에 video clip 수만큼 asset을 넣었다"만 의미하고 재생 가능성/컴포지션 성공을 증명하지 않습니다.
- 특히 `projectVideoClipCount == 0`(단일 video, NLE timeline 없음)이면 무조건 "ok" → NLE attach가 아예 없었다는 사실을 마스킹.
- 같은 로그의 `is_player_ready`(= player != nil)도 재생 가능 증거가 아니며, `item_status`가 "unknown"이어도 status는 "ok"가 됩니다. → `project_photo_video_restored=ok`를 단독으로 통과 증거로 읽으면 false confidence.
- 완화되어 있는 점: analyzer가 이 이벤트를 종결로 인정하지 않고 `nle_multisource_player_ready`의 `item_status ready set`을 별도 요구(player_ready() 라인 357–365가 `player != nil`을 명시적으로 불충분 처리)하므로, gate 자체는 이 함정에 빠지지 않습니다. 위험은 "사람이 restored=ok 줄만 보고 성공으로 판단"하는 경우입니다.
- 부수 관찰: mixed 프로젝트(photo + file clip)에서 file clip은 photo attach 대상이 아니지만 `projectVideoClipCount`에는 포함 → attachedClipCount < projectVideoClipCount → "partial_runtime_attach"로 오탐. file clip은 composition builder의 `resolvedFileBackedRuntimeURL`로 정상 해결될 수 있어, 이 status는 재생 진실과 어긋날 수 있음(false alarm 방향).

3) waveform preservation이 stale waveform을 너무 오래 보여주거나 실제 로드 실패를 숨길 수 있는가
- 예, 두 방향 모두 잔여 위험 있음.
- `shouldPreserveProjectOpenWaveformSurfaceForMediaLoad`는 project-open trace가 살아있고(shellInteractive+firstPainted+!openComplete) 기존 surface(peaks/cache/speech ranges)가 있으면 이전 waveform을 유지합니다.
- Stale too long / 실패 은폐: 유지된 surface가 실제 새 peaks로 교체되었음을 증명하는 별도 이벤트가 없습니다. `project_open_waveform_surface_preserved`(prior_* count 기록)는 있으나, 이후 deferred load가 성공해 교체됐는지, 실패/취소로 이전 surface가 남았는지 구분하는 후속 로그가 없습니다. deferred start가 실패/취소되면 waveformPeaks는 이전(다른 프로젝트) 값 그대로 남고 `waveformLoadState`만 .loading으로 남아, 잘못된 waveform을 계속 노출하면서 실패를 마스킹할 수 있습니다. 명시적 preservation TTL도 없습니다(비교: `projectOpenTimingPendingTraceTTL=3s`는 존재).
- 중요한 완화(그리고 Q4에 직결): 이 preservation은 "직전 surface가 존재"할 때만 발동합니다. **콜드 부팅 후 첫 album 프로젝트 open**에서는 waveformPeaks가 비어 있어 preservation 경로가 **작동하지 않습니다**. 따라서 fresh 연결-iPad 단일 reopen 증거에서는 이 stale 위험이 노출되지 않으며, 반대로 콜드 open 로그에 `project_open_waveform_surface_preserved`(prior_waveform_peak_count>0)가 찍혔다면 그 자체가 이상 신호입니다.

4) 핫픽스를 증명/반증할 fresh 연결-iPad 로그 필드 (모두 동일한 `project_open_trace_id` 공유가 전제)
- 증명(PASS) 체인 필수 이벤트 + 필드:
  - `project_loaded` status=ok, `project_open_trace_id` 존재
  - `project_photo_video_restore_requested` status=requested, has_identifier=true, 동일 trace
  - `project_photo_video_loaded`(= prepareLoadedMediaPlayerIfNeeded 방출; metadataRequestID 일치 시에만)
  - `project_photo_video_restored` status=ok AND `nle_runtime_attached_clip_count == nle_video_clip_count`(>0), 그리고 `attached_unidentified_photo_clips`, `unidentified_photo_clip_source_identity_count`, `unidentified_photo_clip_id_root_count`(Q1 판별용)
  - `nle_photo_library_runtime_asset_attached`(alias runtime_attached_or_reattached) attached_clip_count, attached_clip_ids
  - `nle_multisource_composition_rebuild_completed` status=ok, composition_video_track_count>0, composition_video_segment_count>0, is_player_ready=true, item_status
  - `nle_multisource_player_ready` **player_ready=true AND item_status=ready_to_play**, time_control_status, reason_for_waiting, ready_probe_attempt (이게 실제 종결 증거)
- 반증(FAIL/부족) 신호:
  - restored status ∈ {failed_runtime_attach, partial_runtime_attach} 또는 attached<video count
  - `nle_multisource_player_ready` status ∈ {not_ready, timeout} 또는 item_status ∈ {unknown, failed} (없으면 아예 missing → player_not_ready)
  - `project_photo_video_restore_failed`(reason: not_authorized/asset_not_found/av_asset_unavailable), `nle_..._reattachment_recovery_needed`, `composition_rebuild_failed`, `composition_rebuild_skipped status=missing_runtime_asset`
  - `photo_library_access_checked` status_resolved ∈ {denied, restricted, notDetermined}
  - trace 관련: `project_open_trace_id` 누락 또는 스텝 간 불일치(analyzer: missing_per_reopen_project_open_trace_id / mixed_project_open_trace_ids)
- 보조(Q1/Q3 진단):
  - Q1: `attached_clip_ids`가 의도한 clip만 포함하는지, id_root/source_identity count가 1인지
  - Q3: 콜드 open이면 `project_open_waveform_surface_preserved`가 **없어야** 정상; `nle_multisource_waveform_reload_requested`에서 새 asset peak_count>0, range_count, cache_hit=false 확인

5) 권장 소규모 후속 테스트 / 로그 가드 (구현은 덱스 판단)
- (Q2) `project_photo_video_restored`의 "ok"가 재생 성공으로 오독되지 않도록: (a) status를 "runtime_attached"처럼 재생 미확정임을 드러내는 값으로 분리하거나 최소한 `nle_video_clip_count==0` 케이스를 "ok"와 구분("no_nle_clips")하고, (b) analyzer 문서/주석에 "restored는 종결 아님"을 명시 유지. analyzer 쪽은 이미 player_ready 별도 요구로 안전하므로 코드 변경보다 방출 status 라벨 개선이 저비용.
- (Q1) fan-out 관측성 보강: attach된 clip뿐 아니라 **skip된 clip + 사유 + 각 clip의 resolved source identity/kind**를 로그에 남겨, 하나의 Photos asset이 서로 다른 source에 붙는지를 로그만으로 판별 가능하게. 추가로 attach 후 "attached clip의 source root != 로드된 asset의 root"인 경우를 별도 failure class로 잡는 analyzer 규칙.
- (Q1) focused unit test: 「photo 1소스 + file 1소스, 각각 cut 분할」 mixed 프로젝트에서 `attachNLEPhotoLibraryRuntimeAsset`가 file clip에 photo asset을 붙이지 않고, `projectLevelPhotoRuntime*ForDirectRestore`가 빈 set을 반환함을 assert. 또한 실제 foreign ph:// identifier clip이 `canAttachProjectLocalPhotoIdentifierClip`에서 거부됨을 assert.
- (Q3) waveform preservation 관측성: 유지된 surface가 실제 새 peaks로 교체될 때 `project_open_waveform_surface_superseded`, load 실패/취소로 유지 포기 시 별도 이벤트를 방출하고, `projectOpenTimingPendingTraceTTL`처럼 preservation에 max TTL을 두어 stale 지속시간을 bound. 콜드 open 로그에 preserved 이벤트가 없음을 확인하는 analyzer/테스트 보조.
- (analyzer) test_analyze_photos_project_reopen_log.py에 「restored=ok 이지만 `nle_multisource_player_ready` item_status=unknown/timeout」 픽스처를 추가해 반드시 `player_not_ready_after_composition_rebuild`로 분류됨을 회귀 고정(현재 player_ready() 로직상 그렇게 될 것으로 읽히나 명시 테스트 권장).

defer:
- 실제 연결-iPad 로그 수집/분석(run_photos_project_reopen_log_gate.sh 실행)은 read-only 범위 밖 → 덱스가 fresh reopen 세션에서 수행. 현재 최신 gate 결과는 `blocked_no_current_reopen_attempt`(behavior proof 부재)로 남아 있음.
- Q1 잔여 경계(단일-root collapse mixed case)의 실제 발생 가능성 판정은 실제 저장 프로젝트 포맷(clip.id 생성 규칙, file clip이 unidentifiedVideoClip으로 분류되는 실데이터)을 봐야 확정 가능 → 코드 수정 없이는 이론적 위험으로만 보고.
- 모든 로그 status 라벨/분리 변경은 사용자-facing 문구 아님(자동화 로그)이라 English 유지 제약과 무관하나, 방출 라벨 변경은 analyzer alias/gate와 동반 수정 필요 → 덱스가 배치로 처리.

덱스 확인 포인트:
1. Q2가 핵심: `project_photo_video_restored=ok`(특히 `nle_video_clip_count==0` 강제 ok)를 사람이 통과 증거로 오독하지 않도록 라벨 분리 or 문서화 채택 여부.
2. Q1 fan-out에 skip/사유/source-identity 로그를 추가할지(오부착 판별 관측성) — 채택 시 analyzer에 cross-check failure class 동반.
3. Q3 waveform preservation에 superseded/abandon 이벤트 + TTL 추가 여부. 콜드 open 증거에는 preserved 이벤트가 없어야 정상이라는 판정 기준 확정.
4. Q4 필드 목록을 다음 fresh 연결-iPad reopen 캡처의 PASS/FAIL 판정표로 그대로 사용할지.
5. 본 리뷰는 read-only, 파일 미수정, dirty worktree 없음(작업 시작 시 clean), main push 없음.
