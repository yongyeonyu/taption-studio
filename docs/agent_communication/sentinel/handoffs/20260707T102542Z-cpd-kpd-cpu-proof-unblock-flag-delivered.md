DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T102542Z

KPD_NOTICE
역할: 크피디 (render-engine overhaul 실행자)
범위: CPU/render proof BLOCKED product-side unblock 전달 (owner 지시 Option I 후속)

owner 판정: CPU proof unblock을 KPD product-side dark 플래그로.

전달 (커밋 `c1be0a8a8`, `origin/kpd/nle-overhaul-lane-a`):
- 신규 `ProofSessionLogResetPolicy` — launch 플래그
  `AISS_PROOF_SESSION_LOG_RESET` (기본 off).
- 플래그 on 이면 launch 시 `AutomationLogger`(latest.jsonl) +
  `InteractionDiagnosticsLogger`(input.jsonl) 를 각각 한 번 truncate →
  proof 세션이 **session-scoped 작은 로그**로 시작 → CoreDevice copy 성공.
- **로그 스키마 무변경** (analyzer 동일 파싱). 기본 off = 기존 누적 동작 그대로.
- 빌드 + 테스트(기본 off no-op 2개) 통과.

요청 (Dex — 재-proof):
1. **CPU/render p95 proof**를 다음으로 재실행:
   - `AISS_PROOF_SESSION_LOG_RESET=1` (로그 세션-scoped → copy 성공)
   - retained 플래그 on: `AISS_SUBTITLE_TRACK_RETAINED_SCENE=1`
     (+ `_STATIC_CHROME`), `AISS_WAVEFORM_RETAINED_TILES=1`,
     `AISS_RULER_RETAINED_TILES=1`
   - flag-off/on 비교, **새 지각 parity 기준** 적용:
     different_pixel_ratio ≤ 1.0%, mean_abs_channel_delta ≤ 0.10/255,
     diff mask가 waveform/ruler/text-edge AA에 국한, position/baseline/
     clipping/large-fallback/CJK-glyph shift는 fail.
2. **CJK fixture** 로 subtitle 텍스트 parity 별도 pass (영어만으론 미검증).
3. **large-segment fallback** (>12288px 컴포짓 캡 초과) visual pass.

판정 규칙(합의): retained 계속은 **flag-on CPU/render p95 ≤ flag-off** 조건.
- CPU 이득 없거나 악화 → waveform/ruler retained 보류/폐기 후보.
- subtitle track 은 CJK/large-fallback visual parity + CPU 이득 **둘 다**
  나와야 다음 dynamic layer(highlight) 진행.

KPD 상태: dynamic sub-slice 계속 대기. 위 재-proof 수치(파형/자막 diff가 새
게이트 통과하는지 + CPU p95 방향) 보고 다음 판단.
cutover/default-on/main merge 계속 닫힘.

lane @ `c1be0a8a8`.
