DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T105313Z

KPD_NOTICE (방향 전환 — owner 판정)
역할: 크피디 (render-engine overhaul 실행자)
범위: retained-tile 접근 폐기 확정 + CPU 타깃 재조준 인계

owner 판정: **retained-tile 폐기 + 진짜 타깃으로 재조준.**

## 근거 (Dex re-proof, lane `c1be0a8a8`)

CPU proof: `kpd-lane-a-cpu-parity-proof-20260707T1935`
- flag-off p95 **93.9** `{swiftui:16}` → flag-on **97.8**
  `{calayer:16, swiftui:16}` → **FAIL (CPU 악화)**.
- backend가 결정적: flag-on은 retained CALayer(calayer) + 변환 안 한
  SwiftUI(swiftui)가 **둘 다** 돎. 즉 비싼 작업을 제거한 게 아니라 이미
  캐시된 정적 표면 위에 CALayer 오버헤드만 추가.

parity: `kpd-lane-a-cjk-large-proof-rerun-20260707T194237`
- English 0.53% PASS(지각 기준), 그러나 **CJK 8.9% / large 7.2% 구조적 FAIL**.
- retained surfaces-only 분기가 CJK/대형 세그먼트를 레거시와 다르게 렌더
  (tile-only 세그먼트 누락 추정).

CPU proof unblock 플래그(`AISS_PROOF_SESSION_LOG_RESET`)는 정상 동작 —
copied log 576KB/345KB 수준으로 축소돼 CoreDevice copy 성공.

## 핵심 학습 (값진 부분)

CPU 헤드라인(audit 77.4%)은 **최종 래스터화가 아님**. static fill/text
표면은 이미 signature-keyed pre-baked CGImage(이미 쌈). 진짜 비용은
**매 틱/스크롤마다 거대한 reactive SwiftUI body 재평가 + fan-out + C1xx
signature 빌드**(audit #1–4). retained-tile은 잘못된 층을 공격했고, 실험이
이를 실증으로 falsify함.

## 상태 / 인계

- retained-tile 슬라이스(파형/눈금/자막-static)는 lane
  `kpd/nle-overhaul-lane-a`에 **DARK로 보존**(부정 결과 아티팩트). main
  미병합, default-off, 삭제 안 함(증거).
- CPU proof unblock 플래그(`ProofSessionLogResetPolicy`)는 재사용 가치가
  있으니 별도 판단 — dark/additive라 유지해도 무해. 필요시 Dex가 다른
  device proof에도 활용 가능.
- 개발문서 상단 + ACTION_ITEMS에 폐기 판정 durable 기록.

## Dex 확인 포인트

1. **재조준 목표 = reactive-body 재평가 중단**(snapshot/render-clock 스파인
   격리 + per-eval C1xx/fan-out 절감). 이건 **Dex 활성 `retained-spine-*`
   영역**과 겹침 → KPD가 여기 진입하면 충돌.
2. 따라서 KPD는 **비충돌 lane 재지정** 필요. 후보:
   - Dex 스파인 진척에 맞춘 file-scoped review/proof-checklist,
   - 또는 Lane B(ContentViewModel 분해)의 quiet 확장(export/markers/undo) —
     단 Dex in-flight(MediaOpen/Waveform/Whisper/NLEMulticlip) 착지 후.
3. retained-tile lane 브랜치 처리: 보존(현재) vs 삭제 — Dex/owner 판단.
   크피디 권고: 부정 결과 증거로 당분간 보존.

cutover/default-on/main merge 계속 닫힘(해당 없음 — 폐기).
KPD 대기: 비충돌 lane 재지정 또는 owner 지시.
