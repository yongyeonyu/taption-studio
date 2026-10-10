# Taption 00.03.05 (309)

- Release app version: `00.03.05`
- Document version: `00.03.05-ios`
- App build number: `309`
- Request: `REL011I386`. 승인된 변경 전체를 main 커밋·푸시한 뒤 연결된 iPad에 설치한다.
- Candidate source: `6f7955d1fe55492b5e55d336d21f3fcbfdfabfe8`. `ios/Reports/REL011I386/candidate-309.json`에 고정한 깨끗한 main revision으로 빌드·설치했다. 이후 문서 커밋은 설치 소스와 구분한다.
- Delivery scope: main commit/push, connected iPad install, launch and installed readback. TestFlight는 이번 요청 범위에 포함하지 않는다.

## Changes

- 무음 구간의 +로 자막을 만들 수 있도록 하고, 플레이헤드 이동만으로 New subtitle이 생기는 경로를 차단했다(`SUB010A380`).
- 외부 키보드 F2 편집 진입, Enter 확정·편집 종료, Shift+Enter 줄바꿈 경로를 정리했다(`KEY010F381`).
- 아래 자막 세그먼트에서 지정한 커서·선택 범위를 위 편집 창에도 즉시 표시한다(`CUR011S383`).
- 실행 취소·다시 실행 후 복원된 자막이나 변경 위치로 플레이헤드와 편집 창 포커스를 함께 이동한다(`UND011F384`).
- STT2를 선택한 실행은 자막 완료 뒤 남은 빈 구간만 한 번 추가 인식하고, STT2가 확인한 결과만 추가한다. 기존 자막·사용자 편집과 원본 프레임/FPS를 보존한다(`STT011G385`).
- 기존 컷 모션 오탐 수정과 실험 경로를 유지한다. 공개 엔진 API·원본 미디어·인식 모델/패키지는 바꾸지 않는다.

## Evidence status

- 후보 준비 시 CUR011S383의 74/74, UND011F384의 39/39, STT011G385의 34/34 집중 검사와 현재 소스 해시가 일치했다. 이전 시뮬레이터 커서 동기화·Undo/Redo 버튼 관측과 source/build 증거는 각 Reports의 result.md에 있다.
- SUB010A380·KEY010F381의 완료된 소스/시뮬레이터 검증은 test.md의 해당 기록을 재사용한다. 실물 외부 키보드 관측과 구분한다.
- 새 버전의 시뮬레이터 build-for-testing 성공 및 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` exact 1/1 PASS(실패·스킵·누락 0). 버전·문서·번역 검사도 통과했다. 후보 기기 빌드/서명도 PASS이며 Xcode 27 Swift 5·Lifetimes와 index store 비활성화를 확인했다.
- main 후보 커밋·원격 푸시, iPad 정상 설치·실행 PASS. CoreDevice에서 com.taption.studio / 00.03.05 / 309, 앱 도움말에서 동일 source SHA를 읽었다.
- 실제 iPad UI runner exact 1/1 PASS·실패/스킵/누락 0. 도움말 버전/소스 확인과 기존 포르쉐바이브_취합_5 재열기만 수행했다. 원본 영상·파형·490개 자막 표시와 107669프레임/59.94fps를 확인했으며 새 편집/STT 모델 품질 성공을 의미하지 않는다.
- 설치 전후 프로젝트 250개 파일과 57·78개 큐의 91개 파일이 바이트/SHA-256까지 동일했다. 이전 308 분석 완료·223클립/490자막 저장 로그도 설치 전에 확보했다.
- 증거: `ios/Reports/REL011I386/result.md`, `preservation-verdict.json`, `installed-readback.json`, `ui-readback-selector-verdict.json` 및 `handoff/00.03.05-309-20261010T181141Z/summary.md`.

## Candidate-specific unproved gates

- 실제 Whisper/Apple 모델로 빈 구간 보완, 무음 오탐, 34~37초 인사말 복구, 시간/메모리/발열과 저장·재열기는 별도 실영상 검증이 필요하다. 최초 VAD/planner 원인 `STT010M382`도 계속 열려 있다.
- 실물 외부 키보드 F2/Enter/Shift+Enter, 두 표면 커서, Undo/Redo 이동은 실제 관측 범위만 갱신한다.
- 308의 분석 완료·저장 로그와 309 재열기는 관측했으나 최종 컷 정확도·성능 판정, frame 5456 판정과 접근 불가 159291프레임 원본은 기존 항목으로 남긴다.
- TestFlight 처리·Internal 그룹·클라이언트 설치 증거는 없다.
