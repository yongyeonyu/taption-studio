# kpd_action_item.md — 페이즈 실행 마스터플랜 (2026-07-15 오너 계획 반영)

## 운영 원칙 (오너 확정)
1. **Phase 1 = 순수 버그·수정만** → main 직행 커밋(복구 포인트/베이스라인).
   이후 main은 패치·디버깅·소수정 전용(기능 추가 금지).
2. Phase 2+는 **기능 중심, 구현 쉬운 것부터**. 페이즈마다 전용 브랜치
   (`phase/N-<이름>`) 생성 → 오너+Dex 실검증·디버깅 → **Dex가 main 머지**.
3. 각 페이즈 착수 시 상세 구현계획+시나리오를 이 문서에 확장 기입.
4. **전체 페이즈 구성은 오너 확인 후 착수** (아래 초안이 그 확인 대상).
5. 1차 릴리즈 = 현재 안정 기능+버그픽스만(Registry 플래그로 신규 대형 off 탑재).
6. 완료분은 complete_action_item.md로 이관. Dex 검증 = 페이즈당 1회.

## 페이즈 구성 초안 (쉬운 순 — 오너 확인 대기)

| Phase | 이름 | 포함 그룹(부록 스펙 참조) | 난이도 |
|---|---|---|---|
| **1** | 버그·수정 (main 직행) | S1-S2 종료버그, V2 프로젝트팝업 스타일, O2 canvas z-order | ✅**CLOSED**·main 머지완료(407205ba6, 05:47)·브랜치삭제·전항목 기기검증 PASS |
| **2** | 에디터 소형 기능 | P 마커 전체(체커깃발/메모/노브팝업/스냅), V1 카드메뉴, O1/O3/O4 캔버스·조정, B1-B3 룰러점눈금·시간표시·즉각자동저장, M 리플, A1 줌축소 박스 **+ 키보드 깜빡임/숨김 fix(오너 직접지시)** | ✅**CLOSED**·main 머지완료(`f6265bdd1`, 2026-07-16)·브랜치삭제. KPD 자체검증 PASS·build-unverified → Dex 통합 기기검증 대기. ⚠️물리 키보드 게이트 OPEN(`isEditingText:true` 하드코딩 건, 오너 결정 대기) |
| **3** | 버튼·단축키 | A4 특수버튼 레일·팔레트, A5 가위 tint, Q7 단축키, 올가미·영어번역 | ✅**CLOSED**·main 통합(01.02.83/315)·Dex 자동게이트 PASS·브랜치삭제·세션보관. Q7 정규화 버그 수정 포함. 육안확인=owner_test_items T7 |
| **4** | 검색·챕터·프리셋 | Q1 자막검색, Q2 YouTube 챕터, Q4 스타일 프리셋 | ✅**CLOSED**·main 통합(01.02.83/315)·Dex 자동게이트 PASS(28/28)·브랜치삭제·세션보관. 육안확인=owner_test_items T7 |
| **5** | 클립·자막 이동/경계 | I1-I6 (경계 화살표/트림 의미론/드래그앤드랍 3표면) | 중-상 |
| **6** | 테마·UI 통일 | C1 다크그레이+4테마, F1 런치 벡터, K1 텍스트/버튼 토큰 통일 | 중 |
| **7** | 인프라·게이팅 | D1 Feature Registry, D2 인벤토리+1차 릴리즈 disable 제안, U1 로깅 오디트, G1 벤치 터치자동화 | 중 |
| **8** | 음성인식 향상 | R1-R8 (단어장 프롬프트/환각필터/이중패스/부분재인식 등) | 중-상 |
| **9** | 글꼴 | E1 Noto 다운로드, E2 파일 가져오기 | 중 |
| **10** | Batch Studio | A2 큐엔진, A3 큐테이블 위젯+Start All (A0 VAD에셋 랜딩됨) | 상 |
| **11** | 화자분리·이모지 | J1-J6 (모델 다운로드/dash·이모지/도트픽셀/업로드) | 상 |
| **12** | 저장 구조·동기화 | T1 번들 전환, Q8 iCloud, Q3 쇼츠 변환, Q5 더킹, Q6 용어집 | 상 |
| **13** | 대본 모드 | L1-L15 (파싱/타이밍/녹음/punch-in/무음컷/에셋) | 상 |
| **14** | TTS | N1-N13 (Personal Voice/채움/더빙/화자보이스/발음사전) | 상 |
| **15** | 릴리즈 준비 | 광고 코드 전면 삭제, 무광고 유료 표면 정리 | ✅**CLOSED**·**광고 전면삭제 main 머지완료**(`5e22027a8`, 54파일 +888/−7069). KPD 자체검증 PASS(검은화면·exit-save·브레이커3·entitlement 불변식·dangling 0)·build-unverified → Dex 통합 기기검증 대기. 브랜치는 오너 지시 대기(미삭제) |

## Phase 1 자체검증·검증상태 (2026-07-16 KPD)
✅ **phase1 CLOSED (2026-07-16 05:47Z)** — 전 항목 실기기 검증 PASS(S: iPhone 물리 + iPad 멀티씬 물리 05:29, fix `19c3f77d6` · V2 · O2 suppress · 줌펜스) → KPD MERGE_READY(05:35) → **Dex가 main 머지 + phase1 브랜치 삭제 완료**(MERGE_DONE 05:47, `main=407205ba6`, 19c3f77d6 포함 확인). 4중 게이트 전부 충족. 아래 표/이력은 완료까지의 경과(참고용).

KPD 자체검증(코드 정독) 완료. 자동화 커버/대표님 항목 표시. 상세 대표님 결정은
[owner_action_items.md](owner_action_items.md).

| 항목 | KPD 자체검증 | 자동화 테스트 커버 | 대표님 항목 | 머지 게이트 |
|---|---|---|---|---|
| S 종료버그 `00340a24c` | ✅ PASS (전 씬 파괴·Darwin.exit 제거) | ✅ AppExitControllerTests 3케이스(단위) | 없음 | Dex iPad |
| V2 팝업스타일 `1c834ebf1` | ✅ PASS (식별자·라벨·swipe 보존) | ✅ 기존 UITest(라벨 탭) | 없음 | Dex iPad |
| O2 z-order `7f67edad4` | ✅ 로직 PASS / ⚠️스펙변경(suppress) | ❌ 없음 (UITest 추가 예정) | ⬜ **결정**(suppress 수용?) | **대표님 결정 + Dex** |

→ **phase1 머지 보류**: O2 대표님 결정 미해결. S·V2는 개별 통과여도 페이즈 단위
순차 머지라 phase1 전체가 대기(대표님 결정 → Dex iPad PASS → 머지).

⟳ **phase1 rebase됨**(Dex, 2026-07-15T15:43:54Z, →044709fec). KPD 재검증: O2 suppress
게이트 온전 보존, 충돌 없이 클린. **새 해시**: S `7e522c810` / V2 `b65cb9f3c` /
O2 `ab59625e6` / handoff `7ecde043c`(위 표의 구 해시는 rebase 전 값).

🔴 **2026-07-16 Dex iPad 검증 = S·O2 FAIL / V2 PASS**. S: Exit 후 Home 복귀 실패
(공개 API 한계 가능성 → 대표님 결정 승격). O2: suppress 실기기 미작동(PreferenceKey
미전파)+Apply All isHittable=false → Dex 지침대로 재구현 중. **교훈: 코드리뷰 PASS ≠
기기 동작** — 자체검증은 스코프/구조는 잡아도 실기기 거동은 Dex 검증이 필수. phase1
수정 세션에 전달 완료, 동일 ref 재push→Dex 재검증 예정. tip `40972d561`(v289 실패
checkpoint) 위 작업, 다음 설치 `290+`.

⚠️ **phase1 Dex iPad FAIL (2026-07-16T16:10Z)**: V2 PASS / **S·O2 실기기 FAIL**
(S=Exit 후 Home 미복귀, O2=suppress 미작동+Apply All 히트불가). 수정 세션 전달,
phase1 tip=`40972d561`(v289 실패 checkpoint). 교훈: 자체검증(코드리뷰) PASS였으나
**실기기 검증이 진짜 결함 포착** — 코드리뷰만으론 거동 보장 불가. 머지 보류·재검증 대기.

## Phase 7 자체검증 (2026-07-16 KPD) — origin/phase7 `15bd1d660`
KPD 자체검증 ✅ PASS: D1 FeatureAvailability(릴리즈-트레인 게이트, UI만 가드)·U1 로깅
스로틀(120Hz 보존)·G1 XCUI 실터치 매트릭스(drag/scrub/pinch). 테스트 3파일 동봉.
스코프 준수. **D2 대표님 결정**(Subtitle Learning OFF 여부·범위) → [owner_action_items.md](owner_action_items.md).
순차 대기(phase1~ land 후 Dex iPad).

## Phase 3 자체검증 (2026-07-16 KPD) — origin/phase3 `221b598eb`
KPD 자체검증 ✅ PASS: A5 가위 tint(라이브)·Q7 단축키(라이브·기존 단축키 불변 보존)
·A4 카탈로그/배치/팔레트(완성·테스트 40개). 6커밋 1758줄, 스코프 준수, merge-base
= eca81db11(현 main 동기). 대표님 결정/Dex 태스크는 [owner_action_items.md](owner_action_items.md).

| 항목 | KPD 자체검증 | 대표님/Dex 항목 |
|---|---|---|
| A5 컷 tint | ✅ 라이브(subtitle 파랑/clip 노랑, 4 transport 반영) | 없음 |
| Q7 단축키 | ✅ 라이브·빈바인딩=현행 불변 | 없음 |
| A4 카탈로그·뷰 | ✅ 완성·테스트 | ⬜ 레일 **미마운트**(Phase2 후 Dex) |
| #9 올가미 | ⚠️ 의도적 no-op | ⬜ **결정**(제외/배선) |
| #11 ABC | ⚠️ 의도적 no-op | ⬜ **결정**(제외/배선) |
| #10 가나다 | ✅ 프로덕션 경로 배선 | ⬜ 해석 확인 |

→ **phase3 머지 게이트**: 대표님 결정 2건(올가미·ABC) + 가나다 확인 + Dex iPad +
순번(phase1·2 먼저). 자체검증은 통과했으나 순차·대표님항목으로 대기.

## Phase 7 자체검증 (2026-07-16 KPD) — origin/phase7 `15bd1d660`
KPD 자체검증 ✅ PASS: D1 `FeatureAvailability.swift`(릴리즈-트레인 순차 게이트, 기존
ProductSurfaceMode·FeatureAccessResolver와 별개 축, UI 진입점만 가드)·U1 로깅 스로틀
(autoclosure·signature dedup·비관측 @State, 120Hz 보존)·G1 XCUI 실터치 매트릭스
(drag/scrub/pinch 3케이스+분석기+lane manifest). 테스트 3파일 동봉. 스코프 준수.
⚠️ U1이 SubtitleFrameTrackGestureManager·TimelineDiamondHandleView 수정 → phase5와
충돌면(로깅 국소 변경, land 시 확인). **대표님 결정: D2**(Subtitle Learning OFF?
→ [owner_action_items.md](owner_action_items.md), 상세 d2_feature_inventory_disable_proposal.md).
→ 머지 게이트: 대표님 D2 + Dex iPad + 순번(phase1~6 먼저).

## Phase 2 자체검증 (2026-07-16 KPD) — 8커밋(P/V1/O/B/M)
자체검증 ✅ PASS 9건: P1/2/3/4/6/7 마커·B1 룰러점·B2 시간표시·M 리플·V1 카드메뉴
(rename/dup 매니페스트 재작성+atomic write, 스팟검증 통과·138줄 테스트)·O1/O3/O4.
P8 기구현 확인. 테스트 동봉·스코프 준수.
⚠️ **origin/phase2 미push**(자동 worktree 브랜치에만) → phase2 세션에 push 요청함.
⚠️ 보류 3건 = 대표님 결정(owner_action_items): B3 자동저장 "승격" 설계 / P5' 노브
팝업(120Hz·룰러중복) / A1 밀도 스트립(렌더 파이프라인). → 확정 후 phase2 이어서.

## Phase 4 자체검증 (2026-07-16 KPD) — origin/phase4 `ded57196d`
자체검증 ✅ PASS: Q1 자막검색(순수 정책+오버레이, 스크롤머신 무변경)·Q2 유튜브 챕터
(마커 read-only, P8=TimelineMarker.label 기구현)·Q4 스타일 프리셋(CRUD+store). 테스트
4파일. 대표님 항목 없음. ⚠️ eca81db11로 rebase 필요(docs-only)+phase3 하단메뉴 dedup.
→ 머지 게이트: Dex iPad + 순번(phase1~3 먼저).

## 개발문서 흡수 (2026-07-15 2차 — 원본 아카이브)
- development_plan.md 흡수: 장기 방향 — iPad 편집 UX 안정화 > TestFlight 준비 /
  장기적으로 FCP·LumaFusion·CapCut·VLLO급 **NLE-class 내부 구조로 완전 전환**
  (완료 판정은 NLE_GOAL_PROTOCOL phase gate) / 데스크탑 parity 유지하되 모바일
  터치 UX 우선 / 타임라인 조작감은 오너 요청이 source of truth.
- iphone_support_scoping.md: 2026-07-13 superseded(역사 기록) — 흡수할 잔여
  항목 없음, 아카이브.
- ACTION_ITEMS.md는 **Dex 기기 실행 큐로 존치**(분업 경계) — 계획성 항목이 새로
  생기면 이 문서(페이즈)로, 기기 증명 항목은 ACTION_ITEMS로.

## 페이즈별 구체 실행 방안 (2026-07-15 작성 — 코드 지형 기반)

### Phase 1 — 버그·수정 (브랜치 phase1 → Dex 검증 → main)
- **S 종료버그**: `AppExitController.swift` — `Darwin.exit` 완전 제거(HIG/심사
  리스크), `requestHomeExit`를 "모든 connectedScenes 세션 순회 파괴 + 시스템
  suspend 위임"으로 재작성. **오너 확정: 종료 = 홈으로(suspend)** — 사용자
  체감 동일, 잔존창 0. 테스트: 파괴 요청 수 단위테스트; 기기: 멀티씬 상태
  종료 후 앱스위처/사이드 잔존 0.
- **V2 팝업 스타일**: 프로젝트 열기 팝업을 공통 팝업 컨테이너(기존 BorderPanel/
  확인팝업 스타일)로 교체 — 프로젝트 브라우저 뷰 1파일.
- **O2 z-order**: `EditorCanvasView+Widgets`에서 canvas 설정 오버레이 zIndex를
  자막 미리보기 위젯보다 상위로.

### Phase 2 — 에디터 소형 기능 (phase2)
- **P 마커**: 기존 `AISSProjectMarker` 모델 재사용. ①아이콘 전부
  `flag.checkered`+빨강 ②`SubtitleEditorRowView` 우측 깃발+개수 배지 — 판정은
  마커 프레임 ∈ [startFrame,endFrame] (FrameClockSync) ③깃발 탭=seek(toFrame:),
  길게=삭제 confirmationDialog ④노브 길게누름 = 팝업[마커/메모/자막·클립경계·
  VAD 재인식(→R6 엔진 공유)] ⑤타임라인 마커 탭=메모 시트, 에셋
  `marker-notes.json`(id→text) ⑥transport <<//>> 스냅 후보에 마커 프레임 추가.
- **V1 카드 메뉴**: contextMenu [이름변경(TextField alert→프로젝트명 rename+
  파일 mv) / 복제(번들 폴더 copy+새 이름) / 삭제(빨강+확인)].
- **O1**: canvas 메뉴에서 해상도/fps 제거, `NLE 클립 최고 해상도·fps 자동 산출`
  함수 신설(클립 추가/제거 시 재산출+상태메시지).
- **O3/O4 조정**: 드래그 onChanged 첫 델타로 축 판정 후 고정(수평/수직), 중앙
  ±스냅폭 진입 시 노란 가이드라인 draw + `UIImpactFeedbackGenerator` 햅틱.
- **B1 룰러**: 룰러 캔버스의 세분 눈금 line-draw를 원형 dot(r≈1pt)로.
- **B2 시간표시 설정**: `EditorInterfaceSettings`에 showStart/showEnd(계단 활성)
  + timeOrFrame 포맷 — `SubtitleEditorRowView` 타임라벨 분기.
- **B3 즉각 자동저장**: 저장 메뉴 제거. `registerSubtitleEdit`/구조편집 커밋
  지점에 0.5s 디바운스 → 백그라운드 직렬 저장 큐(기존 autosave backup 스토어를
  정식 프로젝트 저장으로 승격). **오너 확정: 완전 무표시(루마식)**, 실패 시만
  알림. 1000자막 저장 비용은 직렬큐+디바운스로 흡수.
- **M 리플**: 시간 편집 UI에 "이후 전체 이동" 토글, 적용 = 선택 통째+이후 전체
  동일 델타(timing-only 변경 → D1 splice 자연 처리), 겹침 허용(기존 overlap
  표시), undo 1회.
- **A1 줌 박스**: `materializesTextAndEditBodies`(텍스트/편집 게이트)와 박스
  크롬을 분리 — 박스는 항상 렌더(최소폭 1px 보장). **오너 확정: 초저줌 임계
  이하에서는 개별 박스 대신 밀도 스트립**(자막 존재 구간을 얇은 바 음영, FCP
  스타일) — dense reducer에 strip 모드 추가.

### Phase 3 — 버튼·단축키 (phase3)
- **A4**: `SpecialButtonCatalog` enum 16종(기존 마이크 포함) + 배치를
  `EditorInterfaceSettings`에 저장. 팔레트 시트: 카탈로그 그리드 → 슬롯으로
  onDrag/onDrop. 올가미는 제스처 모드 진입 버튼(멀티선택→덮치기 팝업/클립경계
  삭제). 가나다/ABC는 기구현 UITextChecker/Translation 스테이지 호출.
- **A5 컷가위**: 메인 플레이백 메뉴에 가위 버튼 — 컷 대상 설정(자막/클립)에
  따라 파랑/노랑 tint.
- **Q7 단축키**: 동일 카탈로그를 UIKeyCommand 매핑 설정으로.

### Phase 4 — 검색·챕터·프리셋 (phase4)
- **Q1**: 에디터 상단 검색바 — case-insensitive substring, 매칭 목록(텍스트+
  시간) 탭=선택+스크롤+seek. 1,000행 O(n) 즉시검색으로 충분.
- **Q2**: 마커+메모 → "m:ss 제목" 줄 생성(첫 마커 0:00 보정) → 클립보드 복사
  + 공유시트.
- **Q4**: `SubtitleStyleSettings` 프리셋 CRUD(json 배열 저장, 이름+스냅샷).

### Phase 5 — 클립·자막 이동/경계 (phase5)
- **I1/I2**: 자막 boundary-arrow 컴포넌트를 클립 트랙에 재사용. 트림 의미론
  (오너 확정): 늘림=자막 불변, 줄임=경계 트림→벗어나면 삭제, 즉시적용+undo.
  클립 트림 커밋 = NLE clip 모델 수정 + 걸친 자막 updatingTiming/삭제 일괄.
- **I3**: 클립 삭제 시 걸친 자막을 경계 프레임에서 split 후 삭제측 제거.
- **I4/I5/I6 공용 드래그-재정렬**: LongPress→디밍(0.6 opacity)→고스트가 커서
  추적→드랍 인덱스는 기존 `move-insertion-index` 정책 재사용. 클립 이동 시
  포함 자막 동반 델타. 에디터 리스트는 슬롯 타이밍 파생 동일 규칙.

### Phase 6 — 테마·UI 통일 (phase6)
- **C1**: 착수 시 웹리서치(Cursor/VS Code/One Dark/Tokyo Night 계열)로 테마당
  시안 3법(색상코드 표) 객관식 제시→오너 확정→`palette` 확장(다크그레이 base
  + accent 파랑/주황/초록/노랑) + 설정 선택 UI. (오너 확정: 착수 시 리서치)
- **K1**: 설정·팝업 폰트/버튼 크기 전수 grep 오디트 → 다수값을 디자인 토큰
  상수 파일로 → 전수 교체.
- **F1**: "Taption" 워드마크+아이콘 벡터 PDF 에셋 → LaunchScreen 중앙 대형.
- **U-SL (오너 지시 2026-07-16, phase6 위임) — disable ✅구현·자체검증 PASS**: Subtitle Learning UI가 이상해 **일단 disable**(오너). phase6 `3604e38b6` 구현:
  - 킬스위치 신규 `SubtitleLearningFeature.isEnabled=false`(`Core/Common/SubtitleLearning/SubtitleLearningFeature.swift`) — 되돌리기 = 플래그 1줄.
  - 게이트 2곳: ①설정행 `subtitleLearningRow`를 `if isEnabled`로 감쌈(버튼 `button.settings.subtitle_learning` 미노출) ②`EditorCanvasView` 시트 `isPresented` get에 `isEnabled &&`(방어 이중가드).
  - 코어·뷰 삭제 0(전부 보존, 재활성=플래그 true). 트립와이어 `SubtitleLearningFeatureTests`(isEnabled==false 고정). 문서 `docs/design/subtitle_learning_disable.md`.
  - **KPD 자체검증(코드리뷰) PASS**: 유일 진입점+표시경로 둘 다 동일 플래그 가드, 삭제 없음, 회귀 위험 없음. → Dex 기기검증(버튼 미노출 시각확인)만 남음.
  - **후속(phase6 정식 아이템, 지금 X)**: 대표님 "ui 메뉴 창 통일" = 메뉴 창(팝업/시트)을 phase6 디자인시스템(웜그레이 base+C1 accent+F1 브랜딩)에 통일 → 그 위에서 자막러닝 재설계·재활성화. **시퀀스**: C1 cyan 스윕 + K1 토큰 통일(둘 다 phase2/3 랜딩 후) → 자막러닝 재설계. (phase6 요청으로 등록)
  - ⚠️ **머지 시퀀싱 미정(오너 결정 필요)**: disable 커밋이 phase6 브랜치(F1/C1/K1과 번들, 보류·오너게이트)에 있음. main의 이상한 UI를 **릴리즈 전 숨기려면 disable만 패스트트랙(cherry-pick)** vs **phase6와 함께 나중 머지** — 오너 확정 대기.

### Phase 7 — 인프라·게이팅 (phase7)
- **D1**: `FeatureAvailability` enum+정적 플래그(릴리즈 채널별) — UI 진입점만
  가드. **D2**: 전 기능 인벤토리 표 + 1차 릴리즈 disable 제안(현재 안정+버그픽스
  만 기준) → 오너 확정.
- **U1**: dedup/샘플링 없는 hot-path 반복 로그 전수 색출→lazy payload화.
- **G1**: 기존 매트릭스에 XCUI 실터치 케이스(드래그/핀치/스크럽) 추가.

### Phase 8 — 음성인식 향상 (phase8)
- **R1**: WhisperKit DecodingOptions `initialPrompt`(또는 promptTokens)에
  교정노트 상위 고유명사 주입(언어별 길이 한도).
- **R2**: STT 결과 세그먼트 vs `waveformSpeechRanges` 겹침 0 → 환각 후보 제거
  (VAD 에셋 재사용). **R3**: avgLogprob 하위 세그먼트만 large 재패스.
- **R4**: 프로젝트 언어 설정→language 고정, Batch Studio 상속. **R5**: 단어
  신뢰도 회색 하이라이트. **R6**: 세그먼트 구간 오디오 슬라이스 재인식(P5'
  팝업과 엔진 공유). **R7**: 교정 페어(before→after) 축적→lora/dl 자동교정
  제안 강화. **R8**: 입력 RMS/클리핑 모니터→마이크 아이콘 경고.

### Phase 9 — 글꼴 (phase9)
- **E1**: whisper 모델 다운로드 인프라(카탈로그/체크섬/스토리지 디렉토리)
  패턴을 `FontCatalog`로 복제 — Noto Sans/Serif 언어팩(OFL) 목록.
- **E2**: UIDocumentPicker(ttf/otf) → Application Support 복사 →
  `CTFontManagerRegisterFontsForURL` → 스타일 메뉴 폰트 목록 병합+미리보기.

### Phase 10 — Batch Studio (phase10)
- **A2**: `BatchStudioQueue` actor — 폴더 보안북마크, 스캔(AVURLAsset 재생가능
  확장자), 항목 상태머신(대기/진행/완료/실패/스킵-SRT존재), 정책(시작=전원연결
  필수, 배터리≤30% 현재항목 후 정지, keep-awake=isIdleTimerDisabled, 백그라운드
  진입 시 항목 마무리 후 일시정지), 항목 파이프라인: VAD→STT(설정 상속)→SRT
  원본폴더 저장→(export 설정 시)자막영상→프로젝트 저장(VAD에셋 78bc011c9
  cherry-pick 재사용)→썸네일 표시.
- **A3**: `EditorFrameLayout`에 `.batchQueue` 위젯 case + 큐테이블 뷰(체크박스
  기본 전체/상태/진행률) + 자동자막 메뉴 "Start All"(큐 모드 활성 시).

### Phase 11 — 화자분리·이모지 (phase11)
- **J1**: 후보 조사 문서(sherpa-onnx diarization Apache-2.0 / FluidAudio 계열
  CoreML) → 오너 확정 → whisper 다운로드 인프라 재사용. **J2**: STT 후 자동
  토글+수동 메뉴. **J3**: 복수 화자 세그먼트 "- " 줄바꿈 포맷터
  (SubtitleLineDisplayPolicy 확장). **J4~J6**: 도트픽셀 세트 에셋 + 업로드
  자동 정사각 크롭/리사이즈 + 화자 배정 UI.

### Phase 12 — 저장구조·동기화 (phase12)
- **T1**: 프로젝트 번들(UTType 패키지 선언, 기존 느슨한 폴더 열기 시
  마이그레이션). **Q8**: iCloud Documents 컨테이너(번들 전제). **Q3**: 9:16
  크롭 export 프리셋+자막 재배치. **Q5**: export 오디오 믹스에서 발화 구간
  음악 -12dB 램프. **Q6**: 용어집 스토어+번역 스테이지 후처리.

### Phase 13 — 대본 모드 (phase13)
- **L1/L2**: 텍스트 파일 열기→줄바꿈 파서→세그먼트. **L3**: FittedPackaging/
  duration 정책으로 타이밍 배치. **L4**: 웨이브폼 패널 2분할(하단 녹음 파형).
  **L5**: 노랑 마이크=대본 모드 진입. **L6~L7**: AVAudioEngine 녹음(punch-in:
  줄 탭=해당 프레임부터, 재탭=덮어쓰기), 세그먼트 파일 폴더+타임라인 정렬
  무음 포함 단일 m4a 합성, 대본 txt 에셋. **L8**: 겹침 빨강(기존 overlap).
  **L10**: 텔레프롬프터 하이라이트/카운트다운/침묵정지/체크마크/자동리플.
  **L11~L15**: lora/dl 무음컷(개인화 학습/미리보기 빗금/NG 정리/볼륨 정규화).

### Phase 14 — TTS (phase14)
- **N1**: `AVSpeechSynthesizer`+`personalVoices` 권한 플로우, 시스템 보이스
  폴백. **N3~N9**: 미녹음 채움/다국어 더빙/프리뷰 낭독/전체 더빙/화자별
  보이스/길이 맞춤 속도(rate 조정+한도 초과 빨강)/합성 파형 색 구분.
  **N10~N13**: 발음사전(교정노트 UI 패턴)/문장부호 억양/큐 일괄 더빙/합성
  길이 타이밍 재보정. **N2**: 오픈모델 온디바이스 실현성 조사 문서.

### Phase 15 — 릴리즈 준비 (phase15)
- 유료출시 표면 클린업(공개 무광고 플로우/프라이버시 카피/Help), 앱스토어
  메타·스크린샷·리뷰노트, 가격 티어 확정, 터치표면 기기검증 — Dex 협업 중심.

## 로드맵 이관 (MOBILE_RELEASE_ROADMAP.md 흡수 — 원본 아카이브)
- 제품 방향: 유료 선불·무광고 1차 출시 / iPad 가로+세로 통합 / 수동 편집+분할·
  병합+타이밍+SRT / 온디바이스 자동자막 포함 / 공개 광고·Remove Ads 없음 /
  제품 문자열 영어.
- Post-v1: iPhone 지원, 고급 export/자막영상(proof 후), FCPXML·Luma·VLLO 연동,
  고급 STT2/VAD 앙상블(성능·발열·심사 proof 후). → Phase 15 이후 후보.
- Release Blocks 1·2·4는 기존 최적화/인식/검증 레인에서 이미 진행 — 중복 등록
  하지 않음. Blocks 3·5는 Phase 15로 이관.

---
# 부록: 그룹별 확정 스펙 (아래 역사적 섹션 — 페이즈 착수 시 상세계획으로 확장)

# kpd_action_item.md — KPD 단독 최적화 큐

오너 지시(2026-07-14)로 만든 KPD 전용 실행 큐입니다. **발동 조건: Dex가 현재
진행 중인 편집 쾌적화 큐(viewport windowing 1~5 + 추가 6~10)를 종료하고
worktree를 clean으로 남긴 뒤.** 그때부터 실행자는 KPD, 검증자는 Dex로 역할이
바뀝니다 — KPD가 아래 항목을 수행해 main에 커밋하고, Dex는 배치로 빌드·기기
검증만 게이트합니다.

## 운영 프로토콜 (전 항목 공통)

- **verify-before-edit**: 착수 전 해당 패턴이 이미 구현/해소됐는지 grep으로
  확인. 코드베이스가 문서보다 앞서 있다 — 이번 주에만 3건이 "이미 완료"로
  판명됐다(메모리압력 캐시 해제, waveform 계측 2건).
- 커밋 프로토콜: fetch → 대상 파일 fresh read → 파일 단위 소커밋 →
  `build-unverified; Dex build-gates` 명시 → push(충돌 시 fetch+rebase).
- 모든 소스 수정은 **테스트 동봉**(Swift Testing, TaptionTests 동기화 그룹
  자동 포함 — pbxproj 수정 불필요).
- ★불변: 120Hz 유지. 편집/undo/접근성 행동 무변경.
- 성능 변경 적용 기준: 기기 A/B에서 **노이즈 밖**(관례 ~2% 이상 또는 p95
  예산선 통과)으로 측정 가능해야 land. 증명 불가능한 마이크로 변경은 Phase 4
  배치로 모아서 한 번에 측정.
- Dex 검증은 배치 단위(항목 3~5개 묶음)로 요청해 검증 대역폭을 아낀다.

## Phase 1 — 소스 전수 오디트 (device-free, main 무해)

1. **패턴 오디트**: 아래를 전수 색출해 발견 목록 작성 (수정은 아직 금지):
   - frame-grid seam(`updatingTiming(startFrame:endFrame:fps:)`)을 우회하는
     잔여 raw-seconds 타이밍 쓰기
   - 구조적 편집에서 남은 전체-`subtitles` 배열 publish (windowing 이후에도
     남는 곳)
   - root-model invalidation 잔재 — waveform leaf store(P1)와 같은 류로
     `ContentViewModel` @Published가 sibling surface를 무효화하는 지점
   - 틱 경로의 UUID 해싱/Dictionary 조회 (window 인덱스로 대체 가능한 곳)
2. **사장 코드 오디트**: libVLC/SwiftVLC 컷오버 잔재, 폐기 실험 플래그
   (retained-tile 등), 미사용 캐시/경로.
3. 발견 목록을 `docs/validation_evidence/kpd_source_audit_<date>.md`로 커밋
   → 오너/Dex와 우선순위 합의 후 Phase 2 착수. **blanket 수정 금지.**

## Phase 2 — 국소 수정 + 테스트 동봉 (파일 단위, Dex 배치 게이트)

4. Phase 1 목록의 상위 항목을 파일 단위로 수술: frame-grid seam 통일,
   publish의 leaf-store/bus 패턴 통일(P1 waveform leaf store 패턴 확장).
   → 최대 항목은 **D1**(단일 세그먼트 splice로 TimelineCache in-place 유지;
   설계·invalidation 모델은 `kpd_source_audit_20260714.md` C-1 + N1 참조;
   Dex batch #1 A/B 결과 게이트).
5. ~~undo 히스토리 diff화~~ → **Dex가 v32에서 완료** (changed-range splice).
   잔여였던 등록 O(n) 비용은 검증 결과 노이즈 미만으로 종결(audit C-2).
6. ~~행 텍스트 레이아웃 메모이즈~~ → **Dex가 v32에서 완료**
   (`SubtitleEditorRowTextLayoutCache`).
7. ~~[N2] 동일 행 undo 병합~~ → **verify 결과 종결**: 텍스트 커밋이 이미
   debounce(`scheduleTextCommit`)라 등록은 타이핑 일시정지당 1회 — 성장 상한
   기존재. 추가 병합은 undo UX granularity 변경(제품 판단)이지 perf 아님.
8. ~~[N3] waveform 레더 파생~~ → **verify 결과 이미 구현됨**:
   `WaveformLowResolutionCache.build`가 `maxPool(currentPeaks, 2)` 체인으로
   coarser를 finer tier에서 파생 중. 채택할 것 없음.

## Phase 3 — OSS 패턴 채굴 연구 — **완료 (2026-07-14)**

산출: `docs/validation_evidence/kpd_oss_pattern_study_20260714.md`.
- 신규 채택: N1(무효화=range set+이웃 경계 hole — D1 설계에 병합),
  N2/N3(위 Phase 2 등록), N4(vDSP 커널 스펙 — Phase 4 부착),
  N5(min/max+RMS 이중 엔벨로프 — 오너 비주얼 판단으로 파킹).
- 수렴 확인(재도출 방지용 근거 문서화): windowing, latest-wins async,
  off-main waveform+leaf store, 프록시 정책, rendered-tile은 full-replacement
  조건 재확인. 라이선스 경계 준수(패턴만, 코드 0).

## Phase 4 — 마이크로 최적화 배치 (측정 게이트)

9. 프로파일 top-N 핫 **순수계산** 함수에 tier-3 일괄 적용: `Int32`/SoA/
   `ContiguousArray`/vDSP — Swift 안에서 C 수준 기계어, FFI 비용 0.
   개별이 아니라 배치로 모아 한 번의 기기 A/B로 검증.
   [N4 커널 스펙] peak min/max는 청크 단위 wide-vector 누적 + horizontal
   reduce, per-sample 분기 금지; vDSP엔 fused min+max가 없으므로
   `vDSP_minv`+`vDSP_maxv` 2패스 vs 수제 단일 루프를 벤치마크로 결정.
   추가 Phase 4 후보(검증 중 발견): `FrameClockSegmentIndex.Entry`의 full
   segment 임베드(rebuild당 3,000 struct 복사), `lastEntry = entries.max`
   추가 O(n) pass.
10. 수치 모듈 한정 컴파일러 최적화 플래그 점검 (코드 재작성 없는 일괄 이득).
11. 언어 전환(C target 분리)은 tier-3 적용 후에도 측정이 Swift 한계를 증명한
    커널 **1개 단위**로만.

## Phase 5 — 테스트/구조 (성능 아님 — 유지보수 속도)

12. 모델/정책 레벨 테스트 확장 (KPD가 device-free로 작성 가능한 영역 전반).
13. 롱파일 분할·구조 정리 (기존 long-file audit 이력의 연장).

## 금지 목록 (근거 문서화됨)

- 빅뱅 전면 리팩토링 (성능은 국소 구조 변경에서만 나왔다 — C-시리즈/P1 이력)
- retained overlay 공존 (`waste_action_item.md` 폐기: CPU 93.9→97.8 악화)
- `Int16` 프레임 (오버플로), 전면 벡터화 (tier-3는 대량 배치만)
- 자막 텍스트 lazy-load (SRT 항목: 데이터는 한 번에, view만 windowing)
- blanket 언어 전환 (측정이 지목한 커널 1개 단위만)
- GPL/LGPL 코드 도입

---

# 2026-07-15 오너 대형 배치 — 그룹 실행 계획 (KPD 브랜치 구현 → Dex 검증)

오너 확정 결정: ① Batch Studio 먼저 완성 ② 릴리즈 게이팅 = 런타임 Feature
Registry ③ disable 목록 = KPD 제안 → 오너 확정 ④ 글꼴 = 다운로드+파일가져오기
둘 다. 모드명 = **Batch Studio**, 백그라운드 = **keep-awake**(충전 중 잠금방지,
백그라운드 진입 시 현재 항목 마무리 후 일시정지·복귀 재개), 자막영상 게이트 =
기존 export 설정 재사용.

## GROUP A — Batch Studio (진행 중, 브랜치 `kpd/batch-studio`)
- [x] A0 VAD 프로젝트 에셋 저장/자동복원 (`78bc011c9`) — `.assets/waveform-vad.tpwvad`
      + resolved-key sidecar; 설정 변경 시 key 불일치로 자연 재분석.
- [ ] A1 줌 축소 시 자막 세그먼트 박스 유지 — dense reducer 아님; 별도
      min-width/zoom 컬링 게이트 탐색(`SubtitleFrameTrackView+Layout` 의심).
- [ ] A2 큐 엔진 코어 — 폴더 열기(문서피커, 폴더 모드) → 지원 영상 스캔(AVFoundation
      확장자) → `BatchStudioQueue` 모델(체크박스 기본 전체) + 실행 엔진:
      VAD·STT·컷경계 = 현 메뉴 설정값 적용, SRT는 원본 동일 폴더 저장, 자막영상은
      기존 export 설정 on일 때만, 항목마다 프로젝트 저장(A0 에셋 포함), 시작 조건 =
      전원 연결, 배터리 ≤30% → 현재 항목 마무리 후 정지, keep-awake, 진행 중 항목
      썸네일을 비디오 플레이어에 표시. 이미 SRT 존재 항목은 스킵(기본).
- [ ] A3 큐테이블 위젯 — 에디터 위젯 영역(`EditorFrameLayout` case 추가) +
      체크박스/상태 컬럼, 자동자막 메뉴에 "Start All"(큐 모드에서만 활성).
- [ ] A4 스페셜 버튼 — 카탈로그 16종(<<//>>, </>, 재생/멈춤, 반복, I정렬, 파란가위,
      노란가위, 지우개, 올가미(멀티선택 덮치기/클립경계삭제), 가나다 맞춤법, ABC
      영어번역, 연필 편집모드, 디스크 저장, 마이크(기구현), undo, redo) + 메뉴에서
      선택 + 드래그앤드랍 배치. 2×3 증설 기구현.
- [ ] A5 메인 플레이백 "컷" 가위 — 자막컷 설정=파랑 / 클립컷 설정=노랑.

## GROUP B — 에디터 소형 UX (한 번에 처리)
- [ ] B1 룰러 세분화 눈금 → 작은 점.
- [ ] B2 설정: 자막 시작/끝시간 표시 — 시작 체크 시에만 끝 체크 활성(끝 단독 불가),
      시간/프레임 표시 형식 선택.
- [ ] B3 저장 메뉴 삭제 → 루마퓨전식 즉각 자동저장(동작 완료마다 프로젝트 저장;
      기존 autosave backup 스토어를 정식 저장으로 승격).
- [x] B4 화자인식 — 기구현 확인(verify-before-edit).

## GROUP C — 테마 (다크그레이 + 4 액센트)
- [ ] C1 base 블랙 → 진한 회색(Claude UI 톤), 테마 4종: default 파랑 / 주황 / 초록 /
      노랑. 웹서치로 고급 색상조합 선정(Cursor·VS Code 팔레트 참고), 설정에서 선택.
      기존 palette(editorInterfaceSettings.palette) 확장.

## GROUP D — 릴리즈 게이팅 (런타임 Feature Registry)
- [ ] D1 `FeatureAvailability` 단일 파일 레지스트리 — 기능별 플래그, 릴리즈 단계별
      on/off, UI 진입점만 숨김(코드 유지).
- [ ] D2 KPD 전체 기능 인벤토리 + 1차 릴리즈 disable 제안 리스트 작성 → 오너 확정.

## GROUP E — 자막 글꼴 추가 (둘 다)
- [ ] E1 언어별 오픈라이선스(OFL) Noto 글꼴 다운로드 — whisper 모델 다운로드 패턴
      재사용(카탈로그/체크섬/저장소 구조).
- [ ] E2 Files에서 ttf/otf 가져오기 → 앱 폴더 복사 + CTFontManager 등록 →
      자막 스타일 글꼴 목록에 노출.

## GROUP F — 런치 화면
- [ ] F1 벡터(PDF/SVG 에셋) "Taption" 워드마크 + 앱 아이콘 중앙 대형 배치
      (LaunchScreen 정적 스토리보드).

## GROUP G — 벤치마크 확장 (Dex 기기 레인 연계)
- [ ] G1 30분/1000자막 매트릭스를 터치입력 자동화(XCUI)까지 세분화 — 기존 Tier
      A/B/C 위에 실터치 제스처 케이스 조합 추가. 기기 실행은 Dex.

실행 순서: A(진행 중) → B+F(소형) → C → D → E → G. 전 그룹 공통: KPD 브랜치
구현(build-unverified, 테스트 동봉) → Dex 빌드게이트+기기검증 → main 랜딩.

## 실행 배치 (한 번에 수행 가능한 묶음 — 같은 표면/같은 Dex 검증 패스 기준)

| 배치 | 항목 | 묶는 이유 | 산출 |
|---|---|---|---|
| ① 타임라인 렌더 | A1 줌축소 박스 유지 + B1 룰러 점눈금 | 같은 타임라인 렌더 표면 — Dex 시각검증 1회로 함께 확인 | 렌더 정책 수정 2건 |
| ② Batch Studio 엔진 | A2 큐엔진 코어 + A3 큐테이블 위젯/Start All | 엔진→위젯 직접 의존 — 한 브랜치 연속 커밋, 기기검증 1회(큐 실행 E2E) | 신규 Core+UI 모듈 |
| ③ 버튼·메뉴 표면 | A4 스페셜버튼 16종/드래그앤드랍 + A5 컷가위(파랑/노랑) | 같은 버튼 카탈로그·플레이백 메뉴 표면 — 배치/색상 검증 1회 | 버튼 카탈로그+설정 |
| ④ 설정·저장 파이프라인 | B2 시작/끝시간 표시 설정 + B3 저장메뉴 삭제→즉각 자동저장 | 설정 화면 + CVM 저장 경로 소형 페어 — 편집 세션 검증 1회 | 설정 2건+저장 전환 |
| ⑤ 전역 스타일 | C1 테마 4종(다크그레이+파랑/주황/초록/노랑) + F1 런치 벡터 로고 | 둘 다 시각 에셋/팔레트 작업 — 색상 웹서치 세션 1회, 전화면 시각검증 1회 | palette 확장+에셋 |
| ⑥ 인프라·문서 | D1 Feature Registry + D2 기능 인벤토리/disable 제안 | 레지스트리를 만들며 인벤토리가 부산물로 나옴 — 자연 결합, 기기검증 불필요(문서+플래그) | 레지스트리+제안서 |
| ⑦ 글꼴 | E1 Noto 다운로드 + E2 파일 가져오기/등록 | 다운로드 인프라와 CTFontManager 등록이 한 몸 — 스타일 메뉴 검증 1회 | 폰트 서브시스템 |
| ⑧ 벤치 확장 | G1 터치입력 자동화 매트릭스 | 독립 테스트 작업 — Dex 기기 레인 협업 | XCUI 케이스+스펙 |

실행 순서(오너 확정 A-우선 반영): **① → ② → ③** (Batch Studio 완성) **→ ④ →
⑤ → ⑥ → ⑦ → ⑧**. 각 배치 = KPD 브랜치 커밋 묶음 1개 + Dex 검증 요청 1회.

## GROUP I — 클립 경계·이동 강화 (2026-07-15 오너 추가, 의미론 확정)
- [ ] I1 클립 경계 화살표 — 자막세그먼트와 동일 위치·동일 아이콘, 화살표로 늘리기/줄이기.
- [ ] I2 확정 의미론: **늘릴 때 자막 그대로**(타이밍 불변, 늘어난 구간 무자막) /
      **줄일 때 걸친 자막은 경계까지 트림, 완전히 벗어나면 삭제** /
      **삭제는 즉시 적용 + 상태메시지 + undo 완전 복구**(팝업 없음).
- [ ] I3 클립 삭제 시 걸친 자막: 클립 경계에서 분리(split) 후 삭제되는 클립에
      포함된 쪽만 삭제.
- [ ] I4 클립 위치 변경 — 꾹 누르면 디밍 + 커서에 클립이 달라붙는 드래그앤드랍
      → 드랍 시 순서 재정렬, 포함 자막 전부 함께 이동.
- [ ] I5 자막세그먼트 드래그앤드랍 이동 — 커서 부착 고스트, 드랍 시 자막 순서
      자동 재정렬 (기존 whole-move 제스처와 통합 검토).
- 실행 배치 ⑨로 편성: ①~③(Batch Studio) 뒤, 같은 타임라인 제스처 표면이므로
  ③(버튼·가위)과 인접 배치. 시각·제스처 정합성은 Dex 기기검증.
- [ ] I6 자막 에디터(리스트)에서 행 꾹 누름 → 위/아래 드래그 → 드랍으로 순서
      변경. 타이밍 의미론은 I5(타임라인 이동)와 동일 규칙 공유 — 드랍 슬롯
      위치로 자막이 이동하고 순서 자동 재정렬(구현 시 슬롯 타이밍 파생 규칙은
      기존 move-insertion-index 정책 재사용).

## GROUP J — 화자분리 발전 (2026-07-15 오너 추가, 결정 확정)
- [ ] J1 화자분리 모델 다운로드 — whisper 모델 다운로드 패턴 재사용(카탈로그/체크섬).
      모델 후보는 KPD 조사·제안(라이선스 안전한 CoreML/onnx 온디바이스 diarization,
      예: sherpa-onnx Apache-2.0 / FluidAudio 계열 — 조사 후 확정).
- [ ] J2 실행 시점 확정: **STT 후 자동 적용(옵션 토글) + 기존 자막 대상 수동 메뉴**.
- [ ] J3 dash 구분 발전 — 한 세그먼트에 복수 화자 시 자동 줄바꿈 + "- " 접두:
      "- 화자 A 자막" / "- 화자 B 자막" (AISS 방식).
- [ ] J4 이모지 화자구분(기구현) 발전 — dash 대신 선택 가능, 기존
      speakerLineAssignments/스피커 아이콘 체계와 통합.

## GROUP K — 설정·팝업 UI 일관성 (결정 확정)
- [ ] K1 전 설정·팝업의 텍스트 크기, 버튼 세로 높이·텍스트 크기 통일.
      방식 확정: **KPD가 현재 크기 전수 오디트 → 다수 값을 공식 디자인 토큰으로
      승격 → 전체 교체**(기존 느낌 유지). 오디트 결과는 문서로 남김.

## GROUP J 확장 — 화자 이모지 (결정 확정)
- [ ] J5 사전 제작 이모지 세트 + **도트픽셀(픽셀아트) 이모지 세트** 추가.
- [ ] J6 사용자 이모지 업로드 — **자동 정사각 크롭+규격 해상도 리사이즈** 후 저장
      (실패 없는 업로드), 화자별 지정.

## GROUP L — 대본 모드 (Script Mode, 결정 확정)
- [ ] L1 파일 열기에서 텍스트 파일 선택 → 대본 모드 진입.
- [ ] L2 줄바꿈 = 자막 세그먼트 1개 규칙으로 파싱.
- [ ] L3 타이밍 부여 확정: **lora/dl(자막학습) duration/패키징 정책 배치만**
      (VAD 매핑·STT 정렬은 채택 안 함). 기존 SubtitleLearning 정책
      (FittedPackagingPolicy 등) 재사용.

## GROUP M — 에디터 시작시간 리플 편집 (결정 확정)
- [ ] M1 자막에디터에서 시작시간 터치 편집 시 "이후 전체 이동" **토글**
      제공(기존 단일 편집 행동 보존).
- [ ] M2 리플 의미론 확정: 선택 세그먼트 **통째 이동**(시작+끝 동일 델타, 길이
      보존) + 이후 전체 자막 동일 델타 이동.
- [ ] M3 앞당김 충돌: **겹침 허용** — 기존 overlap 표시로 사용자 인지·직접 해소.
      프레임그리드 스냅 규칙 준수, undo 1회 복구.

## GROUP L 확장 — 대본 모드 녹음 (결정 확정)
- 모드 정의 확정: **둘 다 영상 위에서 진행** — 100% 대본 모드 = 전구간 녹음,
  하이브리드 = 부분 녹음(기존 영상 오디오 + 중간중간 녹음 덮입힘).
- [ ] L4 웨이브폼 2분할 — 상단 기존 + 하단 음성녹음 웨이브폼.
- [ ] L5 마이크 스페셜 버튼 색상 역할: **빨강=음성인식(기존) / 노랑=대본녹음**,
      노랑 선택 시 즉시 대본 모드 진입.
- [ ] L6 자유 위치 녹음 — 원하는 위치에 녹음, 클립 사이 빈 오디오 세그먼트 자동
      생성(연속 녹음 강제 없음). **리테이크 = 겹치는 구간 덮어쓰기**(undo 복구).
- [ ] L7 에셋 저장 — 대본 텍스트 파일 + 음성 세그먼트 전용 폴더. 녹음 전체는
      **타임라인 정렬(빈 구간 무음 포함) 단일 오디오 파일**로 저장.
- [ ] L8 대본모드 자동자막 — 겹침 오류 자막 **빨간색 표시**, 해소는 사용자 몫
      (기존 overlap 감지 체계 재사용).
- [ ] L9 M(시작시간 리플)과 연동 — 대본 모드 핵심 편집 수단.

### L-UX — 5건 전부 오너 채택 확정 (2026-07-15, 정식 요구사항으로 승격)
1. **텔레프롬프터 하이라이트**: 녹음 중 현재 대본 줄 자동 하이라이트+스크롤.
2. **줄 단위 punch-in**: 대본 줄 탭 → 그 줄부터 녹음 시작, 같은 줄 재탭 =
   리테이크(덮어쓰기 규칙과 결합) — "중간만 녹음"의 가장 쉬운 진입.
3. **3-2-1 카운트다운 + 침묵 자동 정지**: 손이 마이크 버튼에 묶이지 않게.
4. **녹음 직후 원터치 재생 확인** + 대본 줄에 녹음완료 체크마크(진행률 %).
5. **녹음 길이 자동 리플**: 녹음이 대본 예상 길이보다 길면 이후 자막 자동 밀기
   (M 토글 기본 on in 대본 모드).

## GROUP N — 내 목소리 TTS (대본 모드 연계, 조사 항목)
- [ ] N1 1차: **Apple Personal Voice**(iOS 17+) — 사용자 훈련 목소리를
      AVSpeechSynthesizer 권한으로 사용, 대본 모드 "미녹음 구간 내 목소리 합성".
      한국어 지원 여부 기기 확인(Dex).
- [ ] N2 2차 조사: 오픈라이선스 클로닝 TTS 온디바이스 실현성 —
      CosyVoice2(Apache-2.0)/OpenVoice v2(MIT)/GPT-SoVITS(MIT)만 후보.
      XTTS-v2/F5/Fish/ChatTTS 가중치는 비상업 라이선스라 배제.
- [ ] L10 위 L-UX 1~5를 정식 요구사항으로 구현: 텔레프롬프터 하이라이트 /
      줄 단위 punch-in(줄 탭=그 위치 녹음, 재탭=리테이크 덮어쓰기) /
      3-2-1 카운트다운+침묵 자동정지 / 원터치 재생+줄별 체크마크·진행률 /
      녹음 길이 자동 리플(대본 모드 M 토글 기본 on).

## GROUP N 확장 — TTS 기능 7종 전부 채택 (2026-07-15 오너 확정)
- 보이스 소스 확정: **Personal Voice 우선 + 시스템 보이스 폴백**(미훈련 사용자는
  "설정에서 15분 훈련" 안내, 그전까지 시스템 보이스로 동작 — 기능 차단 없음).
- [ ] N3 (A) 미녹음 구간 자동 채움 — 하이브리드 대본 모드에서 "나머지 채우기"
      원탭 → 미녹음 줄을 합성해 빈 오디오 세그먼트에 삽입.
- [ ] N4 (B) 자막→다국어 더빙 — 기구현 Translation + TTS로 외국어 보이스오버
      트랙 생성(다국어 버전 수출).
- [ ] N5 (C) 편집 중 프리뷰 낭독 — 세그먼트 길게 누르면 TTS 낭독(타이밍 리허설).
- [ ] N6 (D) 전체 TTS 더빙 트랙 — 무녹음 100% 모드(대본 전체 일괄 합성).
- [ ] N7 (E) 화자별 보이스 — 화자분리(J) 연동, 화자마다 다른 보이스 배정.
- [ ] N8 (F) 자막 길이 맞춤 속도 — duration에 합성 속도 자동 조정(한도 내),
      초과 시 빨간 표시로 수정 유도.
- [ ] N9 (G) 합성 결과 하단 웨이브폼 표시 — 색 구분(육성 vs 합성), 탭해서
      재녹음 교체 가능.

## GROUP L 확장 2 — 무음 컷 (lora/dl 기반, S1~S4 전부 채택)
- [ ] L11 대본 녹음 무음 공백 자동 컷+이어붙임 — lora/dl 정책 기반 "적당히" 판단.
- [ ] L12 (S1) 컷 기준 개인화 학습 — 사용자의 수동 컷/보존 무음 길이를 lora/dl로
      학습(호흡 보존 등 내 스타일 수렴).
- [ ] L13 (S2) 컷 미리보기 — 웨이브폼 빗금 표시 + 개별 해제 + 일괄 적용,
      자막 타이밍은 M 리플 자동 추종.
- [ ] L14 (S3) NG 리테이크 자동 정리 — 같은 줄 반복 낭독 시 마지막 테이크만
      남기고 앞 NG 자동 컷 후보 표시(덮어쓰기 리테이크와 별도, 연속 녹음용).
- [ ] L15 (S4) 세그먼트 볼륨 정규화 — 이어붙임 시 세그먼트별 자동 정규화.

## GROUP N 확장 2 — TTS 추가 (T1~T4 전부 채택)
- [ ] N10 (T1) 발음 교정 사전 — 고유명사 발음 등록(단어교정노트 UI 패턴 재사용),
      전 합성에 적용.
- [ ] N11 (T2) 문장부호 억양 — ?/!/… 기반 자동 억양.
- [ ] N12 (T3) Batch Studio 일괄 더빙 — 큐테이블 "더빙 생성" 체크(다국어 포함).
- [ ] N13 (T4) 합성 길이 기반 자막 타이밍 재보정 — lora/dl 추정 타이밍의 보정
      실측치로 TTS 길이 활용(합성 미사용자도 혜택).

## GROUP O — Canvas·조정 메뉴 정리 (2026-07-15 결정 확정)
- [ ] O1 Canvas 메뉴 = **비율 메뉴만** 잔존. 해상도/프레임은 **최고 클립 기준
      자동 고정 + 클립 추가 시 자동 상향 갱신**(상태메시지 알림).
- [x] O2 (✅구현완료 7f67edad4, ⚠️순수 zIndex 불가→PreferenceKey suppress 방식, Dex검증대기) 자막 미리보기 위젯이 canvas 설정을 가림 → **canvas 설정 z-order를
      앞으로**(미리보기 위젯 위).
- [ ] O3 조정 메뉴 이동 = **직선만** — 드래그 시작 방향(수평/수직 큰 쪽)으로
      자동 축 잠금, 대각선 불가.
- [ ] O4 **중앙 스냅** — 수평/수직 중앙 근접 시 노란 가이드라인 표시 + 햅틱
      스냅.

## GROUP P — 마커 표시 강화 (2026-07-15 결정 확정)
- [ ] P1 마커 색상 = **빨강** 통일.
- [ ] P2 자막에디터 행 오른쪽에 **깃발 아이콘** — 판정: 마커 프레임이 자막
      start~end **구간 내 포함**이면 표시, 복수 마커면 깃발 1개+개수 배지.
- [ ] P3 깃발 탭 = **마커 위치로 플레이헤드 점프**(북마크 사용성).
- [ ] P4 마커 삭제 진입 — 깃발 **길게 누름** = 마커 삭제 메뉴(탭=점프 유지);
      자막 행 꾹 누름 컨텍스트 메뉴에도 마커 있으면 "마커 삭제" 항목 추가.
- [ ] P5 마커 추가 — **타임라인 플레이헤드 노브(초록콩) 꾹 누름** = 현재
      플레이헤드 위치에 빨간 마커 추가.
- [ ] P6 마커 아이콘 = **체커깃발(checkered flag)로 전부 통일** — 타임라인 마커
      표시·에디터 행 깃발(P2)·삭제 메뉴 아이콘 모두 동일 체커깃발(SF Symbol
      `flag.checkered` 계열), 색상은 P1 빨강 유지.

## GROUP R — 음성인식 향상 8종 (2026-07-15 전부 채택)
- [ ] R1 단어장 프롬프트 주입 — 단어교정노트 고유명사를 whisper 초기 프롬프트로
      (기존 교정노트 자산 재사용, KPD 강추).
- [ ] R2 무음 환각 필터 — VAD 음성구간과 대조해 무음 구간 유령 자막 자동 제거.
- [ ] R3 이중 패스 재인식 — 터보 전체 → 저신뢰 세그먼트만 large 재인식.
- [ ] R4 언어 고정 힌트 — 프로젝트 언어 명시 설정(자동감지 오판 방지),
      Batch Studio 큐에 상속.
- [ ] R5 저신뢰 단어 하이라이트 — 에디터에서 회색/점선 표시로 집중 검토.
- [ ] R6 세그먼트 부분 재인식 — 꾹 누름 "재인식", 해당 구간만 재실행.
- [ ] R7 오인식 패턴 학습 — 반복 교정을 lora/dl로 학습해 자동 교정 제안 강화
      (교정노트 학습 루프 확장).
- [ ] R8 녹음 품질 실시간 경고 — 클리핑/저볼륨/소음 감지 시 마이크 아이콘 경고.

## GROUP P 확장 — 플레이헤드 노브 팝업 (P5 대체, AISS 참고)
- [ ] P5' 초록콩(플레이헤드 노브) 꾹 누름 = **팝업 메뉴**: ①마커 추가/삭제
      ②여기서부터 자막 재인식 ③여기서부터 클립 경계 재인식 ④여기서부터 VAD
      재인식 — "여기서부터"는 현 플레이헤드 이후 구간만 재실행(R6 부분 재인식과
      엔진 공유).
- [ ] P7 마커 스냅 — "<<"/">>" 이동 시 마커 프레임에도 스냅(자막 경계와 동급
      스냅 후보).

## GROUP Q — 앱 확장 8종 (2026-07-15 전부 채택)
- [ ] Q1 자막 텍스트 검색 — 검색바 + 매칭 목록 + 탭 점프 (1,000개 규모 필수).
- [ ] Q2 유튜브 챕터 내보내기 — 마커 기반 "0:00 인트로" 형식 텍스트 복사.
- [ ] Q3 9:16 쇼츠 자동 변환 — 세로 크롭 + 자막 자동 재배치 동시 수출.
- [ ] Q4 자막 스타일 프리셋 — 스타일 세트 저장/원탭 적용.
- [ ] Q5 오디오 더킹 — 발화 구간 배경음악 자동 감쇠(보이스오버 연계).
- [ ] Q6 용어집 기반 번역 일관성 — 발음사전(N10)과 짝, 전 자막 일관 적용.
- [ ] Q7 외장 키보드 단축키 커스텀 — 스페셜 버튼과 동일 카탈로그 재배치.
- [ ] Q8 iCloud 프로젝트 동기화 — 기기 전환(iPad↔iPhone).

## GROUP S — 종료 시 Encoder 창 잔존 버그 (원인 규명됨, 수정 대기)
- [x] S1 (✅구현완료 00340a24c, Dex검증대기) 증상: 종료 누르면 "Taption Encoder"가 화면 옆(Slide Over/Split 위치)에
      남음. **원인 진단**(`AppExitController.swift:16-38`):
      `requestHomeExit()`가 ①foreground 씬 하나만 destruction 요청 후
      ②`Darwin.exit(EXIT_SUCCESS)`로 프로세스 강제 종료(0.25s 타이머 포함).
      `UIApplicationSupportsMultipleScenes=true`라 두 번째 씬(인코딩/익스포트
      상태 창)이 살아있으면 destruction 완료 전에 exit()가 프로세스를 죽여
      iPadOS 창 관리가 전환 중간에 끊김 → 잔존 씬 스냅샷이 화면 옆에 남거나
      복원 재실행됨. `Darwin.exit`는 애플 가이드라인 위반(심사 리스크)이기도 함.
- [x] S2 (✅구현완료 00340a24c, Dex검증대기) 수정 방향: Darwin.exit 제거, **모든** connectedScenes의 세션을
      destruction 요청(포그라운드 1개만이 아니라), 강제 종료 대신 iOS 정상
      suspend에 맡김. 기기 검증: 종료 후 앱 스위처/사이드에 잔존 창 0,
      멀티씬 열린 상태에서도 동일.
- [ ] P8 마커 메모 — **타임라인 마커 탭 = 메모 팝업**(빈 메모면 즉시 입력),
      노브 팝업(P5')에도 "메모" 항목. 메모는 에셋에 별도 저장
      (`marker-notes.json` 등). 역할 분리: 에디터 깃발 탭=점프(P3) /
      타임라인 마커 탭=메모.

## GROUP T — 프로젝트 저장 구조 전환 (결정 확정)
- [ ] T1 **문서 패키지(번들)** 전환 — .fcpbundle 방식: 내부는 폴더
      (fcpxml/srt/assets: VAD·마커메모·대본txt·녹음오디오·이모지 등) 유지,
      Files에서는 단일 파일로 취급(드래그/공유/삭제 통짜). 증분 저장 유지,
      속파일 실수 훼손 방지. 기존 느슨한 폴더 프로젝트는 열 때 마이그레이션.

## GROUP U — plan.md(오케스트레이터 P0~P4) 분석 결과 (2026-07-15)
위치: `.agents/orchestrator/plan.md`. 소스 문서 검증 결과 **대부분 이미 완료되었거나
다른 레인으로 대체됨**:
- [x] U-P0 Fresh Baseline — **완료·대체**: 35케이스 지연 매트릭스(01.02.51),
      cold-p95 시리즈, C101/C102 proof가 이미 더 정밀한 baseline.
- [x] U-P1/P4 Packet/Cache/Allocation — **대부분 완료**: silence-row 할당 제거,
      StaticSurfaceCache, retained render window, dense reducer, D1 splice,
      snapshot dead-dict 제거, 상호작용 per-tick 2건 등으로 흡수.
- [x] U-P2/P4 Metal Drawable/Cadence — **해당 없음**: 현 아키텍처는 SwiftUI
      Canvas+dense reducer 계열로 진화(코드에 Metal drawable 파이프라인 부재),
      cadence는 source-FPS observer cap(f036b132a)으로 대체 해결.
- [x] U-전제 — implementation_plan.md는 06-28에 archive_legacy로 이동,
      optimize.md는 "액션아이템 추가 금지" 참조 문서로 전환 — plan.md의 문서
      전제 자체가 stale.
- [ ] U1 잔여: **P3 진단 오버헤드 잔여 오디트** — signature-dedup/샘플링이 없는
      hot-path 반복 로그 전수 색출(스킴 유지, sampling/lazy payload만) —
      steady-state 로깅 비용 감소. KPD device-free 가능.
- [ ] U2 잔여: plan.md 폐기 처리 — 위 분석 결과를 반영해 orchestrator plan.md를
      완료 표기/아카이브(오너 확인 후).

## 전체 큐 운영 결정 (2026-07-15 오너 확정 4건)
1. **실행 순서 재편 — 버그·소형 먼저**: 배치①' = S(종료버그)+P(마커)+O(캔버스)
   +B(룰러/설정/자동저장)+기존①(줌박스/룰러점눈금) → 이후 ②③(Batch Studio)
   → ⑨(I 클립) → 나머지.
2. **Dex 검증 = 배치 1개당 1회** (즉시 이관, 작은 회귀 범위).
3. **1차 릴리즈 = 현재 안정 기능 + 버그픽스만** — 신규 대형(Batch Studio/대본/
   TTS)은 Feature Registry 플래그 off 탑재 후 순차 오픈. D2 인벤토리는 이 기준.
4. **KPD 구현+조사 병렬** — 배치 구현 중 D2/N2/J1/U1 조사문서 병행.

## GROUP V — 프로젝트 브라우저 개선 (결정 확정, 배치①'에 편입)
- [ ] V1 프로젝트 카드 길게 누름 = 컨텍스트 메뉴 **[이름 변경 / 복제 / 삭제]**
      (삭제는 빨강+확인 팝업, 복제는 번들(T1) 폴더 복사).
- [x] V2 (✅구현완료 1c834ebf1, Dex검증대기) 프로젝트 열기 팝업 스타일을 전체 팝업 스타일과 통일 — **배치①'에서
      즉시**(V1과 같은 파일), 전역 통일(K)은 예정대로 별도 전수 적용.

## 브랜치 체계 (2026-07-15 오너 확정)
- **main** = 기준점(Phase 1: 패치·버그만 직행). 페이즈 완료 시 Dex가 흡수.
- **action-item** = 이 문서·개발문서·Dex 조율 전용 브랜치. **페이즈 완료
  시점마다 문서도 main에 주기 반영**(Dex 머지에 동승).
- **phase1 ~ phase15** = 페이즈별 전용 브랜치, 딱 그 기능만. 검증 후 main 흡수.
  - **2026-07-16: phase2~15 전부 사전 생성 완료**(origin/main `c056cc8de`
    기준, origin push). phase1은 기존 생성분.
  - ⚠️ 사전 생성 브랜치는 생성 시점 main 기준이므로, **각 페이즈 실제 착수 시
    최신 main으로 rebase 후 작업**(선행 페이즈 머지분 반영). 병렬 브랜치 sprawl은
    land 전 dedup 원칙 유지(blanket 삭제 금지).
  - 참고: 실제 구현 세션은 자체 worktree 브랜치(예 phase1 구현은
    `claude/wonderful-heyrovsky-1bf1f3`)에서 진행 후 해당 phaseN/ main으로 정리
    가능 — phaseN 브랜치는 페이즈 통합·추적 기준점.
- 병렬 정책: **겹치지 않는 기능(파일 표면 비충돌)은 페이즈 병렬 허용**.
- 기존 브랜치 재배치: launch-editing-responsiveness(런치 GB해싱 제거)와
  playback-boundary-hitch(재생 경계 멈칫 제거)는 **버그·수정 성격 → Phase 1**로
  통합해 Dex 검증·main 흡수. batch-studio의 문서 이력은 action-item 브랜치로
  승계(VAD 에셋 코드 78bc011c9는 Phase 10 분기 시 재사용).

## 2026-07-16 오너 지시 — 광고 코드 전부 삭제 (유료·무광고)
앱=유료·무광고 → 광고 관련 코드 완전 삭제(phase15 세션에 위임, origin/phase15).
- 참고: 광고는 이미 런타임 게이트 OFF + GoogleMobileAds/UMP SDK 미링크(기능상 무광고). 이번은 게이트 코드 완전 삭제 클린업.
- 삭제 대상: Monetization/AdMob*·Live*AdCoordinator·RemoveAdsStoreKit·RemoveAds.storekit·AdMobHomeBannerView·CVM+Ads·CVM+ExportAdGate·AdMobAdapterTests(전용 파일) + 참조 편집 ~15파일(Monetization state/export gate/UI/copy/ATT-UMP).
- 가드레일: **paid-upfront 판매는 유지**(광고만 제거)·export 항상 진행·dangling 0·회귀락(광고 API 부재 assert).
- 검증: Dex 실기기(release-config에서 광고 미표시 + 유료 플로우·export 정상). phase15 스코프.

## 2026-07-16 phase2 전 항목 완결 (self-verify PASS) — origin/phase2 46ca0d491
P전체·V1·O1/O3/O4·B1/B2·M·A1·P5'·B3 + V1 데이터무결성 UITest(식별자+rename 에셋 assert) +
B3 SerialAutosaveCoalescingState 단위테스트. KPD 자체검증 PASS. **Dex 전체 검증 요청 발행.**
ad-deletion은 phase15 소유(phase2 스탠드다운). Save-As 보존은 대표님 결정 대기.
