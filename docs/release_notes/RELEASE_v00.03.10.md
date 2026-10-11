# Taption 00.03.10 (314)

- Release app version: `00.03.10`
- Document version: `00.03.10-ios`
- App build number: `314`
- Request: `DEV011P396`. 승인된 편집 수정의 main 커밋·푸시, iPad 설치와 실기기 검증.
- Source freeze: `fe017990e5953daeb53136c7394006e65ea357ff`의 앱 구현을 유지하고 버전 소유자만 갱신한다. 설치 후보는 `157c3beb529650cdec3c2f69bf585b4903a54b97`이며 이후 결과 문서 커밋과 구분한다.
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
- 314 checkpoint exact1/1, canonical 기기 빌드/서명/설치/실행 PASS. Help의 전체 후보 SHA와 CoreDevice314 일치. iPad UI runner exact1/1과 별도 동작24개 PASS. 실제 Esc 사용자 확인/수신 로그, 소프트 키보드5버튼, 자막+NLE clip 경계, 끝 글자2분할을 확인했다. 하드웨어 키 대부분은 XCTest 합성이며 전체 물리 키보드 확인과 구분한다.
- 정상 `포르쉐 바이브 최종`505표시행/489원본자막 및 F41015·11:24로 복귀. 기존 프로젝트428파일/큐91파일 동일·누락0, 파생 waveform cache2파일만 재열기에서 갱신됐고 시험 프로젝트60파일이 추가됐다. 문구·프레임·프로젝트 본체는 바이트 동일하다.
- 물리 입력 후속(KEY011E397): 실제 F2/HID59→편집 중 Shift+→ 팝업의 Esc 취소2회와 같은 대상·프레임/편집 복귀를 로그로 확인했다. 대표님은 취소 후 같은 자막 입력도 정상이라고 확인했다. Enter 팝업 확정2회와 같은 key-up의 편집 유지, 다음 독립 Enter에서 편집 종료도 확인했다. 별도 실제 영상/통제 자막으로 검사했으며 새 앱 코드는 없다.

## Candidate-specific unproved gates

- 실제 F2→Shift+→→Esc 및 팝업 Enter 확정·후속 Enter 종료는 후속 확인했다. 물리 Shift+←, Enter 확정 직후 실제 문자 재입력, Shift+Enter 한글 조합 등 나머지 조합은 미완료다. XCTest F2 명칭/HID 차이와 합성 Esc 미전달은 하네스 한계로 유지한다.
- 분할 팝업 끝 좌표 탭이 영상 gesture로 재생을 시작한 관측은 안쪽 터치와 대조가 필요하다. 끝 커서 분할 PASS는 값을 읽은 실제 화살표 버튼 경로이며 물리 I 진입은 미입증이다.
- 소프트 키보드가 보이는 중 iPad 회전 시 위젯 표시 문제는 미완료다. 정상 최초 진입 성공과 구분한다.
- 313 통제 ABBA의 첫 경계는91.875→50.360초였지만 전체91.882→111.704초로 늘었다. 이번 후보의 전체 실영상 컷 성능 및 VAD 경계 정확도는 별도 gate이며 설치 성공으로 닫지 않는다.
- STT011Q387의 전체 품질, STT2/빈 구간 실제 재검증, NLE VAD 실패 및 음성 시간 차이와 사람 청취 검증은 미완료로 유지한다.
- 근거: `ios/Reports/DEV011P396/`, 관련 요청별 Reports, temp.md/test.md 및 이번 handoff.
