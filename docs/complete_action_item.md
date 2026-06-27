# complete_action_item.md

## 목적
- `ACTION_ITEMS.md`에서 완료된 항목만 분리해 보관하는 참고용 아카이브다.
- 현재 실행 큐는 항상 `ACTION_ITEMS.md`만 본다.
- 이 파일은 최신 릴리즈(v01.00.18) 관련 hotfix 및 6월 하순 이후의 완료 이력만 유지한다.
- 더 오래된 완료 이력은 [complete_action_item_complete.md](complete_action_item_complete.md)로 이관하여 보존한다.

## 이관 메모
- 2026-06-27 기준으로 `01.00.18 (74)` 이전 완료 항목들을 `complete_action_item_complete.md`로 분리 이관했다.

## 2026-06-27

- `bottom STT menu / Whisper action proof`
  - 완료: 하단 오른쪽 메인 메뉴의 `자막` 다음 위치에 STT 메뉴 유지,
    한국어 `자막인식` / 영어 `STT` 표시, 모델 3종 선택, 다운로드
    진행 상태, 다운로드 취소, 삭제, Recognition 시작/중지, 생성 자막
    형광 파랑 스타일 proof를 연결된 iPad에서 검증했다.
  - proof:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/beta-device-test.jsonl`
  - screenshot:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-test-output/beta-device-test-stt_menu_generated_subtitle_cyan.png`
  - termination:
    `ios/Reports/BetaDeviceTest/20260627T-stt-menu-actions-r2/device-terminate-status.txt`
