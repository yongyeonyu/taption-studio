# RELEASE v01.03.04

Release app version: `01.03.04`
Document version: `01.03.04-ios`
App build number: `336`

Status: `PALM_REJECTION_CANDIDATE` / `HALF_COMPLETE` / `NOT_UPLOADED`

## Source scope

- Rebase: palm-rejection 변경분을 v335 merged `main`(`0e2e036ca`) 위로
  cherry-pick. 무충돌 (11파일 +503 −40).
- 오너 지시('336까지 머지')로 실펜슬 게이트 해제 — 펜슬 실검증은 오너 체감으로 대체, 아래 알려진 미완 유지.

## 변경 — 팜리젝션 1단계 (펜슬 입력 정책 + 삼킴 제스처 층)

- 신규: `ios/Taption/UX/Common/PencilInputPolicy.swift`, `ios/Taption/UI/Release/PalmRejectionGestureLayer.swift`
- 형태: iOS엔 `UITouch.TouchType.palm`이 없어 손바닥=`.direct`=손가락과 구별 불가.
  따라서 "펜슬이 살아있으면 손가락은 편집을 멈춘다"가 유일한 구현 형태.
- 정리 원칙(검증이 잡은 누수 수정 완료): 행동은 막되 정리는 막지 않는다. 허용은 `touchesBegan`에서
  한 번만 판단, 이후 정리는 "추적 중인가"(`activeTouches` 멤버십)로만 판단.

## ⚠️ 알려진 미완 — FAIL 아님

- `palmRejectingEditorSurface()` 호출부 0곳: 호버 무장 층이 아직 어느 뷰에도 안 붙었다.
  → **첫 손바닥은 통과한다** (손바닥이 펜슬 촉보다 먼저 닿음). 호버 배선 후 재검증 예정.

## 검증

- KPD 정적: cherry-pick 무충돌 · `swiftc -parse` PASS · `validate_version.sh` PASS(01.03.04)
- **build-unverified** — 빌드/기기 검증은 Dex

## Dex 검증 게이트

1. 컴파일 (generic iOS build)
2. 기기: 펜슬로 편집 표면 터치 후 손가락/손바닥이 무시되는지
3. 기기: 하단메뉴·팝업·설정은 손가락으로 계속 눌리는지 (스코프가 크롬을 안 먹었는지)
4. 기기: 2/3손가락 undo/redo가 펜슬 활성 시 안 터지는지
5. ⚠️ 첫 손바닥 통과는 알려진 미완 — FAIL로 잡지 말 것
