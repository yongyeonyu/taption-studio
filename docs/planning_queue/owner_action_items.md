# owner_action_items.md — 대표님 액션/결정/테스트 항목

## 목적·규칙
- KPD가 페이즈별 결과를 자체 검증하면서 **대표님이 직접 결정/테스트/수행해야 하는
  항목**을 여기에 상세히 남긴다.
- **하드 규칙(2026-07-16 오너 확정)**: 해당 페이즈에 **미해결 대표님 항목이 있으면
  그 페이즈는 main에 절대 머지하지 않는다.** (KPD 자체검증 PASS + Dex iPad 검증
  PASS + 대표님 항목 0 → 그때만 머지.)
- 상태: ⬜ 미해결 / ✅ 해결. 결정은 여기 또는 채팅으로 주시면 KPD가 반영.

---

## Phase 1 (origin/phase1) — ⚠️ 머지 보류 중 (대표님 결정 1건)

### ⬜ [결정] O2 — canvas 설정 팝오버 표시 시 위젯 거동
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

> S(종료버그)·V2(팝업 스타일)는 대표님 결정 항목 없음 — 자동화/기존 UITest 커버,
> Dex iPad 검증만 남음.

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

### (진행중, 아직 항목 아님)
- C1 테마: phase6 세션이 웹리서치 후 **테마별 색상 3안**을 KPD에 보고 예정 →
  그때 대표님 객관식. K1 토큰 통일: phase2/3 land 후 착수.

---
*(phase2·4·5·7·8은 각 자체검증 시점에 추가)*
