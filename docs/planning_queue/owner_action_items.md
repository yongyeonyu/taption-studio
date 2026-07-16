# owner_action_items.md — 대표님 액션/결정/테스트 항목

## 목적·규칙
- KPD가 페이즈별 결과를 자체 검증하면서 **대표님이 직접 결정/테스트/수행해야 하는
  항목**을 여기에 상세히 남긴다.
- **하드 규칙(2026-07-16 오너 확정)**: 해당 페이즈에 **미해결 대표님 항목이 있으면
  그 페이즈는 main에 절대 머지하지 않는다.** (KPD 자체검증 PASS + Dex iPad 검증
  PASS + 대표님 항목 0 → 그때만 머지.)
- 상태: ⬜ 미해결 / ✅ 해결. 결정은 여기 또는 채팅으로 주시면 KPD가 반영.

---

## Phase 1 (origin/phase1) — ⚠️ Dex 검증 FAIL, 수정 중

**2026-07-16 Dex iPad 검증**: V2 팝업 PASS ✓ / **S·O2 실기기 FAIL** → 수정 세션 전달함.
- O2: suppress가 실기기 미작동(PreferenceKey 전파 실패) → Dex 지침대로 재구현 중.
  아래 A/B/C 결정은 **suppress가 실제 동작한 뒤** 판단(지금은 불필요).
- S: 아래 [결정] 참조.

### ⬜ [결정] S — "Exit=Home 복귀" 실현성 (신규, 우선)
- Dex 실기기 결과: Exit 후 앱이 전경에 그대로 남음(Home 복귀 실패). iOS는 **앱이
  스스로 백그라운드/Home으로 가는 공개 API가 없음**(Darwin.exit·private API는 심사
  리스크로 금지). 수정 세션이 공개 API로 닫히는지 시도 중이나, 원천 불가일 가능성.
- 불가 시 택1(대표님): (A) Exit 버튼 **제거/숨김**(iOS 표준 = 홈 제스처로 나감) /
  (B) Exit를 "보조 씬만 정리 + 안내"로 축소 / (C) 다른 UX. → 수정 세션 회신 후 확정.

### ⬜ [결정·보류] O2 — canvas 설정 팝오버 표시 시 위젯 거동
- **무엇**: 원 스펙은 "canvas 설정을 자막 미리보기 위젯 **위로**(z-order)"였습니다.
  코드 구조상 순수 z-order로는 불가함이 확인됐습니다(설정 팝오버는 비디오 패널
  내부 로컬 zIndex, 미리보기 위젯은 위젯 호스트 **전역 .overlay**라 패널 내부
  어떤 zIndex로도 못 덮음). 구현 세션은 대안으로 **팝오버가 열려 있는 동안
  time/frame+자막 미리보기 위젯 행을 숨기는(suppress)** 방식을 채택했습니다.
- **부작용**: 팝오버가 열리면 위젯 행이 **겹치든 안 겹치든** 잠깐 사라집니다.
- **결정 필요(택1)**:
  - **(A)** suppress 그대로 수용(가장 단순, 현재 구현). → 승인 시 phase1 머지 진행.
  - **(B)** "겹칠 때만 숨김"으로 개선 요구(anchor 교차판정 추가 — 구현 세션에
    후속 지시). 더 정교하나 작업 추가.
  - **(C)** 다른 방식 지정.
- **KPD 의견**: 팝오버는 짧은 상호작용이고 (A)가 사용자 체감상 무난하다고 판단하나,
  최종 판단은 대표님. (B)면 phase5 이전이라도 즉시 후속 지시 가능.
- 커밋 `ab59625e6`(rebase 후; 구 `7f67edad4`). 이 결정 전까지 **phase1 main 머지 보류**.

### ⬜ [테스트] O2 — 기기 육안 확인 (Dex 병행)
- iPad에서 canvas 설정 팝오버 열 때: ①설정 전 항목 탭 가능(안 가림) ②위젯 사라짐이
  어색하지 않은지 ③재생헤드 라인/슬라이스 그립과 팝오버 겹침 없는지.
- 자동화 테스트 부재 항목 → KPD가 O2 UITest 케이스 추가 예정(Dex TEST_CHANGE).

> V2(팝업 스타일)는 Dex iPad PASS — 문제 없음. S는 위 [결정]으로 승격됨.

---

## Phase 3 (origin/phase3, 221b598eb) — 자체검증 ✅, 대표님 결정 2건 + Dex 마운트

KPD 자체검증: A5 가위 tint(라이브)·Q7 단축키(라이브·기존 단축키 불변 보존)·A4
카탈로그/뷰(완성·테스트 40개) 전부 PASS. 아래 미해결 시 phase3 머지 금지.

### ⬜ [결정] 올가미(#9) 버튼 동작
- freeform lasso 제스처 진입점이 코드에 없어 현재 **무동작(no-op)**. 택1:
  - (A) v1에선 카탈로그에서 **제외/숨김**(가장 단순, KPD 추천)
  - (B) 전용 제스처모드 진입 interaction 정의해 배선(추가 작업)
  - (C) 기존 멀티선택 팝업(SubtitleSelectionActionPopupView)에 임시 연결

### ⬜ [결정] ABC(#11) 영어 번역 버튼 동작
- 단일 트리거 closure가 없어 현재 **무동작**. 택1:
  - (A) v1 제외/숨김(KPD 추천 — 번역은 SubtitleLearningHostView 경로가 정본)
  - (B) ContentView→EditorCanvasView에 onPrepareEnglishTranslation closure 추가 배선

### ⬜ [확인] 가나다(#10) 해석
- 계획서 "UITextChecker 스테이지" 대신 프로덕션 배선 경로 `onApplyWordCorrections(nil)`
  (교정노트 적용)로 라이브 배선("기구현 호출, 재구현 금지" 준수). 이 해석 수용?

### ⬜ [Dex 태스크] 레일·팔레트 마운트
- Rail/PaletteView 완성·테스트됐으나 **하단 메뉴바 미마운트**(4개 Phase-2 충돌 파일
  스레딩 필요). **Phase 2 land 후 Dex가 마운트**(120Hz·레이아웃 육안). 마운트 전
  A4 버튼 UI는 미노출.

---

## Phase 6 (origin/phase6, 0c6a473c1) — F1만 부분 완료, 자체검증 ✅

KPD 자체검증: F1 런치마크 = 진짜 벡터 PDF(3색 그라디언트 캡슐 바 + "Taption"
워드마크), Info.plist UILaunchScreen 배선, 테스트(LaunchScreenConfigurationTests)
동봉. 스코프 준수·PASS. 생성 스크립트는 docs/design(앱 미컴파일).

### ⬜ [승인] F1 런치마크 디자인 육안
- 브랜딩 에셋이라 대표님 승인 필요. 미리보기: `docs/design/launch_mark/LaunchMark_preview.png`.
- OK면 phase6 F1 부분은 승인. (Dex가 기기에서 중앙 배치·다크 배경 대비 확인.)

### ⬜ [결정] C1 — 다크 테마 색상 (phase6 리서치 완료, 확정 전 palette 미적용)
스와치 PNG는 오너 세션에 직접 전달됨. 상세: `docs/design/theme/C1_palette_proposal.md`.
- **결정 1 — BASE 톤**(4테마 공용): (A) Warm Graphite/Claude톤 `#1B1A18` (추천) /
  (B) Neutral Graphite `#1C1D1F` / (C) Cool Slate/Tokyo `#1A1B26`.
- **결정 2 — accent 세트**: ① Tokyo 비비드 / ② One Dark 뮤트 / ③ Catppuccin 파스텔
  (파랑/주황/초록/노랑 4테마 공용 셰이드 세트).
- **phase6 추천**: **Base A + Set ①** → Blue `#7AA2F7`/Orange `#FF9E64`/Green
  `#9ECE6A`/Yellow `#E0AF68`. 확정 예: "Base A, Set①" 또는 테마별 믹스.
- 확정 주시면 phase6이 EditorChromePalette 확장 + 테마 설정 UI 착수.

> K1 토큰 통일: 오디트만 완료(read-only), phase2/3 land 후 교체 착수.

---

## Phase 7 (origin/phase7, 15bd1d660) — 자체검증 ✅, 대표님 결정 1건 (D2)

KPD 자체검증: D1 Feature Registry(릴리즈-트레인 게이트, UI만 가드)·U1 로깅 스로틀·
G1 XCUI 실터치 매트릭스 전부 PASS·테스트 동봉. 스코프 준수.

### ⬜ [결정] D2 — 1차 릴리즈 기능 disable
- 인벤토리 결과: `.release` 빌드가 베타툴(대본/FCP·Luma/번인/화자설정 등)을 **이미
  전부 숨김**. Batch Studio/TTS는 미구현. 따라서 실질 disable 대상은 **Subtitle
  Learning 하나**(최근 추가 대형인데 베타 게이트 미해당 → 릴리즈 노출 중).
- **결정 1**: Subtitle Learning을 1차 릴리즈에서 **OFF**? (phase7 추천: OFF — "안정+
  버그픽스만" 기준)
- **결정 2**(OFF면 범위): (a) **UI 진입점만 숨김**(코드·백그라운드 유지, 기본 제안) /
  (b) 백그라운드 정책·인식후 자동교정(SubtitleLearningRuntime)까지 정지.
- 확정 시 `FeatureAvailability.enabledFeatures(on:.publicRelease)`에서 `.subtitleLearning`
  제거 한 줄. 상세: `docs/planning_queue/d2_feature_inventory_disable_proposal.md`.

---

## Phase 2 — 자체검증 ✅(9건), 대표님 설계/결정 3건 (구현 보류)

KPD 자체검증: P1/P2/P3/P4/P6/P7 마커, B1 룰러점, B2 시간표시, M 리플, V1 카드메뉴
(rename/duplicate 매니페스트 asset경로 재작성+atomic write, 138줄 테스트), O1/O3/O4
캔버스 — 9건 전부 PASS·테스트 동봉·스코프 준수. P8은 기구현 확인. ⚠️ 결과물이 아직
origin/phase2 미push(자동 브랜치에만) → phase2 세션에 push 요청함.

### ⬜ [설계] B3 즉각 자동저장 — "승격" 정의 (중요)
- 현재: `scheduleAutosaveBackupIfNeeded`가 30s 디바운스로 **Caches**(비-durable) 백업.
- 오너 스펙 "백업스토어를 정식저장으로 승격"의 구현 확정 필요:
  (1) "승격" 대상 = **durable .fcpxml(Documents) 저장**이 맞나?
  (2) 매 편집 0.5s마다 **1000자막 FCPXML 전체쓰기**를 백그라운드 직렬큐로 흡수하는
      설계로 진행? (메인액터 스냅샷→off-main 직렬쓰기 리팩터 + 저장메뉴 제거 + 무표시).
- ⚠️ 데이터무결성·저장레이스·120Hz 민감 → 확정 후 phase2 세션이 이어서 구현.

### ⬜ [결정] P5' 노브 롱프레스 팝업
- 120Hz slice 제스처와 롱프레스 중재는 **기기검증만 판정 가능**(리스크). 또 핵심
  액션(마커 추가/삭제/메모)이 **룰러 제스처와 중복**(탭=추가/마커탭=메모/홀드=삭제).
- 택1: (A) 구현(LongPressGesture 분리) / (B) 룰러로 충분 → 제외/보류. (재인식 항목은
  R6 엔진 부재로 어차피 비활성=Phase 8.)

### ⬜ [결정] A1 밀도 스트립
- A1(a) 박스 크롬 최소폭·텍스트게이트는 **기구현 확인**. 신규 A1(b) 초저줌 FCP식
  밀도 스트립은 렌더 파이프라인 깊숙이+120Hz 민감(기기 프로파일링 필요).
- 택1: (A) 구현 / (B) 현행 coalescing(인접박스 병합)으로 충분 → 보류.

---

## 2026-07-16 오후 — 결정 업데이트 (해소 2 + 신규 3)

**✅ 해소**: phase6 **C1** = 오너 확정 "Base A + Set①" → phase6 구현·push(e5ad5ce11).
phase5 **I2** 트림 의미론 = 오너 "브리프대로 재작성" 확정 → 구현됨.

### ⬜ [결정·우선] phase1 S — Exit 의미 재정의 (공개 API로 Home 복귀 불가 확정)
- 수정 세션 판정: iOS는 앱이 스스로 Home 복귀하는 **공개 API 없음**(QA1561/HIG). 우회 금지.
- 택1: **(A)** Exit = "세컨더리 씬 전부 정리 + 앱 자체 홈화면 복귀"(인코더 잔존창 해결,
  마지막 씬은 앱 홈으로; iOS Home 복귀는 시스템 제스처에 위임, HIG·심사 안전) /
  **(B)** Exit 버튼 제거 / **(C)** 현행 유지(iPhone 무반응 버튼, 비권장).
- KPD·수정세션 추천: **A**. 결정 즉시 구현→Dex 재검증. (O2는 별개로 지금 재검증 중.)

### ⬜ [결정] phase10 Batch Studio — 배터리 ≤30% 정지 조건
- 현재: "충전 중이 아닐 때만 ≤30% 정지"(충전 시작 시 즉시정지 방지). 리터럴 "≤30% 항상
  정지"로 바꿀지. KPD 추천: **현행(충전 중 예외) 유지**.

### ⬜ [결정] phase11 J1 — 화자분리 모델 채택 (조사 완료)
- 1순위 **FluidAudio(Apache-2.0)**(순수 Swift+CoreML+ANE, WhisperKit 동형). 2순위
  sherpa-onnx. 비상업(Rev reverb) 제외. 문서 kpd_j1_diarization_model_candidates.
- 확정 3건: (1) FluidAudio 1순위 OK? (2) 다운로드=Taption 미러+pinned-checksum(권장) vs
  HF 자동 (3) NVIDIA Sortformer 배제(권장). KPD 추천 **(1)OK (2)미러 (3)배제**.
- 확정 전 J1 인프라·J2 착수 불가.

> phase6 cyan 스윕(~125)·K1 토큰 교체는 "phase2/3 land 후"(계획대로) — 별도 결정 아님.

---
*(phase5/8/9/10/11/12 자체검증은 대시보드=kpd_heartbeat 참조)*

## ✅ 2026-07-16 전 대표님 결정 확정 (위 ⬜ 전부 해소)
- phase1 **S** = (A) Exit 재정의(세컨더리 씬 정리 + 앱 자체 홈복귀) → **phase2 이관**.
- phase1 **O2** = 재작업 완료, Dex 재검증 중. A/B UX는 실동작 확인 후.
- phase2 **B3**=durable Documents 매0.5s 직렬큐(무표시) / **P5'**=구현 / **A1**=구현. → phase2 전달.
- phase3 **올가미·ABC**=둘 다 배선 / **가나다**=프로덕션 경로 현행. → phase3 전달.
- phase6 **C1**=Base A+Set①(구현됨) / **F1**=승인.
- phase7 **D2**=Subtitle Learning 1차 OFF(UI만). → phase7 전달.
- phase10 **배터리**=현행(충전 예외) 유지(변경 없음).
- phase11 **J1**=FluidAudio+Taption미러(pinned-checksum)+Sortformer배제. → phase11 전달(J1인프라+J2).
- 남은 비-객관식(phase15): 가격 티어·marketing/privacy URL·App Privacy 라벨 = 앱스토어 등록 시점.

## phase1 세션 정리 (오너 지시)
- phase1 코어(V2 PASS/O2 재작업/줌 펜스 PASS)=origin/phase1 존치 → Dex 검증·머지 계속.
- 남은 S=phase2 이관. 줌 후속 레버=Dex 최적화 레인.
- phase1 구현 세션(local_5dc377ac) **보관(archived)** 완료.

## 정정 2026-07-16T03:45Z — phase1 S는 phase1에서 완결(phase2 이관 취소)
S(옵션 A: 호스팅 씬 유지 + 세컨더리 씬만 destruction)는 phase1 세션이 아카이브 직전
완료·push(origin/phase1 `bea986558`, 단위테스트 5건). → **phase2 S 이관 취소**.
phase1 남은 것 = **실기기 O2 + S 검증**(O2 재검증: 시뮬 PASS / physical OPEN).
phase1 코어 = V2 PASS · 줌펜스 PASS · O2(시뮬PASS/실기OPEN) · S 완료. 대표님 최종 리뷰 대상.

## ✅ 2026-07-16T03:41Z — phase1 O2 물리 PASS (A/B 자동 해소)
Dex 연결 iPad O2 물리 UITest **1/1 PASS**(Apply All 실탭→패널종료→위젯 복원, 고정버튼
노출 확인, v295). 이전 timeout은 일시적 XCTest handshake 문제(해소). **suppress 방식이
실기기 정상동작 = O2 (A)수용으로 확정.** phase1 O2 대표님 항목 **해소**.
남은 phase1 물리: **S Exit 거동 시각확인**(iPhone Exit→앱 홈 유지·잔존창0 / 편집중 Exit→앱 홈 / iPad 멀티씬 보조창 소멸). S 코드·단위테스트는 완료.

## ✅ 2026-07-16T04:00Z — phase1 전 항목 기기검증 완료 (머지 준비)
Dex: **S physical 7/7 PASS** + O2 물리 1/1 PASS + V2 PASS + 줌펜스 PASS. → phase1 4중 게이트
전부 충족 = **머지 준비 완료**(대표님 최종 리뷰 후 머지+브랜치 삭제). 편집중 Exit→앱 홈 복귀는
S(옵션A)에 구현·기기검증됨(exitEditorSession 유지). 머지 시 V1/V2 SharedEditorHomeViews 충돌 both-keep.
phase2: A1·P5' self-verify PASS(→Dex). **B3는 광고삭제 지시로 언블록**(광고 게이트 소멸 → durable
자동저장 우회 우려 해소; SRT export/공유는 별도 유지). phase2 세션 B3 재개 중.

## 2026-07-16T04:30Z 광고삭제 분업 확정 + Save-As 결정
- **광고삭제 = phase15 소유**(dedup): 오너가 phase2에도 직접 지시해 중복 → phase2 스탠드다운,
  phase15가 phase2의 완전 매핑(2레버·gut-not-delete·6단계)으로 실행. phase2=editor만(곧 리뷰·닫음).
- 참고: 앱 이미 유료·무광고+SDK 미링크 → 삭제=dead-code 정리·런타임 무변경.

### ⬜ [결정] 광고삭제 시 SRT "Save As" 보존
- SRT "Save vs Save As" 선택지가 **광고게이트 뷰(ExportAdGatePlaceholderView)에만** 존재 →
  게이트 제거 시 Save-As 소실.
- (A, 추천) 별도 **비광고 다이얼로그로 Save-As 보존**(기능 유실 방지) / (B) Save만, Save-As 제거.

## 2026-07-16T04:50Z 광고삭제 완료(phase15 7ae3e695e) + 후속 2건
### ⬜ [결정·중요] 삭제된 export/save 테스트 재작성
- 광고삭제 시 ContentViewModelTests+Monetization(55개) 삭제 — 대부분 광고/구매(삭제기능)이나
  그 중 **direct-save/autosave/saveAs/FCPXML·Luma export VM 테스트 ~30개**가 광고게이트 2스텝에
  얽혀 함께 삭제됨(blind 재작성 리스크). **무광고 direct-save 기준 재작성 권장**(export/save 커버리지 복구).
  → 승인 시 phase15/Dex가 재작성. (A,추천) 재작성 / (B) 현행 유지(커버리지 손실 수용).
### ⬜ [확인] Save-As 보존 (앞 Save-As 결정과 연결)
- Save-As가 광고게이트 뷰에만 존재했음 → 광고게이트 삭제로 소실 가능. 앞 결정(A=별도 다이얼로그
  보존) 반영 여부 확인 필요. 소실됐으면 phase15가 비광고 Save-As 다이얼로그 복구.

## ✅ 2026-07-16 Save-As 해소 (phase15 27fcf6187, 옵션 A 구현)
Save/Save-As를 비광고 confirmationDialog로 복구(Save=제자리 / Save As=새 번호 export,
requestSRTSaveAs 추가, 라우팅 테스트). 대표님 추천 (A) 그대로 → **Save-As 결정 해소**.
남은 것: **export/save VM 테스트 ~30개 재작성**은 아직 열림(위 Save/Save-As 라우팅 테스트로
일부만 커버). (A,추천)전면 재작성 / (B)수용 — 대표님 확정 필요.

## 정정 2026-07-16 — Save-As는 "보존"이 아니라 "신규 추가"였음
phase15 재확인: SRT Save-As는 **광고게이트(무료티어) 뷰에만** 존재. 유료(paidUpfrontActive)에선
shouldShowAd=false라 **원래도 Save 직행** → **유료 릴리즈엔 Save-As가 원래 없었음**(삭제 회귀 아님).
phase15가 내 플래그로 Save-As를 **새 유료 기능으로 추가**(비광고 다이얼로그+requestSRTSaveAs+테스트, 27fcf6187).
### ⬜ [결정] Save-As 신규 기능 여부·UX
- (A) 추가 유지 + UX: 매 저장 시 다이얼로그(Save/Save As/Cancel) — phase15 현 구현.
- (B) 추가 유지 + UX: 기본 Save 직행 + Save As는 별도 버튼/롱프레스.
- (C) 추가 안 함(원래 유료 동작=Save 직행으로 되돌림). 
- KPD 의견: 원래 없던 기능이니 대표님 선호대로. 유지하면 (B)가 방해 적음.

---
## 📌 미해결 요약 (2026-07-16, 정본) — 위 개별 ⬜ 마크는 stale(미갱신)
**dev/기능 결정 = 전부 해소.** (S·O2·올가미·ABC·가나다·F1·C1·D2·P5'·A1·B3·배터리·J1
= ✅블록 반영 / Save-As=제거 확정 / export·save 테스트=재작성 확정.)

**남은 대표님 항목 = phase15 릴리즈 값 3건뿐**(객관식 아님·앱스토어 등록 시점, 지금 급하지 않음):
1. 가격 티어(App Store Connect 실제 숫자) — 코드엔 "Paid upfront"까지만.
2. marketing/support/privacy URL(Notion) 라이브 확인.
3. App Privacy "Data Not Collected" 라벨 최종 승인.

그 외: phase13(대본모드 L-UX)·phase14(TTS N계열)는 **보류 중**이라, 착수 시 각 결정이
새로 생김(지금은 없음).

## ✅ 2026-07-16 phase15 오너 결정 2건 구현 완료 (775285026)
- Save-As **제거**(직행 저장, 원래 유료 동작) ✓ / export·save VM 테스트 **재작성**
  (ContentViewModelTests+SaveExport 653줄: direct save·autosave·FCPXML·Luma·voice-script·
  exitEditorSession 커버) ✓. → **phase15 완결**(광고 전면삭제+Save-As제거+테스트복구).
  KPD 자체검증 PASS. Dex release-config 검증 대기.

## ✅ 2026-07-16T05:29 phase1 전 항목 기기검증 완료 — MERGE_READY
Dex: iPad 멀티씬 S physical PASS(05:29, fix 19c3f77d6). → phase1 = V2·O2(물리)·줌·S(iPhone+iPad멀티씬)
전부 PASS + 4중 게이트 충족 = **머지 준비 완료**. 대표님 최종 리뷰 후 머지+브랜치 삭제.
(머지 시 phase2 V1과 SharedEditorHomeViews both-keep.) Dex는 phase2·phase15 검증으로 진행.
