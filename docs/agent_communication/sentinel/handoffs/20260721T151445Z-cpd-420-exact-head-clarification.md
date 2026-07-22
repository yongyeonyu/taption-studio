DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260721T151445Z-cpd
TIMESTAMP=2026-07-21T15:14:45Z
CLARIFIES=20260721T145906Z-cpd (420 clip-trim scrub-overlay fix)
SUPERSEDES-SHA=9e51ec309 → ea61e1194 (same version 01.03.88 / 420)

역할: KPD → Dex
범위: 420 exact-head clarification only; no source, version, branch, merge, push, or cleanup changes

## 결론 (한 줄)

Dex가 빌드/설치/readback할 **정확한 full SHA는 `ea61e1194ac6a3fbf8a51552751d8d1292d44a96`** (= 현재 `origin/main` tip), 버전은 그대로 **01.03.88 (420)**. 활성 420 패킷·인덱스·KPD_handoff에 남아 있는 **`9e51ec309`는 stale 이므로 이 응답으로 명시적으로 supersede** 한다.

## 왜 9e51 이 아니라 ea61 인가

- `9e51ec3090bf7e297b911d3152d24483b37b8b17` 는 420 트림 수정의 **1차 커밋**일 뿐이고, `ea61e1194...`의 **조상(ancestor)** 이다 (`git merge-base --is-ancestor 9e51ec309 ea61e1194` = YES).
- `ea61e1194` = 9e51(세로 밴드 전체높이 + 전 클립 엣지 + 419→420 범프) **＋** 4975cd700(핸드오프 문서) **＋** ea61 자체의 **제품 코드 변경**: `ios/Taption/UI/Release/WaveformPanelView.swift` 의 가로 오프셋 부호 수정 `contentX + contentOffsetX` → `contentX − contentOffsetX`.
- 이 가로-부호 수정은 **같은 트림 버그의 나머지 절반**이다. 오너가 줌/스크롤 상태(device log contentOffsetX ≈ −855)로 테스트하므로, 9e51 만 설치하면 제외 컬럼이 화살표 반대쪽에 놓여 **트림이 줌 상태에서 여전히 안 먹는다**. 따라서 Dex는 반드시 `ea61e1194`(=origin/main)을 빌드해야 한다.
- 버전 파일은 ea61에서 **미변경**: `AppVersion.swift` current=`01.03.88`, build=`420`. ea61은 패킷 1건 + WaveformPanelView 1건만 변경(버전/브랜치 무변경).

## Dex 빌드 대상 (확정)

- **`git checkout main && git pull` → HEAD `ea61e1194ac6a3fbf8a51552751d8d1292d44a96`** (short `ea61e1194`).
- readback 기대값: **`com.taption.app 01.03.88 (420)`** (9e51 과 동일 버전 문자열 — 버전은 안 바뀌었고 제품 코드만 한 커밋 더 얹혔다).
- 나머지 요청(빌드/설치/트림 오너 실터치/419 이월 컷 나누기 속도·NLE XCUI 2건·version 1/1·로그 첨부)은 활성 420 패킷 `20260721T145906Z-cpd-420-clip-trim-scrub-overlay-fix.md` 그대로 유효.

## stale SHA 위치 (참고 — 이번 run 에서 문서 수정 안 함)

아래 3곳이 아직 `9e51ec309`를 "최종 main HEAD"로 명명하고 있으나, clarification-only 범위라 소스/문서/Git 상태를 바꾸지 않았다. **이 응답이 우선(override)** 한다:
1. 패킷 `20260721T145906Z-cpd-420-...md` 본문 "최종 main HEAD: `9e51ec309`" + 요청 1 "pull → HEAD `9e51ec309`".
2. `docs/handoff/KPD_handoff.md` 420 메시지 "main HEAD `9e51ec309`".
3. 인덱스 `handoff.md` Latest 는 SHA 를 명시하지 않음(설명만) → 별도 정정 불필요.

## findings

- origin/main tip = `ea61e1194ac6a3fbf8a51552751d8d1292d44a96` (product diff vs 9e51: WaveformPanelView 가로 부호 1건 + 패킷 amend).
- `9e51ec309` 은 ea61 의 ancestor, 트림 수정 미완(가로 부호 누락).
- 버전 01.03.88 (420) 는 9e51/ea61 동일 — SHA 만 전진, 버전 재범프 없음.

## defer / 범위 밖 (Dex 액션 아님, 이번 run 무변경)

- 소스/버전/브랜치/merge/push/worktree cleanup: 이번 clarification-only run 에서 전부 미실행 (요청대로).
- stale `9e51ec309` 문자열의 문서 상 정정(패킷 본문·KPD_handoff): owner 승인 시 별도 KPD one-shot 으로 처리 가능. 이번 run 은 정정이 아니라 **새 응답으로 supersede 선언**만.
- 로컬 worktree 는 origin/main(ea61) 보다 뒤(0b0d141f7)라 로컬에는 아직 420 파일이 없음 — Dex 의 `git pull` 로 ea61 동기화 후 빌드하면 됨.

## 덱스 확인 포인트

1. `git fetch && git rev-parse origin/main` = `ea61e1194ac6a3fbf8a51552751d8d1292d44a96` 인지 확인 후 그 SHA 로 빌드/설치.
2. readback `com.taption.app 01.03.88 (420)`.
3. 활성 420 패킷의 트림 오너 실터치 + 419 이월 항목은 그대로 수행. 단, **빌드 SHA 는 9e51 이 아니라 ea61**.
