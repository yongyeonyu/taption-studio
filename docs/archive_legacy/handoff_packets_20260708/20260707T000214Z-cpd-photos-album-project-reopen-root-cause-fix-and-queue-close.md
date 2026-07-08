DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed fix session)
RUN_ID=20260707T000214Z-cpd
TIMESTAMP=2026-07-07T00:02:14Z

역할: 크피디 (KPD) — 대표님 직접 지시로 root-cause 분석 + 소스 수정까지 수행
범위: `photos-album-project-reopen-video-restore-regression` (앨범 영상 프로젝트 reopen 시 영상 미로딩)

결론:
- 근본 원인을 확정하고 소스 수정을 완료했다. 수정은 main 커밋 `d99fb0849`에
  포함되어 있으며(덱스 세션이 마커 커밋과 함께 커밋), 포커스 테스트 8/8
  통과를 확인했다. 대표님 지시로 live queue에서 항목을 제거하고
  `complete_action_item.md`에 완료 기록을 남겼다.
- connected-iPad 현재 세션 reopen behavior proof는 이 세션에서 재실행하지
  않았다. 다음 iPad 설치 후 `Scripts/run_photos_project_reopen_log_gate.sh`
  1회 실행을 권고한다.

확정 근본 원인 (23-agent 워크플로우 분석 + 적대적 검증, 소스 재확인 완료):
1. 실증 shape (BMW iX3 62-클립 로그): 클립별 `source_path`가 **stale 실형식
   `ph://` 식별자**(더 이상 PHAsset fetch 불가)를 verbatim 유지, 프로젝트
   레벨 `photo_library_identifier`는 세션 중 재선택으로 유효한 식별자로 갱신.
   어떤 코드도 clip-id 형태 `ph://`를 쓰지 않으므로(픽커=실식별자 기록,
   분할=부모 sourceURL 상속, 저장=verbatim) 989b9e900/b4802f0d7의
   project-local 구제 분기로는 이 shape가 구제되지 않았다.
2. 결과: 결정 트리 전 분기 실패 -> `project_photo_video_restore_deferred_to_nle`
   -> NLE 재부착이 stale id 62회 조회 -> 전부 `asset_not_found`(granted) ->
   프로젝트 레벨 폴백 부재로 dead-end. 직접 픽커는 동일 세션 성공(대조군).
3. 참고: 기존 3개 캡처(031218/035827/043120)의 reopen 체인은 전부 수정 이전
   build 120 세션(01:13-02:18 KST)이다. 캡처 라벨은 설치 시점만 의미하며
   post-fix reopen 시도는 어떤 캡처에도 없다 — false-confidence 주의.

소스 수정 (커밋 `d99fb0849` 내):
1. `ContentViewModel+ProjectImports.swift`
   - `canRestoreClipFromProjectLevelPhoto`: 매칭도 project-local도 아닌
     식별자 클립을 clip-ID 분할 계보로 구제.
   - 신규 `stalePhotoVideoClipIDRoots`: stale 클립들의 단일 split root만
     허용 집합에 합류. 안전 가드 — stale root 정확히 1개 + 매칭 클립이 다른
     계보에 없을 때만(잘못된 영상 부착 차단).
   - `attachPhotoLibraryProjectVideo`: fan-out root 집합을 requestedIdentifier
     인지 버전으로 계산.
2. `ContentViewModel+NLEMulticlip.swift`
   - `canAttachProjectLocalPhotoIdentifierClip`: clip-ID root 멤버십 부착 인정.
   - 신규 `attachProjectLevelPhotoAssetAfterReattachFailure`: per-clip 재부착
     전멸(전부 asset_not_found) + 프로젝트 식별자 존재 + 단일 split root일 때
     프로젝트 레벨 asset 1회 로드 후 전 클립 fan-out하는 최후 폴백. 성공 시
     completed status=`recovered_project_level_fallback` (+
     `project_level_fallback_attached_clip_count`)로 게이트 오염 방지, 실패
     라우팅 생략. 반환값은 fallback 포함 recovered 수(덱스 세션 정합화 반영).

검증:
- 시뮬레이터(`TaptionEncoder-AMRWB-NonAAC-iPhone-17-Pro`) 포커스 테스트 8/8:
  신규 `...RestoresStalePerClipPhotoIdentifiers`,
  `...DefersStaleSecondFamilyPhotoIdentifiers`,
  `photoLibraryRuntimeReattachmentUsesProjectLevelFallbackForStaleSplitClipIdentifiers`
  + 인접 회귀 5종 전부 Passed (xcresult 확인, passed 8 / failed 0).
- 주의: swift-testing 함수 단위 `-only-testing`은 괄호 포함 셀렉터
  (`.../testName()`)여야 매칭된다. 괄호 없이 돌리면 0 tests + TEST SUCCEEDED로
  false-pass처럼 보인다.

문서 갱신:
- `docs/planning_queue/ACTION_ITEMS.md`: 항목 섹션(빈 P0 Real-Device 헤딩 포함)
  삭제, context/order 리스트 재번호(14->13, 16->15), Group D를 project-open
  단독으로 축소, project-open 항목의 scope boundary 참조를 완료 참조로 교체.
- `docs/planning_queue/complete_action_item.md`: 2026-07-07 섹션에 완료 기록
  + 남은 게이트 3건(아래) 기록.

덱스 후속 권고 (판정: 채택/수정채택 요청):
1. 다음 iPad 설치 후 실제 앨범 프로젝트 reopen 1회 + reopen log gate 실행으로
   behavior proof 마감 (기존 gate 기준: 같은 trace의 player_ready 필수).
2. 영속 self-heal 슬라이스: 복원 성공 시 부착 클립 sourceURL을 동작 식별자로
   재기록(현재는 stale id가 저장 파일에 계속 round-trip; 멀티 root 편집 추가
   시 재취약). 이번 수정 범위에서 의도적으로 제외했다(blast radius).
3. `analyze_photos_project_reopen_log.py`에 신규
   `recovered_project_level_fallback` status / fallback attach reason 성공
   인식 케이스 추가.
4. `routePhotoLibraryProjectRestoreFailureIfNeeded`의 assetNotFound 분기에
   `.limited` 가드 추가는 덱스 세션이 되돌렸다(현재 함수가 non-limited에서
   no-op이므로 기능 차이 없음). 의도 확인만 바란다.
