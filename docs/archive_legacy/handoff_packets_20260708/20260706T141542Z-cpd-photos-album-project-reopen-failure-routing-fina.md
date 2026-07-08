DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T141542Z-cpd
TIMESTAMP=2026-07-06T14:19:12Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T141542Z-cpd.json

I have enough to produce the review. This is read-only; I'll return the handoff to stdout only (no file writes, dirty worktree preserved).

---

DEX_REVIEW_READY
역할: 크피디
범위: Photos album project reopen failure-routing final review

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md` (P0 `photos-album-project-reopen-video-restore-regression`, live item #6)
- `ios/Taption/UI/Release/ContentViewModel+ProjectImports.swift` (`loadAISSProject`, `restorePhotoLibraryVideoForProjectLoad`, `attachPhotoLibraryProjectVideo`, `shouldRestorePhotoLibraryVideoDirectlyForProjectLoad`, `openRecentProject`)
- `ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift` (`reattachNLEPhotoLibraryRuntimeAssets`, `photoLibraryReattachFailureReason`, `routePhotoLibraryReattachFailureIfNeeded`, `attachNLEPhotoLibraryRuntimeAsset`, `scheduleNLEMultisourcePlayerRebuild`)
- `ios/Taption/UI/Release/ContentViewModel+PhotoLibraryAccess.swift` (access algorithm + recovery presenters)
- `ios/Taption/Core/Release/Media/PhotoLibraryVideoPlaybackPipeline.swift` (`ensureReadAccess`, error taxonomy)
- `ios/Taption/UI/Release/ContentViewModel+ImportBatch.swift` (entry-point funnel)

결론:
직접 project restore의 recovery routing 공백은 실재하며, **한 곳(`restorePhotoLibraryVideoForProjectLoad`의 catch, ProjectImports.swift:405-417)**에만 집중된 최소 수정이 맞습니다. 단, 새 routing block을 쓰지 말고 NLE 경로가 이미 가진 `routePhotoLibraryReattachFailureIfNeeded` + `photoLibraryReattachFailureReason(for:)`를 **재사용**하는 형태여야 recovery boundary가 두 벌로 갈라지지 않습니다. 현재 boundary(denied→Settings, limited-missing→picker, authorized-missing/av_unavailable→terminal status)는 서로 섞이지 않게 gate되어 있으므로, 재사용을 강제하면 그 분리가 그대로 보존됩니다. 다만 connected-iPad proof는 네 진입점을 구분할 log field가 없어 지금 상태로는 성공/실패 chain을 진입점별로 증명할 수 없습니다.

findings:
1. **(Q1 — minimal fix 위치·형태) 채택 권고.** direct restore catch(ProjectImports.swift:405-417)는 모든 실패 종류를 `statusMessage = photoVideoOpenFailed(...)` + `project_photo_video_restore_failed(reason=error.localizedDescription)`로 삼켜버리고 recovery router를 전혀 호출하지 않습니다. NLE 경로(NLEMulticlip.swift:2201-2215)만 `not_authorized→denied prompt`, `asset_not_found+.limited→limited picker`를 라우팅합니다. 그래서 direct single-clip album 프로젝트 reopen 실패가 "열렸는데 영상 없음"으로 남습니다. 올바른 최소 수정 = catch에서 `Self.photoLibraryReattachFailureReason(for: error)`로 canonical reason 1개를 만들고 `routePhotoLibraryReattachFailureIfNeeded(failureReasons: [reason], reattachedCount: 0, context: "project_photo_video_restore")`를 호출. 신규 UI/신규 routing 로직 금지(scope 유지).

2. **(Q2 — boundary 混線 여부) 현재는 분리 OK, 재사용 시 유지.** 세 recovery가 각기 다른 조건에 gate됨: denied/restricted→`.notAuthorized`→`presentPhotoLibraryAccessDeniedPrompt`; limited+asset_not_found→`presentPhotoLimitedLibraryPickerForMissingAssets`(라우터 line 2212 + presenter line 90에서 `.limited` 이중 gate); authorized(full)+asset_not_found→picker 안 뜸(gate가 `.limited` 요구, 올바름); av_asset_unavailable→settings·picker 어느 쪽도 안 감(permission/selection 문제가 아니라 format/iCloud-download 문제이므로 올바름). 라우터 precedence는 not_authorized > asset_not_found(early return)로 합리적. **혼선 위험 지점 두 개**: (a) direct-path 수정을 별도 block으로 작성하면 authorized-missing 또는 av_asset_unavailable을 실수로 limited picker/settings로 흘릴 여지가 생김 → finding 1의 "라우터 재사용"이 이걸 원천 차단. (b) `.notAuthorized`는 pipeline `ensureReadAccess`에서 denied/restricted와 "notDetermined 요청 실패" 양쪽에서 나옴 — 의미상 둘 다 "권한 없음"이라 boundary 混線은 아님.

3. **(Q1 보강 — permission ordering) 경계는 아니나 hypothesis #1 관련 냄새.** direct path는 `ensurePhotoLibraryReadAccess(context:"project_open")`를 fire-and-forget Task(ProjectImports.swift:268-270)로 던지고, restore Task(:336-342→:392)와 경쟁합니다. 둘 다 `requestAuthorization`을 호출할 수 있음. pipeline `ensureReadAccess`가 notDetermined를 자체 처리해 치명적이진 않지만, proof에서 "어느 요청이 실제 resolve됐는지" 안 보이면 hypothesis #1(권한 완료 전에 restore 실행) 판별이 불가.

4. **(Q3 — 진입점 구분 log field 부재) 현재 불충분.** project-file-open(ImportBatch.swift:18)과 recent-project(openRecentProject→loadAISSProject, :596)가 **동일 loader로 funnel** → `project_loaded`/`project_photo_video_restore_requested` 이벤트가 동일하고 진입점 tag가 없음. autosave는 subtitle-backup overlay(별도 video-restore 아님), direct picker는 media session(`recordRecentMediaSessionIfPossible`, project reopen 아님). proof·reason chain에 필요한 필드:
   - `entry_point`(=`project_file_open`/`recent_project`/`autosave_restore`/`direct_photo_picker`) — `project_loaded`와 `project_photo_video_restore_requested`에 부착.
   - `project_photo_video_restore_failed`에 **canonical `reason` token**(NLE 경로처럼 `not_authorized`/`asset_not_found`/`av_asset_unavailable`/`photokit_error`) + `reason_detail`(기존 localizedDescription). 지금은 영어 문장만 찍혀 token chain이 끊김.
   - `photo_access_status` — direct restore requested/failed 이벤트에 추가(NLE reattachment는 이미 logging, direct는 없음).
   - `recovery_route`(`settings_prompt`/`limited_picker`/`none`) — 실패가 surface됐음을 증명(swallow 여부).
   - `clip_scope`(`direct_single`/`nle_multiclip`) — reason은 공유하나 lane이 다름.
   - correlation id — `project_photo_video_restored`엔 `waveform_request_id`가 있으니 requested/failed에도 같은 restore id를 노출해 chain을 묶기.
   성공 chain은 ACTION_ITEMS §Required behavior 3 그대로 유지, 실패 chain은 각 hop에 canonical reason + photo_access_status + recovery_route 동반.

5. **(Q4 — 보조1/보조2 밖에서 root Dex가 만져야 할 파일)**
   - 보조1(project mapping/ph:// continuity): `LocalAISSProjectStore.swift`, `AISSProjectFieldMapping.swift` (+ source-test map) — read-only continuity.
   - 보조2(permission·limited recovery test matrix): 테스트 + `ContentViewModel+PhotoLibraryAccess.swift` 검토.
   - **root Dex 전담 seam**:
     - `ContentViewModel+ProjectImports.swift` — 실제 최소 fix(catch→router 재사용 + canonical reason + finding 4 log field). **핵심 편집, Dex 직접.**
     - `ContentViewModel+NLEMulticlip.swift` — entry_point/photo_access_status parity나 av_asset_unavailable 처리를 채택할 때만; router 자체는 이미 존재.
     - `ContentViewModel+PhotoLibraryAccess.swift` — `recovery_route` logging을 넣을 때만.
   - **save/load format 변경 불필요**(ph:// mapping은 이미 영속) → store format은 건드리지 말 것(보조1 read-only 영역 유지).
   - `AppUIStrings.swift` — av_asset_unavailable용 신규 user-visible 문구가 필요할 경우에만. 영어 유지 + owner/localization-gated이므로 자체 승인 금지, flag만.

defer:
- connected-iPad behavior proof(디바이스 전용; source/build/simulator만으로 close 불가 — ACTION_ITEMS Dex 확인 제약).
- 실제 focused test 작성(보조2 write scope).
- av_asset_unavailable에 별도 recovery UI/문구를 줄지 여부 = owner 제품 결정(현재 terminal status 유지도 정합).
- Jammini/Antigravity 라우팅·토큰 확인은 요청대로 미실행. root dirty(CPD manual-VAD docs)는 미접촉.

덱스 확인 포인트:
1. finding 1: direct-path fix를 **신규 block이 아니라 `routePhotoLibraryReattachFailureIfNeeded` 재사용**으로 강제할지 확정(boundary 分離 보존의 핵심).
2. finding 2(b)/3: `ensurePhotoLibraryReadAccess`를 restore 전에 await로 직렬화할지, 아니면 pipeline 내부 gate에 맡기고 proof log로만 순서를 증명할지 결정.
3. finding 4: `entry_point`/`photo_access_status`/`recovery_route`/`clip_scope` 필드 추가가 ProjectImports·NLEMulticlip·PhotoLibraryAccess 3파일에 걸치므로, 이 log 확장을 root Dex 단독 배치로 묶을지 보조2 test matrix와 동시 배치할지 판정.
4. av_asset_unavailable 신규 영어 문구 필요 여부(AppUIStrings) = owner 승인 대상, 자체 진행 금지.
