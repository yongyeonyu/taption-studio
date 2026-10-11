# Taption 00.03.11 (315)

- Release app version: `00.03.11`
- Document version: `00.03.11-ios`
- App build number: `315`
- Request: `LOG011R400`. 실시간 편집 진단, 다방면 리뷰 수정, main 커밋·푸시와 iPad 설치.
- Source freeze: `ios/Reports/LOG011R400/source-freeze-r2.json`의 앱/집중 검사 소스를 유지하고 버전 소유자만 갱신한다. 설치 후보는 이번 버전 컷 커밋으로 기록하며, 이후 결과 문서 커밋과 구분한다.
- Delivery scope: connected iPad install, installed version/source readback, normal launch/log readiness and latest project/queue preservation. TestFlight는 이번 요청에 포함하지 않는다.

## Changes

- 입력이 멈춘 뒤 8개 미만의 마지막 진단 로그가 파일에 남지 않던 문제를 수정했다. 1초 마감 기록을 예약하고, 인코딩·파일 쓰기는 기존 직렬 비동기 writer에서 처리한다.
- 편집 입력의 제어키·커서·한글 조합 범위·포커스·화면 동기화와 문서 변경 결과를 기록한다. 텍스트 변경/Undo/Redo는 문서 revision과 화면 게시 이벤트를 연결하며 자막 본문·문자 키 값은 추가하지 않는다.
- 입력 잠금 중 Shift+Enter의 직접 줄바꿈 경로가 delegate 검사를 우회하던 문제를 수정했다. 포커스는 유지하고 잠금·해제·재잠금 상태를 따른다.
- 이전 main 변경의 도움말 → 단축키 메뉴도 포함한다. 취합된 JSON 카탈로그에서 24개 항목을 가져와 기능키·편집·탐색·조합키의 적용 상황을 설명한다.

## Evidence status

- 소스 집중 검사 exact79/79 PASS, 실패/스킵/누락0. 로그 순서·희소 이벤트 deadline·discard·마스킹·편집기/IME/키보드·문서 결과와 Undo/Redo를 검사했다. `focused-r2-selector-verdict.json`.
- 실제 첨부 녹화와 통제 자막을 사용한 시뮬레이터 화면/로그9항목 PASS. 줄바꿈 표시, Enter 종료, Undo/Redo와 문서 게시 revision 연결, 제어키 allowlist, 본문 비노출을 확인했다. XCTest 합성 키이며 물리 키보드 관측과 구분한다.
- 독립 읽기 전용 리뷰3개와 최종 동시성/입력 리뷰를 반영했다. 확정된 idle tail 기록 누락과 입력 잠금 우회를 수정했다. 도움말의 현재 정상 카탈로그에서 추가 동작 결함은 재현되지 않았다.
- iPad 설치 전 최신 ‘포르쉐 바이브 최종’491자막/223클립·107669프레임·FPS60000/1001·플레이헤드59620을 회수했다. 프로젝트519파일과 기존57/78대기열91파일을 보존 기준으로 삼는다.
- 후보 checkpoint·기기 빌드/서명·설치/버전/전체 SHA·정상 실행·최종 보존 대조는 아래 전달 결과가 기록될 때까지 미입증이다.

## Candidate-specific unproved gates

- 모든 물리 키보드·IME·회전 조합 및 잠금 중 물리 Shift+Enter는 집중 소스/시뮬레이터 검사와 별도다. KEY011E397의 실제 오른쪽 합치기/Esc/후속 입력 관측은 기존314 근거로 유지한다.
- 물리 Shift+←, 팝업 Enter 직후 실제 문자 재입력, 분할 팝업 끝 터치, 소프트 키보드 회전 등 기존 미완료 항목은 temp.md/test.md에 유지한다.
- 장시간 컷/VAD 정확도·성능, STT2/빈 구간 재검증·전체 자막 품질과 사람 청취 검증은 이 전달로 닫지 않는다.
- 이 로그는 손가락/트랙패드 모션 성능 또는 입력 지연 상한의 PASS 근거가 아니다. 기본 deadline은1초이며 스케줄러/디스크 부하의 절대 지연 상한은 보장하지 않는다.
- 상세 근거: `ios/Reports/LOG011R400/`, 해당 handoff, test.md.
