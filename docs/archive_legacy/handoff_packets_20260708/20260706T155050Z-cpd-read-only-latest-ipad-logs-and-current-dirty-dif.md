DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T155050Z-cpd
TIMESTAMP=2026-07-06T15:57:18Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T155050Z-cpd.json

역할: 크피디
범위: read-only latest iPad logs and current dirty diff (읽기 전용, 편집/커밋 없음)

읽은 파일:
- AGENTS.md, docs/agent_communication/cooperation.md
- ios/Reports/Automation/20260707-004501-album-project-picker-stutter-latest-latest.jsonl (grep 타겟 조회)
- ios/Reports/Automation/...-input.jsonl (동일)
- ContentViewModel+ProjectImports.swift (255–482), ContentViewModel+NLEMulticlip.swift (2080–2216)
- TimelineViewportCanvas.swift (150–225, 875–975), PlaybackRefreshClock.swift, TimelineRenderClock.swift, ContentView.swift (199–361)

결론:
1) Photos 프로젝트 로드 실패는 "복원이 deferred→NLE runtime reattachment으로 넘어간 뒤, 8개 클립 전부 `asset_not_found`로 실패하는데 접근권한이 `granted`라서 복구 UI가 하나도 안 뜨는 silent failure"가 정확한 원인 사슬입니다. 게다가 그 실패를 가리는 false-OK 로그가 하나 더 찍힙니다.
2) 버벅임의 hot path 1순위는 picker dismiss 시점에 앨범 영상이 timeline에 **append**되며 터지는 메인액터 rebuild 캐스케이드(waveform 92k peaks + frame-x 캐시 rebuild ×surface + subtitle static surface rebuild)입니다. frame-x 캐시 rebuild 폭주(16회/1.5s)는 주로 zoom에서 관측되어 별개 원인일 수 있으니 분리 필요.

findings:

[F1] Photos 프로젝트 복원 — silent failure (확정)
- 이벤트 사슬 (session 896E2D5F, BMW iX3.aissproj):
  `recent_project_opened` → `nle_multiclip_timeline_updated` → `project_photo_video_restore_deferred_to_nle`(clip_count 8, status deferred) → `photo_library_access_checked`(status_resolved **granted**) → `nle_photo_library_runtime_reattachment_completed` **2번**:
  - line 1535: requested 8 / reattached 0 / failed 0 / **status "ok"** / elapsed 0ms / reason project_metadata  ← 유령(취소된 task)
  - line 1536: requested 8 / reattached 0 / **failed 8 / failure_reasons `asset_not_found`×8** / **status "partial"** / elapsed 61ms / photo_access **granted**
- missing event: deferred 경로에는 `project_photo_video_restored`(성공)도 `project_photo_video_restore_failed`(실패)도 안 찍힘. 사용자에게 노출되는 실패 신호가 전무.
- 코드 근거:
  - `ContentViewModel+NLEMulticlip.swift:2201 routePhotoLibraryReattachFailureIfNeeded` — `asset_not_found` 복구는 `PHPhotoLibrary.authorizationStatus == .limited`일 때만 picker를 띄움. **granted(full)면 asset_not_found여도 아무 UI 없이 return** → 무증상 실패.
  - `:2178` 완료 로그가 `status = failedClipIDs.isEmpty ? "ok" : "partial"`. 취소되어 `Task.isCancelled` break로 0개 처리한 task도 failed가 비어 있어 **reattached 0인데 "ok"**로 기록(1535 라인의 정체).
  - `:2091 scheduleNLEPhotoLibraryRuntimeReattachmentIfNeeded`가 직전 task를 cancel하고 새로 시작 → project_metadata + autosave_restore 경로가 각각 schedule하면 첫 task가 취소되어 false-OK를 남기는 double-schedule race.

[F2] picker/global-canvas 버벅임 — hot path 후보 (증거 순위)
- (A, 1순위) **dismiss 시점 append 캐스케이드**: line 1570 `photo_video_open_requested`(source photo_library) → 1571 `photo_video_loaded` 직후, 같은 초에 `nle_multiclip_timeline_updated`(mode **append**, start 57447→end 114894, timeline 2배) + `waveform_loaded`(peak 92007) + `timeline_frame_x_cache_rebuild`(×surface) + `subtitle_static_render_surface_rebuilt`(reason geometry)가 메인액터에서 연쇄. picker 닫히는 애니메이션과 정확히 겹침.
- (B, 2순위) **frame-x 캐시 O(totalFrames) rebuild가 surface별 3개 store로 독립 실행**(TimelineViewportCanvas.swift:165–201). contentWidth 시그니처 바뀔 때마다 57447(→append 후 114894) 프레임 배열 재구성. zoom 구간(14:15:33–35)에서 16회/1.5s ×3 surface = ~48 rebuild 관측. 단, 이 폭주는 picker가 아니라 zoom 제스처 구간이라 원인 분리 필요.
- (C, 3순위) **global-canvas overview scrub 미coalesce**: `timeline_drag_seek_performed` profile `global_canvas_overview`에서 `coalesced_preview_count`가 대부분 0이고 매 이동마다 exact_seek. picker와 별개지만 scope에 포함된 scrub 버벅임 후보.
- 구조 요인: `.photosPicker`가 `mainViewContent`(풀 에디터 트리)에 붙어 있음(ContentView.swift:328). present 중에도 뒤 에디터 body가 계속 평가됨 → clock/rebuild tick이 무거운 canvas를 sheet 위에서 재렌더.

Dex가 바로 적용할 최소 수정안 (파일/함수 단위, 미적용):
1. `ContentViewModel+NLEMulticlip.swift:2201 routePhotoLibraryReattachFailureIfNeeded` — `asset_not_found` 분기에서 `.limited` 제한 제거(또는 `.authorized` 분기 추가)해 full-access에서도 복구 UI/사용자 문구를 노출. deferred 경로가 reattached==0 && requested>0로 끝나면 사용자 노출 실패 상태를 emit.
2. `:2178` 완료 로그 status를 `reattachedClipIDs.count == targets.count`(또는 reattached>0) 기준으로 산정, 그 외는 partial/failed. 완료 로그 직전에 `if Task.isCancelled { return }` 추가해 유령 ok(0/0) 제거. project_metadata + autosave_restore double-schedule 정리(중복 schedule 억제 또는 dedupe).
3. 버벅임: (A) media-open 캐스케이드(waveform/composition/surface rebuild)를 picker dismiss 트랜잭션 이후로 defer. (B) `TimelineFrameXCoordinateCacheOwner.resolve`를 modal presented 중 또는 `!isPlaying` transient 변화 시 rebuild skip, 3 surface가 store 1개를 공유. (C) global-canvas overview scrub coalescing 강화.
   ※ 단, 앨범 버튼 선택이 replace가 아니라 append 되는 것이 의도인지부터 확인(무거운 rebuild의 근본 트리거).

defer (이번 범위 밖 / 판단 보류):
- `asset_not_found`의 근본 원인(삭제된 PHAsset 데이터 vs 저장 identifier 포맷 불일치) 판정 — 코드가 아니라 데이터/식별자 문제일 수 있어 KPD가 단정 불가.
- `git diff` 실제 델타 대조 — KPD 허용툴(Read/Grep/Glob)로는 diff를 못 봄. 현재 dirty worktree **소스 상태**만 검토함.
- append vs replace 동작 결정, replace 전환 여부(behavior 결정).

false confidence 위험:
- asset_not_found를 "복구 UI만 붙이면 해결"로 오해 금지. granted+asset_not_found는 **정말 자산이 삭제/미해상**인 경우일 수 있어 라우팅만 고쳐도 복원은 여전히 실패할 수 있음. 알려진 정상 자산으로 identifier 해상 여부(PHAsset fetch) 먼저 증명 필요.
- 수정된 clock 파일들(PlaybackRefreshClock/TimelineRenderClock)은 render spine이 default OFF(`TimelineRenderSpinePolicy.defaultIsEnabled=false`)라 이번 stutter 원인 아님. 최근 커밋들은 instrumentation 성격 → Dex가 `git diff --stat`로 확인.
- frame-x rebuild 폭주(16/1.5s)는 zoom 구간 증거이지 picker 구간 증거가 아님. picker 전체 버벅임을 frame-x 하나로 귀결 금지.
- 버벅임이 present-time(뒤 에디터 렌더) 인지 dismiss-time(append 캐스케이드) 인지 미분리 — 선택 없이 picker present만 했을 때의 hitch/frame-time 트레이스로 분리 필요.

꼭 남길 proof:
- latest.jsonl **line 1535+1536 페어**(ok 0/0/8 ↔ partial 0/8 asset_not_found, photo_access granted) = 복원 실패 확정 시그니처 + false-OG 로그.
- 실패 reattach의 `photo_access_status":"granted"` = `.limited` 전용 라우팅 공백의 직접 증거.
- **line 1570–1591** (photo_video_loaded → append(57447→114894) → waveform 92007 → frame_x_cache_rebuild → subtitle_static_render_surface_rebuilt) = dismiss-time 캐스케이드 증거.

덱스 확인 포인트:
- [F1 채택 여부] `.limited` 제한 제거 + false-OK 로그/Task.isCancelled 가드 + double-schedule 정리를 한 배치로 갈지.
- asset_not_found 근본원인 검증(PHAsset 해상 테스트)을 수정 전에 게이트로 둘지.
- [F2] append vs replace 의도 확정 후, dismiss-이후 defer + frame-x 캐시 공유/skip 중 어디까지 적용할지.
- `git diff` 델타로 clock 파일이 instrumentation-only인지 최종 확인(KPD는 diff 미열람).
