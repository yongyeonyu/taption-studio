# 페이즈 착수 프롬프트 (구현 세션 붙여넣기용)

각 블록을 해당 phaseN 브랜치 worktree에서 연 신규 구현 세션에 붙여넣는다.
소스: `kpd_action_item.md`(페이즈별 구체 실행 방안 + 그룹 확정 스펙). 경로는
action-item 레인이 실코드에서 검증(2026-07-16). phase1은 이미 착수(별도 세션).

## 전 페이즈 공통 프로토콜 (각 프롬프트에 포함)
- 브랜치: 해당 `phaseN`에서 작업. **사전 생성분이라 착수 전 `git fetch` 후
  최신 origin/main으로 rebase**(선행 페이즈 머지 반영). 커밋 build-unverified
  (빌드·기기검증은 Dex), 메시지에 `build-unverified; Dex build-gates` 명시.
- verify-before-edit: 편집 전 해당 패턴이 이미 구현/수정됐는지 grep 확인
  (코드가 문서보다 앞선 사례 다수).
- 테스트 동봉: Swift Testing, TaptionTests 동기화 그룹 자동 포함(pbxproj 무수정).
  ⚠️ `@Test` 셀렉터는 괄호 포함해야 실제 실행(괄호 없으면 0-test false-pass).
- 불변식: 120Hz 유지, 편집/undo/접근성 행동 무변경. 스코프 = 그 페이즈 항목만.
- 완료: 커밋 후 action-item 레인 세션에 회신 → complete 이관 + Dex 검증 프롬프트.

---

## PHASE 2 — 에디터 소형 기능 (branch phase2)

대상: P 마커 전체 / V1 카드메뉴 / O1·O3·O4 캔버스·조정 / B1·B2·B3 / M 리플 / A1 줌박스.
**주의: 이 페이즈는 설정·캔버스·타임라인·마커 등 공유 표면을 광범위하게 건드림 —
phase3/5와 파일 충돌 가능. 가급적 단독 선행 권장.**

- **P 마커** (`ContentViewModel+TimelineMarkers.swift`, 모델은 AISS 프로젝트
  reader/store): ①마커 아이콘 전부 `flag.checkered`+빨강 통일(P1/P6) ②`SubtitleEditorRowView.swift`
  우측 깃발+개수 배지 — 판정 = 마커 프레임 ∈ [startFrame,endFrame](FrameClock)
  (P2) ③깃발 탭=seek(toFrame:), 길게=삭제 confirmationDialog(P3/P4)
  ④플레이헤드 노브(초록콩) 길게누름 = 팝업(P5'): 마커 추가/삭제·메모.
  ⚠️ 팝업의 "재인식" 계열(자막/클립경계/VAD)은 R6 엔진(Phase 8) 공유 —
  **엔진이 이미 존재하는 항목만 배선, 없으면 비활성+레인 회신** ⑤타임라인 마커
  탭=메모 시트, 에셋 `marker-notes.json`(id→text)(P8) ⑥`<<`/`>>` 스냅 후보에
  마커 프레임 추가(P7).
- **V1 카드 메뉴** (`SharedEditorHomeViews.swift` + `ContentViewModel+RecentProjectOpen.swift`):
  카드 길게누름 contextMenu [이름변경(TextField alert→rename+파일 mv) / 복제
  (폴더 copy+새 이름) / 삭제(빨강+확인)]. ※V2 팝업 스타일은 Phase 1에서 처리됨.
- **O1** (`EditorCanvasView+Widgets/Popups`): canvas 메뉴에서 해상도/fps 제거,
  "최고 클립 해상도·fps 자동 산출" 함수 신설(클립 추가/제거 시 재산출+상태메시지).
- **O3/O4** (조정 메뉴 드래그): onChanged 첫 델타로 축 판정 후 고정(직선만),
  중앙 ±스냅폭 진입 시 노란 가이드라인 + `UIImpactFeedbackGenerator` 햅틱.
- **B1** 룰러 세분 눈금 line-draw → 원형 dot(r≈1pt).
- **B2** (`EditorInterfaceSettings.swift`): showStart/showEnd(시작 체크 시에만 끝
  활성) + time/frame 포맷 → `SubtitleEditorRowView` 타임라벨 분기.
- **B3 즉각 자동저장** (`ContentViewModel+Autosave.swift` + `SubtitleAutosaveBackupStore.swift`):
  저장 메뉴 제거. 편집 커밋 지점 0.5s 디바운스 → 백그라운드 직렬 저장 큐
  (autosave backup 스토어를 정식 저장으로 승격). **오너 확정: 완전 무표시(루마식),
  실패 시만 알림.**
- **M 리플**: 시간 편집 UI "이후 전체 이동" 토글 — 선택 통째+이후 전체 동일 델타
  (timing-only → 기존 splice 자연 처리), 겹침 허용(기존 overlap 표시), undo 1회.
- **A1 줌박스** (`SubtitleFrameTrackView(+Layout)` / `SubtitleSegmentRenderWindow`):
  텍스트/편집 게이트와 박스 크롬 분리 — 박스 항상 렌더(최소폭 1px). **오너 확정:
  초저줌 임계 이하는 개별 박스 대신 밀도 스트립(FCP식 얇은 바 음영).**

---

## PHASE 3 — 버튼·단축키 (branch phase3)

대상: A4 스페셜버튼 16종+드래그앤드랍 / A5 컷가위 / Q7 키보드 단축키.
**주의: `EditorInterfaceSettings`·`EditorCanvasView`·하단 메뉴바를 건드림 — phase2와
충돌 가능. phase2 머지 후 착수 권장.**

- **A4 스페셜 버튼**: `SpecialButtonCatalog` enum 16종 신설(<<//>>, </>,
  재생/멈춤, 반복, I정렬, 파란가위, 노란가위, 지우개, 올가미, 가나다 맞춤법,
  ABC 영어번역, 연필 편집모드, 디스크 저장, 마이크(기구현), undo, redo). 배치는
  `EditorInterfaceSettings.swift`에 저장. 팔레트 시트: 카탈로그 그리드 → 슬롯
  onDrag/onDrop. 하단 메뉴바 = `PadBottomMenuBarView.swift`/`PhoneBottomMenuBarView.swift`.
  올가미 = 제스처 모드 진입(멀티선택→덮치기 팝업/클립경계 삭제). 가나다/ABC는
  기구현 스테이지 호출(`TextEnhancementFrameworkStages.swift`,
  `ContentViewModel+WordCorrection.swift`).
- **A5 컷가위**: 메인 플레이백 메뉴에 가위 버튼 — 컷 대상 설정(자막=파랑/클립=노랑)
  tint.
- **Q7 단축키** (`GlobalKeyboardShortcutView.swift` 확장): 동일 카탈로그를
  UIKeyCommand 매핑 설정으로.

---

## PHASE 4 — 검색·챕터·프리셋 (branch phase4)

대상: Q1 자막검색 / Q2 유튜브 챕터 / Q4 스타일 프리셋.
**주의: 상대적으로 독립적(스타일 패널·에디터 패널·마커 read-only) — 병렬 착수에
가장 적합. 단 Q2는 마커/메모를 읽으므로 phase2 마커 작업과 시점 조율.**

- **Q1 자막검색** (신규; 에디터 패널 = `SubtitleEditorPanelView.swift`): 상단 검색바
  — case-insensitive substring, 매칭 목록(텍스트+시간) 탭=선택+스크롤+seek.
  1,000행 O(n) 즉시검색으로 충분.
- **Q2 챕터 내보내기**: 마커+메모 → "m:ss 제목" 줄 생성(첫 마커 0:00 보정) →
  클립보드 복사 + 공유시트. (마커 소스 = `ContentViewModel+TimelineMarkers.swift`,
  메모 = `marker-notes.json` — phase2 P8 산출 의존.)
- **Q4 스타일 프리셋** (`SubtitleStyleSettings.swift` +
  `SubtitleStyleUserSettingsStore.swift`, 패널 `SubtitleStylePanelView.swift`):
  프리셋 CRUD(json 배열 저장, 이름+스냅샷), 원탭 적용.

---

## PHASE 5 — 클립·자막 이동/경계 (branch phase5)

대상: I1~I6 (경계 화살표 / 트림 의미론 / 드래그앤드랍 3표면).
**주의: 타임라인 제스처·NLE 클립 모델 건드림 — phase2 A1/타임라인 작업과 충돌
가능. phase2 머지 후 착수 권장.**

- **I1/I2 경계 화살표** (`PlayheadCutBoundaryArrowsView.swift` /
  `TimelineDiamondHandleView.swift` / `SegmentTimelineBlockView+Gestures.swift`):
  자막 boundary-arrow 컴포넌트를 클립 트랙에 재사용. **오너 확정 트림 의미론:
  늘림=자막 불변(무자막 구간 생김) / 줄임=걸친 자막 경계까지 트림, 완전 벗어나면
  삭제 / 즉시적용+상태메시지+undo(팝업 없음).** 커밋 = NLE clip 모델 수정 +
  걸친 자막 updatingTiming/삭제 일괄(`ContentViewModel+NLEClipOperations.swift`,
  `NLEClipBoundarySubtitleSync.swift`, `NLEMulticlipTimelinePlanner.swift`).
- **I3 클립 삭제**: 걸친 자막을 경계 프레임에서 split 후 삭제측만 제거.
- **I4/I5/I6 공용 드래그-재정렬** (`ContentViewModel+SubtitleDrag.swift`,
  `SubtitleSegmentIndexing.swift`): LongPress→디밍(0.6 opacity)→고스트 커서 추적→
  드랍 인덱스는 기존 move-insertion-index 정책 재사용. 클립 이동 시 포함 자막 동반
  델타(I4). 자막 세그먼트 이동(I5). 에디터 리스트 행 재정렬은 슬롯 타이밍 파생
  동일 규칙(I6).

---

## 병렬 착수 가이드 (오너 판단용)
- **phase2 = 광범위 공유 표면**(설정/캔버스/타임라인/마커) → 단독 선행 권장.
- **phase4 = 가장 독립적** → phase2와 병렬 가능(Q2 마커 의존만 시점 조율).
- **phase3(설정·캔버스·메뉴), phase5(타임라인 제스처)**는 phase2와 파일 충돌
  소지 → phase2 머지 후 착수가 안전.
- 결론 추천 순서: **phase2 (→ phase4 병렬) → phase3 → phase5.**
