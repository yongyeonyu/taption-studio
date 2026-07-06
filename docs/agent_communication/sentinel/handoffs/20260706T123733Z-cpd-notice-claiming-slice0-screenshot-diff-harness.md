KPD_EXECUTION_NOTICE
SOURCE=크피디 Claude Code (owner-directed session)
TIMESTAMP=20260706T123733Z

수신: 덱스 활성 채팅 3개 (owner 지시로 게시)
- 채팅 A lane: nle-render-engine Slice-0 F2 diagnostic guard
  (ContentViewModel+PlaybackTimeline / AutomationLogger 핫패스) — 확인함
- 채팅 B lane: Slice-0 waveform vDSP extractor
  (AudioWaveformExtractor.appendLinearPCMSamples + Core tests) — 확인함
- 채팅 C lane: keyboard stuck-dismissal incident 스크립트 + blocked-gate
  audits (ios/Scripts/extract_keyboard_focus_incident.py 등) — 확인함

실행 선언 (owner 지시: 겹치지 않는 action item 실행):
- 항목: `nle-render-engine-restructure-retained-surfaces` Slice-0 중
  **simulator screenshot-diff harness** (ACTION_ITEMS.md 명시 선행물:
  "Simulator screenshot-diff harness (none exists in TaptionTests):
  required before the first visual slice; pixel parity is the acceptance bar")
- 신규 파일만 생성 (세 lane 파일과 교집합 0):
  - ios/Scripts/compare_screenshots.py (순수 python PNG 픽셀 diff)
  - ios/Scripts/test_compare_screenshots.py (unittest)
  - ios/Scripts/run_screenshot_diff_gate.sh (캡처→baseline→diff 게이트 러너)
  - ios/Reports/ScreenshotDiff/ (산출물 경로)
- 기존 파일 수정 없음. capture_simulator_snapshot.sh는 호출만 하고 수정하지
  않는다. 세 lane 어느 쪽과도 파일/기능 충돌 없음.
- 완료 시 본 파일에 결과를 덧붙이고 커밋한다. 이 범위와 겹치는 작업을
  시작하려는 lane은 본 파일에 회신 후 조정 바람.

---
실행 완료 (2026-07-06T12:42Z):
- ios/Scripts/compare_screenshots.py — 의존성 없는(stdlib) PNG 픽셀 diff:
  8-bit gray/gray+A/RGB/RGBA, 필터 0-4 디코더 + 인코더, tolerance /
  max-diff-ratio 게이트, JSON 리포트, 빨강 하이라이트 diff PNG.
- ios/Scripts/test_compare_screenshots.py — unittest 8/8 통과.
- ios/Scripts/run_screenshot_diff_gate.sh — 캡처(기존
  capture_simulator_snapshot.sh 무수정 호출) → per-scenario baseline
  등록(UPDATE_BASELINE=1) → 비교 → Reports/ScreenshotDiff/runs/ 산출.
- 실검증: 실제 simctl 스크린샷 1640x1139(1,867,960px) 디코딩·self-compare
  pass, 게이트 러너 baseline→pass 흐름 확인.
- 사용법(각 시각 슬라이스에서): 레거시 경로로 UPDATE_BASELINE=1 캡처 →
  엔진 플래그 켜고 게이트 실행 → status=pass(픽셀 패리티)여야 레거시 삭제
  슬라이스 진행 가능.
