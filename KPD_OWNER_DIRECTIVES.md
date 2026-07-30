# KPD 즉시 작업 추적 (남은 것만 — 랜딩 시 삭제, 이력은 git log)

> 규칙: 현재 shift의 즉시 작업·오너 결정·버전 라벨 위험만 둔다. 장기 백로그는
> `docs/planning_queue/ACTION_ITEMS.md`에 두고 같은 항목을 중복 기록하지 않는다.
> 문서에 있는 것 = 아직 안 끝난 것. 완료는 커밋 시 삭제.
> 최종 갱신: 2026-07-30 오전, KPD 퇴근 마감. **기기 = 01.06.40 (672)** 설치 완료. origin/main에는 672 범프 뒤 **미설치 커밋**(블러 수정 `7c31476e3` 등)이 있음 — 다음 컷은 673 범프 필수(672 라벨 충돌 금지). 체크포인트 4리터럴+릴리즈노트 헤더 형식 주의.

## 🔴 미해결 결함 (오너 실기기 보고, 우선순위순)

| 결함 | 상태·단서 |
|---|---|
| **자막 세그먼트 텍스트 정착 시 블러** | **원인 규명·수정 커밋 완료(`7c31476e3`), 기기 확인만 잔여.** 진짜 원인: canonical 폭 스케일 아님(기각) — 최종 레이어 변환에서 `residentWindow.originX`의 분수부가 **반 픽셀 위상**을 재주입(획 하나가 두 픽셀 열로 쪼개짐=뿌옇게). 수정: `TimelinePinchLayerTransformPolicy.pixelSnappedTranslationX`가 매핑 오프셋(`translationX - contentOriginX`)을 디바이스 픽셀에 스냅, `scaleX != 1`은 통과(핀치 앵커 보존). 3x 베이크 844→845px 리스케일 버그도 동봉 수정. 84/84 xcresult+뮤테이션 4킬 검증. **잔여: ① 673 범프 후 기기 설치(672 기기 바이너리에는 미포함!) ② 민트 67% 25:14 유휴 vs 핀치 육안 대조(`handoff/screenshot-requests.md`에 판독 기준 있음)** |
| **비디오 플레이어 세로 스크롤 → 자막에디터 스크롤** | 오너 정밀화: 볼륨 위젯이 아니라 **비디오 화면 상하 스크롤**이 에디터를 끌고 감. 669 볼륨 배타성 수정과 별개 경로. `VideoPlayerPanelView.swift`의 `simultaneousGesture` 다수(445·456·543·544·1110행 부근) → center-follow 전파 사슬 조사 |
| **클립세그먼트·자막에디터 미세 흔들림** | 별도 항목화만 됨. 관련: 파형 한 박자(아래), pending L83 |
| **파형 드래그 한 박자 지연** | 진단 완료: 파형만 CA 트랜잭션 밖(Metal present, p50 9.8ms + 제출 28% 거부). **실기기 A/B 필요**: `AISS_METAL_PRESENT_MODE=a` — 덱스 레인 |
| **소프트키보드 숨김** | 수정 669 랜딩(withhold). **실기기 확인 대기** — 671/672에서 재발 시 재개. 재현: 편집모드 → 명시 숨김 → 5초 래치 만료 후 판정 |

## 🟡 미완 기능 (착수 순서 권장)

1. **편집모드 코드편집기화 완성** — 최대 덩어리, 668에 절반 랜딩. 확정 명세: 배경 없는 텍스트만·자막당 1줄·3줄(앞/현재/뒤)·시간태그는 설정 따름·**편집 가능**·Enter=커서 위치 분할(시간은 글자수 비율)·맨앞 Backspace=병합·다른 줄 편집 시 그 자막으로 플레이헤드 이동·언두 1회 왕복·기존 분할·병합 엔진 재사용(두 벌 금지)
2. **렌더 클록 난립** — `@State private var x = TimelineRenderClock()`가 뷰 재생성마다 평가(세션당 4천개, id 1~4563). 위치: `TimelinePlayheadOverlayComponents.swift:373`, `TimelineViewportCanvas.swift:1091`. ⚠️ ObservableObject 발행 금지(리테인드 설계 깨짐) — 보관 전용
3. **캐럿 호스트 스래싱** — `EditModeSubtitleOverlayWindowPolicy.hostsSubtitleTextEditor`가 키보드 파생 모드를 읽어 상승 700ms간 소유권 왕복. 실기기 판단 필요
4. **계약 16 위반** — `editor_center_violation`, 레이아웃 전환 순간 ratio 0.5→1.0
5. **Apple Speech STT2 실구동** — 슬롯 배정은 개방됨. STT2 레인=Whisper post-pass라 시스템 엔진은 런타임 결선 별도 필요. iOS 26 실기기 검증 필수
6. **소스 스캔 테스트 기기 스킵 가드** — 덱스가 단위 스위트를 실기기에서 돌리면 소스 읽는 테스트 6~8건이 구조적으로 실패(671 사이클 8건 실패의 정체). 파일 부재 시 우아한 스킵 또는 **덱스 레인 라우팅을 시뮬로**
7. 기존 테스트 실패 정리 — `EditorAccentThemePaletteTests` 10→12(KPD 몫), 화이트모드 6건, 로그 상태 2건, 파일명 61/62 칩(task_4cf4352e)
8. 스크럽 트랜스크립트 이미지 아바타(이모지만 반영됨)
9. **반반모드** — 단독 세션(오너 확정). 조사 완료: region-aware 최초 도입·UIKit 전역 테마 미러 필요·경계=터치위젯 상단(트랙패드 따라감)·강조색 분리·저블루/웜화이트=변형. ⚠️ `accentTheme` 미지 raw값 throw→전 설정 초기화 함정
10. **미사용 코드 정리 — 덱스 전담 실행 중** — Periphery 스캔 07-30: 참조0회 997건·대입전용 776건. 오너 확정(07-30): 덱스가 안전확인·삭제·커밋까지 직접 수행(예외 승인, `DEX_HANDOFF_PROTOCOL.md`의 "소스 불가침" 원칙의 유일한 예외). 전용 워크트리(`taption-dex-deadcode`)+전용 브랜치(`dead-code-cleanup`)에서만 작업, **main 직접반영 금지**. 절차 전문 `DEAD_CODE_CLEANUP_PROTOCOL.md`, 원본 목록 `handoff/dead-code-audit-2026-07-30/`, 진행 상황 `handoff/dead-code-cleanup-progress.md`. **KPD/오너 후속 조치**: 덱스가 종료 신호를 남기면 `dead-code-cleanup` 브랜치를 리뷰 후 main 병합 — 병합 전까지 이 항목 유지

## ⏰ 오너 결정 대기

1. **mediaSession 홈 이탈** — 프로젝트 미저장 세션도 자동 프로젝트 생성? (a) 현행: 임시저장만 ← 구현됨 (b) 자동 생성(게이트 한 줄)
2. **초록콩 원형 유지 여부** — 671부터 빨콩 따라 타원/네모로 바뀜(축소 반영). 원형 고정 원하면 한 줄
3. 홈 미디어세션 썸네일 기준 (A현행/B기록추가/C아이콘)

## 덱스 레인 (실기기 전용 검증)

- 672 사이클: 새 사다리 S3/S4/S11(180pt 도달)/S12(7걸림)/S13(4배 명료도), 반전 P3/P4/P6, 키보드 A/B/C, 홈 이탈 저장·포스터, 볼륨/비디오 스크롤 누수 재현
- 파형 present-mode A/B(`AISS_METAL_PRESENT_MODE=a`), 화이트모드 스틸(여전히 0장), 물리 XCUI(671 사이클은 KPD 빌드와 중첩 간섭으로 중단 반복 — 672는 KPD 빌드 정지 상태라 완주 가능)
- `pending-tests.md` 잔여 백로그
