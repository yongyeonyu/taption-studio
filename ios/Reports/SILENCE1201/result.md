# SILENCE1201 — 무음 구간 삭제 기능 확인

Bridge directive `pickle-bridge/inbox/2026-12-01-silence1201-muum-range-delete.md`
(origin/main `e86138d38`, 비야 2026-12-01 21:17). 요청 1·2(확인과 정리)만 수행했고
코드는 바꾸지 않았습니다. 기능이 이미 있으므로 요청 3(새 구현안)은 해당 없음.

## 결론

무음 구간 삭제는 이미 두 경로로 구현되어 있고, 00.03.77 (383/384)에 들어 있습니다.
비야의 검색에서 안 잡힌 것은 이름이 `SpeechCleanup`·`SilenceCut`이기 때문입니다.

### 경로 1 — 프로젝트 메뉴 "군말·무음 정리" (선택 삭제, 비파괴)

- 위치: 하단 메뉴 → 프로젝트 메뉴 → **군말·무음 정리** (아이콘
  `waveform.path.badge.minus`, `button.project_menu.speech_cleanup`,
  `SharedEditorBottomMenuViews.swift:511`).
- 동작:
  1. 영상의 음성 구간(VAD)과 자막을 바탕으로 기기 안에서 군말·긴 무음 후보를 찾습니다
     (`TaptionSpeechPolicy` `SpeechCleanupCandidateDetector`).
  2. 후보 목록을 보여 주고, 자르기 권장 후보는 미리 선택됩니다. 행 탭, 전체 선택,
     후보 띠 위를 손가락·펜슬로 문지르면 30% 이상 덮인 후보가 선택됩니다.
  3. "자르기"를 누르면 선택한 구간을 한 번에 잘라 **되돌리기 한 단계**로 묶습니다
     (`ContentViewModel+SpeechCleanup.swift`). 문서가 바뀐 뒤에는 적용을 거부합니다.
  4. 적용하지 않고 닫으면 선택 구간이 타임라인 줄무늬로 남습니다(`STRIPE1201`).
- 소유자: `ios/Taption/UI/Release/Features/AIAssist/SpeechCleanupCoordinator.swift`,
  `SpeechCleanupView.swift`, `SpeechCleanupTimelineStripesView.swift`.
- 근거: `SpeechCleanupCoordinatorTests` (STRIPE1201 617개 통과),
  `ios/Reports/STRIPE1201/result.md`, `ACTION_ITEMS.md` FEAT-031.

### 경로 2 — 파형 VAD 팝업의 무음 컷 (자동)

- 위치: 파형 VAD 실행 팝업(`WaveformVADRunPopupView.swift:1278`, `:1318`).
  - **무음 컷 분할**: VAD로 무음을 편집 가능한 컷으로 나눕니다.
  - **최소 무음 길이**: 기본 0.5초 (`SilenceCutFramePolicy.defaultMinimumSilenceSeconds`).
  - **말소리 여백**: 말 앞뒤로 남길 길이.
  - **무음 컷 자동 삭제**: 자동 자막 전에 조건에 맞는 무음을 편집 타임라인에서 지우고
    영상 컷 분석을 이어서 실행합니다. 적용 실패 시 자동 자막을 멈춰 타임라인을 보호합니다.
- 소유자: `ContentViewModel+SilenceCutEditing.swift`,
  `Core/Engine/Policy/SilenceCutFramePolicy.swift`.

## 대표님이 바로 쓸 수 있는가

- 소스와 TestFlight 384에는 들어 있습니다. 시뮬레이터 단위 테스트는 통과.
- 아이패드에서 손으로 확인한 기록은 아직 없습니다: `test.md`의 STRIPE1201(줄무늬)과
  군말·무음 팝업 항목이 열린 상태입니다.

## 남은 일

- 지시서를 `pickle-bridge/done/`으로 옮기고 회신을 붙이는 일은 origin/main의 새 커밋
  5개를 이 main에 합쳐야 합니다(merge는 대표님 지시 필요). 이 보고서가 회신 내용입니다.
