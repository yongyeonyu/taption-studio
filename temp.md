# temp.md — 미완료 구현 큐

`temp.md`에는 소스 구현이 남은 항목만 유지합니다. 실기기·TestFlight·출력 픽셀·VoiceOver·성능·thermal 검증은 `test.md`가 소유하며, 완료 이력은 Git과 `ios/Reports/`에서 확인합니다.

## CUT907C001 — 실제 iPad XCTest 컷 분석 정확도·성능 비교

- 요청/승인: 대표님이 v1.3.2보다 컷 경계가 부정확한 것으로 느낀다고 보고하고, 실제 iPad에서 XCTest 알고리즘 검증을 `ㄱㄱ`로 승인했다.
- 원인 분석 계획: 현재 수동 경로의 sealed v1.3.3과 자동 자막 병행 legacy detector는 별도 알고리즘이므로 실행 경로부터 식별한다. v1.3.2 원본 아티팩트·프레임 정답·영상 해시를 확인하고 동일 영상/정밀도에서 실기기 결과를 비교한다. 호스트/시뮬레이터 결과를 실기기 성능으로 대체하지 않는다.
- P0 실행 계획: 실기기/베이스라인 확인 → 동등 조건 XCTest 비교 → 정확 프레임 및 ±1프레임 TP/FP/FN·precision/recall, 최초 확정 지연·총시간 및 가능한 메모리/thermal 수집 → 판정과 미충족 게이트 기록. 기존 컷 표시/정렬 개선 CUT907B001은 비교를 오염시키지 않도록 검증 후 별도 실행한다.
- 변경 허용 범위: `temp.md`, `ios/Reports/CUT907C001/`의 독립 평가 harness·fixture 명세·실행 증거. 현재 앱 소스와 sealed runtime 바이너리는 바꾸지 않는다. 필요 시 기존 테스트 소유자 변경 경로를 확정한 뒤 허용범위를 재검토한다.

## CUT907B001 — 컷 경계 즉시 표시와 자막 정렬 완료 조건 분리

- 요청: 확정된 컷 경계는 분석 도중에도 즉시 화면에 표시한다. 컷 분석과 자동 자막 중 어느 쪽이 먼저 끝나든, 컷 경계에 자막을 맞추는 정렬은 두 작업이 모두 끝난 뒤에만 실행할 수 있어야 한다. 이번 요청은 수집 단계이며 구현은 다음 `ㄱㄱ`/전체 진행 시 실행한다.
- 현재 코드에서 확인한 원인: `ContentViewModel+ManualMediaAnalysis.swift`는 경계 콜백에서 `timelineCutBoundaryCandidates`를 병합한 뒤 `applyProgressiveClipAnalysisBoundary`를 호출한다. `ContentViewModel+NLEProgressiveClipAnalysis.swift`의 해당 함수는 경계 분할과 자막 스냅을 함께 수행하고, 컷 분석 완료에서도 정렬을 수행한다. `ContentViewModel+WhisperProgressiveRecognition.swift`도 진행 중 스냅샷에 `autoCaptionRunAlignsCutsAndGaps`를 전달한다. 따라서 경계 표시와 자막 정렬이 결합되어 있으며, 두 작업의 최종 완료를 함께 확인하는 조건을 모든 정렬 진입점에서 확인·통일해야 한다. 실제 지연 원인은 아직 재현·측정하지 않았다.
- 해결안(P1): 확정 경계의 표시·캐시 발행은 즉시 유지하고 자막 타이밍 정렬은 분리한다. 동일 프로젝트/분석 실행의 컷 분석 성공 완료와 자동 자막 최종 결과 발행 완료를 모두 확인한 뒤 기존 정렬 설정/실행 의도에 따라 한 번만 정렬한다. 먼저 끝난 작업만으로 정렬하지 않으며, 실패·취소·이전 실행의 완료 신호는 조건을 충족한 것으로 취급하지 않는다. 사용자 수동 편집 보호와 기존 Undo/save 계약을 유지한다.
- 실행 시 확인 범위: 위 세 소유자, `ContentViewModel+ImportCorrection.swift`, `ContentViewModel+NLECutBoundarySubtitleAlignment.swift` 및 기존 실행 상태 소유자/정렬 진입점. 첫 소스 수정 전 CODEMAP과 live diff로 정확한 변경 허용목록을 확정한다. 이번 변경 허용 파일은 `temp.md`뿐이다.
- 검증 계획: 경계 확정 직후 다음 입력 없이 화면 발행 확인; 컷 먼저 완료/자막 먼저 완료 각각 첫 완료까지 자막 정렬 0회, 둘째 최종 완료 이후 정렬 1회; 중복 완료·취소·실패·프로젝트 변경·동시 수동 편집 시 오정렬 방지. 실제 영상의 단계별 화면은 별도 실기기 증거로 확인한다.
