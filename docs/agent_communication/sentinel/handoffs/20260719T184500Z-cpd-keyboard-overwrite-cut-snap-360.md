DEX_REVIEW_READY
SOURCE=KPD main
RUN_ID=20260719T184500Z-cpd
TIMESTAMP=2026-07-19T18:45:00Z

DEX_REVIEW_READY
역할: KPD
범위: 키보드 덮어쓰기 단축키 및 컷 정렬 임계값 정리

최종 적용 커밋: `a48fefadb`

변경 파일:
- ios/Taption/UI/Release/ContentViewModel+ImportCorrection.swift
- ios/Taption/UI/Release/ContentViewModel+NLEMulticlip.swift

요약:
- 키보드 단축키를 `Shift + 왼쪽` / `Shift + 오른쪽` 기반 덮어쓰기 동작으로 고정.
- 컷 자동 정렬/스냅 임계값을 0.5초(`0.5`)에서 `3.0`초로 상향.

현재 기준:
- `main` 헤드: `a48fefadb`
- current source/device candidate: `01.02.61 (293)`
- 연결 기기: `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`
- 설치/Readback: `01.02.61 (293)` Debug PASS
- TestFlight 기준: `01.02.31 (263)` / `VALID` / `INTERNAL_ONLY`

후속:
- 다음 세션은 `docs/planning_queue/ACTION_ITEMS.md`의 Priority 1 항목과
  다음 요청 기반 신규 티켓으로 바로 이어가면 됩니다.

