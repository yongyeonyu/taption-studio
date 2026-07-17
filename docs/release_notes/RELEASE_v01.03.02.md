# RELEASE v01.03.02

Release app version: `01.03.02`
Document version: `01.03.02-ios`
App build number: `334`

Status: `PROJECT_SWITCH_OPEN_HOTFIX` / `NOT_UPLOADED`

## Source scope

- Base: v333 merged `main`. 오너 실기기 버그(프로젝트 전환 열기 실패) 핫픽스 단독.
- ⚠️ 버전 재배정: 334는 이 핫픽스가 가져간다. kpd-ux-batch2(구 334)는 01.03.03 (335)로 이월.

## 버그 — 다른 프로젝트 카드 탭 시 에디터 진입 안 됨 (v333 기기에서 관찰)

**같은 프로젝트 재열기 = 동기 프리페치 fast-path라 면역, 다른 프로젝트 전환 = 비동기 로더 경로**만
노출되는 비대칭이 핵심. 원인 2겹:
1. `exitEditorSession`이 open-scope 상태를 정리하지 않음 — `projectOpenLoadTask`,
   브라우저 프리페치 태스크+3필드(이전 프로젝트 URL의 보안 스코프 보유), 타이밍 트레이스,
   whisper 인식. 홈 복귀 후에도 이전 프로젝트의 열기 작업이 살아서 다음 열기와 경합.
2. `openRecentProject`가 **다른 카드용 프리페치**를 취소하지 않고 로더를 시작 — 스테일 스코프/결과 경합.

수정: exit 시 open-scope 전부 취소·해제 + 미스매치 프리페치 즉시 취소.
회귀 테스트 2건 추가(exit의 open-scope 청소 / A→exit→B 전환 로드).

## 검증
- KPD 정적: swiftc -parse PASS · validate_version.sh PASS(01.03.02) · **build-unverified**

## Dex 검증 게이트
1. focused: `ContentViewModelTests+Import` 신규 2건 (+체크포인트)
2. 🔴 기기: **프로젝트 A 열기 → 홈 → 프로젝트 B 열기** 반복(서로 다른 실프로젝트, 대형 포함) —
   매번 에디터 진입 + 영상/자막 정상. A↔B 왕복 수회.
3. 기기: 같은 프로젝트 재열기·브라우저 시트 경유 열기 회귀 없음
