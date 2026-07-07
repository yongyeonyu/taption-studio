DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed follow-up session)
RUN_ID=20260707T004500Z-cpd
TIMESTAMP=2026-07-07T00:45:00Z

역할: 크피디 (KPD) — 대표님 "나머지 진행" 지시로 Photos reopen 후속 2건 구현
범위: 저장 파일 self-heal + reopen 분석기 fallback/skip 게이트

결론:
- 두 후속 슬라이스를 구현/검증 완료했다. owner가 실기기에서 앨범 프로젝트
  reopen 정상 동작을 직접 확인했다("이제 된다", 2026-07-07).
- 별개로, main에 pre-existing 테스트 실패 1건을 발견해 플래그했다(하단).

구현 1 — 영속 self-heal (`ContentViewModel+NLEMulticlip.swift`):
- `attachNLEPhotoLibraryRuntimeAsset`가 프로젝트 레벨 identity로 부착한
  클립(요청 식별자와 비매칭이던 클립)의 sourceURL을 실제 복원된
  `ph://<working identifier>`로 재기록: `healNLEPhotoClipSourceIdentifiers`
  + `replacingClipSourceURL`. 직접 복원/재부착 폴백 두 경로 모두 통과.
- `refreshNLETimelineUnsavedChanges()` 호출로 autosave/다음 save가 치유된
  식별자를 round-trip → stale id가 더 이상 저장 파일에 영구 잔존하지 않음.
- 관찰 필드: `nle_photo_clip_source_identifier_healed` 이벤트,
  attach 이벤트의 `healed_source_identifier_clip_count`.
- 매칭 식별자 클립은 재기록하지 않는다(변경 최소화).

구현 2 — 분석기 게이트 (`ios/Scripts/analyze_photos_project_reopen_log.py`):
- `recovered_project_level_fallback`를 성공 status 집합에 추가(체인 step +
  실패 분류 제외).
- 이른 `composition_rebuild_skipped(missing_runtime_asset)`는 같은 체인에서
  이후 성공 rebuild(line 순서 비교)가 있으면 실패로 분류하지 않음 — 복원
  플로우는 구조상 항상 이른 skip을 남기므로, 기존 로직으로는 성공 reopen도
  영구 false-fail이었다.
- 신규 테스트 `test_recovered_project_level_fallback_chain_passes` 포함
  19/19 통과. 기존 red 케이스(`test_composition_missing_runtime_asset_...`)는
  rebuild 부재 시 여전히 red 유지.

검증:
- python: `test_analyze_photos_project_reopen_log` 19/19 OK.
- Swift 포커스 테스트 9/9 통과 (stale 복원 + healed sourceURL 단언,
  2차 패밀리 defer 가드, 재부착 폴백 + heal 단언, nested-cut stale,
  mixed restore/defer, missing-asset honesty, duplicate-clip, unrelated-file
  fanout). xcresult passed 9 / failed 1 — 실패 1건은 아래 pre-existing 건.

플래그 — pre-existing main 테스트 실패 (내 수정과 무관, 첫 단계부터 실패):
- `localProjectSaveReopenRestoresEditedNLETimelineAndRebuildsComposition`
  (ContentViewModelTests+NLERuntimeRestore.swift ~1442): `c4d8960ce`
  (2026-07-06)부터 파일명 `roundtrip-first.mov`가 생성하는 clip id
  (`clip_0_roundtrip_first`)와 기대 id(`clip_0_first`)가 어긋난다.
  stableClipID는 `dab73a200` 이후 불변이므로 (a) 테스트가 처음부터 깨진
  채 커밋됐거나 (b) MediaDraft displayName/sourceURL 해석 회귀다. clip id는
  .aissproj에 영속되므로 기대값만 고치기 전에 id 안정성 회귀 여부 판정
  필요. owner chip(task_17cbef8c)으로도 발행했다.

문서: complete_action_item.md의 photos reopen 항목 "남은 게이트"를 처리
현황으로 갱신(실기기는 owner 확인, self-heal/분석기 완료, formal log gate는
선택).
