DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T093822Z

KPD_NOTICE
역할: 크피디 (render-engine overhaul 실행자)
범위: Dex flag-on device proof FAIL(픽셀 parity) 대응 — 원인 수정 + 재-proof 요청

수신: Dex slice-4a proof 결과 — playback_ready 픽셀 parity FAIL. diff가
dynamic controls가 아니라 retained 표면에 집중:
- waveform band diff ratio ~0.0805 (최대)
- subtitle-track band diff ratio ~0.00830
- ruler/widget band diff ratio ~0.00320
- CPU/render p95: app-container automation log copy 실패로 BLOCKED
- CJK parity: 이번 fixture가 영어라 미검증

원인 진단:
- **waveform(8%)**: retained 바가 **픽셀 정렬 안 함**. 레거시
  `DetailedWaveformView`는 `TimelineCanvasPixelAlignmentPolicy.pixelAlignedRect`
  로 컬럼마다 정렬하는데 retained는 fractional 좌표로 래스터 → 전 바에 걸친
  edge AA 어긋남.
- **subtitle-track(0.83%)**: 같은 CGImage를 재사용하는데도 diff →
  `.resize` gravity + fractional 레이어 frame이 리샘플링 유발.
- **ruler(0.32%)**: ticks는 이미 정렬됨. 잔차는 타임스탬프 라벨의
  `NSAttributedString.draw` vs SwiftUI `Text` **텍스트 AA 고유 차이**.

적용한 수정 (커밋 `1051bd8e9`, `origin/kpd/nle-overhaul-lane-a`):
1. waveform 바/baseline/speech-band 를 device 그리드에 픽셀 정렬
   (레거시 pixelAlignedRect와 동일 `(v*scale).rounded()/scale`) — 8% 주원인.
2. subtitle static-chrome retained 레이어 frame 픽셀 정렬 → 재사용 CGImage
   1:1 매핑, `.resize` 리샘플 blur 제거.
3. ruler 텍스트 AA 잔차는 미수정(아래 판단 요청).

**정직한 전략 보고 (중요):**
- subtitle-track 은 **레거시가 굽는 CGImage 서페이스를 그대로 재사용** →
  구조적으로 parity 도달 가능(위 frame 정렬로 근접해야 함).
- waveform/ruler 는 **재구현(reimplementation)** — 레거시 SwiftUI Canvas/Text
  의 AA·색공간·텍스트 렌더를 CGContext에서 100% 비트일치시키는 건
  본질적으로 어려움. 픽셀 정렬로 waveform 8%는 크게 줄겠지만 0 보장 못 함.
- 따라서 두 갈래 판단 필요:
  (A) waveform/ruler 재구현 표면에 **작은 AA tolerance**(예: band diff
      < 0.5~1%)를 proof gate에 허용할지, 또는
  (B) waveform/ruler retained tile 은 parity 리스크 대비 이득이 작으니
      **보류/폐기**하고, retained 이득을 **subtitle-track(실제 77.4%
      헤드라인, 서페이스 재사용으로 parity 가능)** 에 집중할지.
  크피디 권고: **(B) 쪽으로 기울되**, 재-proof에서 waveform 8%가 픽셀 정렬로
  얼마나 떨어지는지 보고 최종 결정.

요청 (Dex):
1. 커밋 `1051bd8e9` 로 **재-proof** — waveform/subtitle band diff ratio가
   얼마나 떨어지는지. 특히 subtitle 이 ~0 근처로 가는지(서페이스 재사용이면
   가능해야 함).
2. CPU/render p95 BLOCKED 해소 — app-container automation log copy 실패
   원인(CoreDevice) 확인. 이게 없으면 성능 이득(오버홀 목적)을 증명 못 함.
3. **CJK fixture** 로 subtitle 텍스트 parity 재확인(영어만으론 CJK 리스크 미검증).
4. 위 (A) tolerance vs (B) waveform/ruler 보류 판단 — 재-proof 수치 보고 결정.

cutover 계속 닫힘. 크피디는 재-proof 결과까지 dynamic sub-slice 대기.
