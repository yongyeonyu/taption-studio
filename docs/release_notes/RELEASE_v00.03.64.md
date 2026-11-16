# Taption 00.03.64 (370)

- Release app version: `00.03.64`
- Document version: `00.03.64-ios`
- App build number: `370`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 369 대비 — **추가**: 사진에 저장하지 않은 백그라운드 내보내기 결과가 있으면 새 내보내기를 시작할 때 사진에 저장할지, 삭제할지(또는 취소) 묻습니다.
- **추가**: 숨긴 클립 때문에 클립 이동이 거부되면 짧은 상태 문구를 띄웁니다(영·한).
- **수정**: 동기화(iCloud) 프로젝트 패키지에서 아직 도착하지 않은 파일을 손상으로 보고 격리하던 문제 — 이제 보류하고 도착하면 다시 엽니다.
- **수정**: 새 패키지로 저장할 때 작업 파일 복사를 메인 스레드에서 하던 문제.
- **수정**: 최신 세대의 편집 문서를 해독할 수 없으면 열기가 실패하던 문제 — 가장 가까운 해독 가능한 이전 세대를 엽니다(최신 세대는 지우지 않음, 더 새 스키마는 계속 거부).
- **수정**: 백그라운드 내보내기 일시정지가 방금 커밋한 청크를 덮어써 다시 렌더링하던 문제, 영어로 고정된 내보내기 오류 문구.
- **수정**: 일괄 자막 대기열 저장마다 전체 파일을 다시 해시하던 문제, 컷 입력 사본 누적(다음 실행 때 정리), 삭제한 항목이 다시 나타나던 문제.
- **수정**: 백그라운드 시간 만료 시 컷 분석을 취소하던 문제 — 일시정지 후 전경 복귀 때 이어서 분석합니다. `.inactive`(제어 센터 등)에서 CPU 경로로 바꾸던 문제, 백그라운드에서 시작한 분석이 GPU를 요청하던 문제.
- **수정**: 진단 로그 업로드 상태·실패 문구 한국어화.
- **변경(동작 없음)**: `TimelineWaveformGPUScene.swift`, `SharedEditorBottomMenuViews.swift`를 같은 폴더의 파일로 나눴습니다(순수 이동).

## Evidence status

- 근거: `ios/Reports/REL0364FUP/result.md`.
  - 시뮬레이터(iPad Pro 13, iOS 27.0) Debug: 변경 영역 집중 단위 테스트 실행 결과는 보고서에 기록.
- Release 스택 게이트와 업로드 결과는 파이프라인 증거(`ios/Reports/TestFlight/`)에 기록합니다.

## Candidate-specific unproved gates

- 실제 iPad에서 확인: 새 내보내기 때 저장/삭제 안내, 숨긴 클립 이동 안내, 컷 분석 중 백그라운드 시간 만료 후 재개, iCloud 동기화 패키지 열기.
- 369에서 넘어온 실기 항목: 숨긴 클립 편집, 세로·가변 프레임 영상 내보내기, 사진 저장 중 일시정지, 30분 4K 컷 분석.
- TestFlight로 받은 이 빌드의 설치, 실행, 영상 열기(iPad).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
