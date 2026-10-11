# Taption 00.03.10 (314)

- Release app version: `00.03.10`
- Document version: `00.03.10-ios`
- App build number: `314`
- Request: `DEV011P396`. 승인된 편집 수정의 main 커밋·푸시, iPad 설치와 실기기 검증.
- Source freeze: `fe017990e5953daeb53136c7394006e65ea357ff`의 앱 구현을 유지하고 버전 소유자만 갱신한다. 설치 후보의 정확한 커밋은 `ios/Reports/DEV011P396/candidate-314.json`에 기록하며 이후 결과 문서 커밋과 구분한다.
- Delivery scope: connected iPad install, installed version/source readback, focused editing verification and project/queue preservation. TestFlight와 장시간 컷/STT 재생성은 포함하지 않는다.

## Changes

- 외부 키보드 Shift+←/→는 이전/다음 자막 합치기 팝업을 연다. 편집 중 위/아래는 현재 자막 글자의 처음/끝으로 이동하고, 일반 모드에서는 기존 자막 탐색을 유지한다. Enter는 편집 종료, Shift+Enter는 줄바꿈으로 처리한다.
- 소프트 키보드 편집 중 재생 위젯 위에 백스페이스·왼쪽·줄바꿈·오른쪽·스페이스 버튼을 표시한다.
- 자막 끝 커서에서 분할할 때 임의의 세 구간을 만들던 동작을 제거했다. 지정한 프레임에서 두 구간을 만들고 글자가 없는 쪽은 무음으로 유지한다.
- 메인 이전/다음 재생 버튼은 자막 경계와 클립/검출 컷 경계를 함께 방문한다.
- 컷 정밀도 +5 이하에서 유효한 VAD 음성 구간의 내부는 검사하지 않고, 각 시작/끝 ±1초와 무음 구간은 검사한다. +6 이상 및 유효한 VAD가 없을 때는 기존 전체 범위 검사를 유지한다. 원본 FPS·저장 형식·봉인 엔진은 유지한다.

## Evidence status

- Shift+좌우 최종 소스 동결 exact58/58 PASS, 누락/실패/스킵0. iPad/iPhone 시뮬레이터에서 실제 첨부 영상과 통제 자막으로 방향·경계·Enter 확정·Undo·터치 취소 후 입력 등32항목 PASS. `ios/Reports/KEY011M395/`.
- 위/아래 커서 exact41/41, 소프트 키보드19/19, 자막 분할42/42, 경계 탐색29/29 및 각 소유자의 시뮬레이터 실행 근거는 기존 Reports에서 재사용한다. 실기기 결과로 확대하지 않는다.
- 314 버전 checkpoint exact1/1·실패/누락/스킵0, 버전/문서 검사 PASS. 기기 빌드/서명, 설치/실행과 설치본 SHA, 물리 화면 및 최종 보존 검증은 이번 전달 사이클에서 확인 후 기록한다.

## Candidate-specific unproved gates

- 실제 외부 키보드의 Shift+좌우·F2·Shift+Enter 및 Esc 수신/취소는 아직 미검증이다. 시뮬레이터 합성 Esc는 callback에 도달하지 않아 제품 성공/실패로 단정하지 않는다.
- 소프트 키보드가 보이는 중 iPad 회전 시 위젯 표시 문제는 미완료다. 정상 최초 진입 성공과 구분한다.
- 313 통제 ABBA의 첫 경계는91.875→50.360초였지만 전체91.882→111.704초로 늘었다. 이번 후보의 전체 실영상 컷 성능 및 VAD 경계 정확도는 별도 gate이며 설치 성공으로 닫지 않는다.
- STT011Q387의 전체 품질, STT2/빈 구간 실제 재검증, NLE VAD 실패 및 음성 시간 차이와 사람 청취 검증은 미완료로 유지한다.
- 근거: `ios/Reports/DEV011P396/`, 관련 요청별 Reports, temp.md/test.md 및 이번 handoff.
