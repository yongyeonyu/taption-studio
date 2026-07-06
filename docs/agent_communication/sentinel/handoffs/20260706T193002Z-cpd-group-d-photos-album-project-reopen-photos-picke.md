DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T193002Z-cpd
TIMESTAMP=2026-07-06T19:35:39Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T193002Z-cpd.json

I have enough evidence to write the bounded review. Let me note the key numbers I'll cite are drawn directly from the freshest reopen analysis (`20260707-043120…analysis.json`) and the current source at HEAD `bb35cd352`.

DEX_REVIEW_READY
역할: 크피디
범위: Group D Photos album project reopen + Photos picker stutter root-cause review (read-only, origin/main bb35cd352)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift (loadAISSProject / restorePhotoLibraryVideoForProjectLoad / shouldRestorePhotoLibraryVideoDirectlyForProjectLoad / attachPhotoLibraryProjectVideo)
- ContentViewModel+PhotoLibraryAccess.swift, ContentViewModel+MediaOpen.swift, ContentViewModel+NLEMulticlip.swift (reattachNLEPhotoLibraryRuntimeAssets / attachNLEPhotoLibraryRuntimeAsset / scheduleNLEMultisourcePlayerRebuild / routePhotoLibraryReattachFailureIfNeeded), ContentViewModel+Waveform.swift
- ios/Taption/Core/Release/Media/PhotoLibraryVideoPlaybackPipeline.swift
- Refresh clock owners: PlaybackRefreshClock.swift, TimelinePlaybackRenderClockPublishPolicy.swift, TimelineRenderPerformanceTuning.swift
- ios/Scripts/analyze_photos_project_reopen_log.py, analyze_project_open_timing.py
- Logs: ios/Reports/Automation/20260707-043120-photos-project-reopen-current-dex-check…analysis.json + …latest.jsonl, 20260707-004501-album-project-picker-stutter…latest.jsonl
- docs/planning_queue/ACTION_ITEMS.md (Group D: photos-album-project-reopen-video-restore-regression)

결론:
증상 1(영상 안 불러옴)은 현재 로그에서 **재현·확인**됩니다. 원인은 "권한"이 아니라, 프로젝트에 저장된 **per-clip `ph://` 식별자가 현재 Photos 라이브러리에서 하나도 resolve되지 않음**(granted 상태에서 62/62 `asset_not_found`)입니다. 다만 "식별자 매핑 손상" vs "원본 영상이 실제로 라이브러리에 없음(삭제/다른 라이브러리)"은 **현재 로그만으로는 구분 불가**이며, 이 경계를 넘기지 않는 것이 핵심입니다. 증상 2(picker 뜨고 닫힘 버벅임)는 **display-link cap이 원인이라는 증거가 없습니다**(같은 세션 playback에서 display_fps=120 관측). 소스의 30/24Hz 상한은 playback/timeline publish 경로 한정이며, modal picker 전환에는 적용되지 않습니다. picker 전환 구간을 계측한 필드 자체가 없어 root-cause를 attribute할 수 없는 상태입니다.

findings:

**1) Current evidence chain (증상 1, 최신 로그 20260707-043120)**
- `project_loaded status=ok` (trace_id: **null**)
- `project_photo_video_restore_deferred_to_nle` → 즉 **direct restore 경로를 타지 않고 NLE reattach로 우회**됨
- `nle_photo_library_runtime_reattachment_completed`: `requested_clip_count=62`, `reattached_clip_count=0`, `failed_clip_count=62`, `failure_reasons=asset_not_found`×62, `photo_access_status=granted`, `reason=project_metadata`
- `nle_photo_library_runtime_reattachment_recovery_needed` (status=missing_photo_asset)
- `nle_multisource_composition_rebuild_skipped status=missing_runtime_asset`
- `nle_multisource_player_ready`(ready_to_play) **없음** → analyzer status=failed
- 같은 세션에서 **direct picker는 성공**(`photo_video_loaded`, control_passed_not_reopen_closure) → PhotoKit 파이프라인/권한 자체는 정상 동작.
- 해석: 62-way split(단일 원본 다분할) 프로젝트가 `shouldRestorePhotoLibraryVideoDirectlyForProjectLoad`에서 false로 판정되어 NLE deferred로 빠졌고, reattach가 각 clip의 `ph://` 식별자를 개별 load하다 전부 `asset_not_found`.

**2) Likely remaining root causes (false-confidence 배제)**
- RC-1 (가장 유력): 저장된 per-clip `ph://` localIdentifier가 현재 라이브러리에서 `PHAsset.fetchAssets(withLocalIdentifiers:)`로 resolve되지 않음. 하위 두 갈래를 **로그만으로 구분 못 함**:
  - RC-1a: 식별자 직렬화/정규화 불일치 (save↔load, percent-encoding, `precomposedStringWithCanonicalMapping`, `candidateLocalIdentifiers` 후보 형식 누락). `PhotoLibraryVideoPlaybackPipeline.firstAvailableAsset`가 어떤 후보를 시도했는지/몇 개가 fetch됐는지 로그가 없음.
  - RC-1b: 원본 영상이 실제로 이 기기 라이브러리에 없음(삭제됨/다른 기기·라이브러리에서 만든 프로젝트). granted+asset_not_found는 이 케이스와도 완전히 부합.
- RC-2 (라우팅): 단일 원본 다분할인데 direct restore가 아니라 NLE deferred로 감. `shouldRestorePhotoLibraryVideoDirectlyForProjectLoad`가 project-level 식별자와 per-clip 식별자 allSatisfy 매칭에 실패하면(정규화 차이 또는 mapped.photoLibraryVideoIdentifier=nil) deferred. RC-1을 고쳐도 62개 동일 식별자를 62회 중복 load하는 비효율은 남음.
- RC-3 (권한 타이밍): 현재 소스는 project_open 시 `ensurePhotoLibraryReadAccess`를 **별도 Task로 fire-and-forget** 후 곧바로 restore/reattach를 진행. notDetermined 최초 개봉 시엔 권한 확정 전에 reattach가 돌 수 있음. 단 이번 로그는 이미 granted라 이번 실패의 직접 원인은 아님(향후 최초 개봉 회귀 후보로만 보존).
- 회복 UX 경계: `routePhotoLibraryReattachFailureIfNeeded`는 `asset_not_found`를 **status==.limited일 때만** limited-picker로 라우팅. **granted + 전 clip asset_not_found**는 statusMessage + recovery_needed 로그만 남고 사용자에겐 "영상 없는 상태로 열림"으로 보임. (UX 결정이므로 Dex/대표님 판단 영역)

**3) Reopen failure vs direct picker append cascade vs display-link cap 구분 필드**
- (a) project reopen failure: `project_photo_video_restore_deferred_to_nle`; `nle_photo_library_runtime_reattachment_completed`의 `status∈{failed,partial}` + `failure_reasons=asset_not_found` + `reattached_clip_count=0` + `photo_access_status` + `reason=project_metadata`; `project_photo_video_restored` 부재 또는 `status∈{failed_runtime_attach,partial_runtime_attach}`; `nle_multisource_composition_rebuild_skipped status=missing_runtime_asset`; **동일 trace의 `nle_multisource_player_ready item_status=ready_to_play` 부재**; `project_open_trace_id` 유무.
- (b) direct picker append cascade (프로젝트 reopen이 아님): `photo_video_open_requested source∈{photo_library,photo_library_batch}` → `photo_video_loaded`/`photo_video_batch_loaded`(+`loaded_count`/`failed_count`) → `nle_multiclip_timeline_updated mode∈{replace_batch,append} source=photo_library_batch`. 이 계열은 `project_open_trace_id`와 `project_photo_video_*`가 **전부 없음** → analyzer가 `direct_photos_picker_control_only`/`control_passed_not_reopen_closure`로 분류. (증상 1 종결 증거로 쓰면 안 됨)
- (c) display-link cap: `video_playback_diagnostic`의 `display_fps`/`observer_fps`/`source_fps`/`time_control_status`; publish 상한은 `swiftui_playback_publish_budget`, `timeline_playback_tick_coalescing_budget`, `timeline_render_packet_sample`, `playback_performance_sample`. cap이면 `display_fps`가 30(또는 render-clock 30, high-zoom 24) 근방으로 보임. **이번 stutter 로그는 display_fps=120 → cap 아님.** 소스 근거: `TimelineRenderPerformanceTuning.postSTTPlaybackRenderClockDisplayFPS=30`(post-STT 창에서만 throttle), `TimelinePlaybackRenderClockPublishPolicy.maximumHighZoomPublishRate=24`, `maximumPixelCoalescedTimeDelta=1/30` — 모두 **playback/timeline publish 한정**이고 modal picker 전환과 무관.

**4) Next minimal Dex patch recommendation (진단 우선, 무행동변경)**
- P0-diagnostic(증상 1): reattach/restore 실패 경로에 **식별자 resolution 진단 필드** 추가 — 저장 원본 식별자, `candidateLocalIdentifiers` 시도 후보 수, 각 후보의 `PHAsset.fetchAssets` 매치 count, 현재 access(limited/full)를 남겨 RC-1a(정규화 불일치) vs RC-1b(실제 asset 부재)를 다음 iPad reopen 1회로 분리. 동시에 direct-restore로 갔어야 할지(`shouldRestorePhotoLibraryVideoDirectlyForProjectLoad` 판정 사유)도 로그. 이건 hypothesis-driven-debugging 규율(재현→3가설→최소 구분실험)에 맞는 최소 패치.
- P1(라우팅, RC-2): 확인 후에만 — 단일 원본 다분할에서 project-level 식별자 resolve 성공 시 **1회 load → 전 clip fan-out attach**(현 `attachNLEPhotoLibraryRuntimeAsset`의 unidentified fan-out 재사용)로 direct restore를 태워 62회 중복 load 제거. 단, 매핑 진단 결과가 나온 뒤 판단.
- P1(회복 UX): granted + 전 clip asset_not_found일 때 소극적 statusMessage 대신 명시적 "re-pick source video" 회복 경로 검토. **대표님/Dex 결정 영역**(visible UX)이라 KPD가 구현 제안하지 않음.
- 증상 2: picker present/dismiss 구간에 **lifecycle+frame-timing 계측 신설**(present 요청/sheet appeared/dismiss started/dismissed 타임스탬프 + 그 창의 display_fps + 동시 실행 load task 수). 현재 attribute 가능한 필드가 전무하므로, 계측 없이 원인 단정 금지.

defer:
- RC-1a vs RC-1b 최종 판정: 진단 필드 추가 후 **원본 영상이 현재 full 라이브러리에 존재함이 보장된 동일 기기·동일 자산** 프로젝트로 1회 iPad reopen 필요. (현 로그로는 불가)
- 증상 2 root-cause: picker 전환 계측 로그 확보 전까지 보류. main-thread contention(연속 PhotoKit load / whisper prewarm / composition rebuild) 후보는 미검증 가설.
- 최초 개봉(notDetermined) 권한 타이밍(RC-3) 회귀 검증: 이번 granted 로그 범위 밖.
- 모든 판정은 **launch-scoped 로그**라 per-reopen `project_open_trace_id`가 없어 hardened gate를 만족 못 함(analyzer가 `missing_per_reopen_project_open_trace_id`/`project_open_trace_id_missing` 플래그). 이번 reopen이 deferred-to-NLE 경로여서 trace가 stamp되지 않은 것인지, 별도 계측 gap인지도 미분리.

덱스 확인 포인트:
1. analyzer의 `ph_identifier_mapping_missing`는 "restore_requested 부재 & project_loaded 존재"만으로 발화 → **deferred-to-NLE 정상 라우팅을 매핑손상으로 오분류**하는 false-positive 소지. 증상 1 판정 시 이 라벨을 근거로 "매핑 버그 확정"하지 말 것.
2. 이번 실패의 1차 사실은 **granted access에서 62/62 `asset_not_found`** — 권한 문제가 아님. 권한 UI 강화로는 안 닫힘.
3. direct picker 성공(control_passed)은 **증상 1 종결 증거가 아님**(analyzer proof_boundary도 false).
4. 증상 2를 "30Hz/display-link cap"으로 보고하지 말 것: 같은 세션 display_fps=120. 소스의 30/24 상한은 playback/high-zoom publish 전용.
5. 위 P0 진단 패치는 read-only 범위 밖(파일 수정) — Dex가 직접 적용/검증. KPD는 파일 수정하지 않았고 dirty worktree 보존, app-visible 문구는 English 유지 권고.
