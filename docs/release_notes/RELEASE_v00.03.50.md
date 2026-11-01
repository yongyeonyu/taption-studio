# Taption 00.03.50 (356)

- Release app version: `00.03.50`
- Document version: `00.03.50-ios`
- App build number: `356`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 355 대비 — **핵심 편집 튜어**(`6996ce15a`, `8075721c4`): 17단계 튜어가 편집기 위에 강조 영역, 점선 화살표, 설명 카드를 그립니다. 첫 실행 뒤 버전마다 한 번 자동으로 뜨고, 도움말 시작 탭에서 다시 볼 수 있습니다. 자동 표시는 스플래시가 끝나고 편집기가 화면에 있을 때만 뜹니다.
- 355 대비 — **포커스 도움말 홈 탭**(`6996ce15a`): 시작하기(튜어 다시 보기), 터치 위젯, 단축키 탭을 두고 법적 문서와 버전 기록은 홈에서 숨깁니다.
- 355 대비 — **튜어 문구 검토 수정**(`8075721c4`): 탭 이름을 "Get started"와 "Touch Widget"으로 맞추고, 실행 취소와 재생 헤드 용어를 통일했습니다.

## Evidence status

- 튜어 자막 단계 XCUI(`HelpCoreTutorialSubtitleUITests`, iPad, `start-ch2`): 6996ce15a 기준 17단계 통과, 117.1 초. 이후 자동 표시 수정(`8075721c4`)은 이 테스트로 다시 확인하지 않았습니다.
- 6996ce15a 기기 Debug 빌드 성공, iPhone 11 Pro(`00008030-001628201AD2802E`)에 설치(`devicectl`). 설치 후 번들 readback `com.taption.studio` 00.03.49 (355). 이는 이전 버전 번호이며 이 후보 readback이 아닙니다.
- TestFlight 배달(2026-10-31, 소스 `292fe5298`, 추적 변경 0): `build_testflight.sh --authorized` 두 번째 실행 rc 0. 첫 실행은 업로드 단계에서 Apple이 패키지 손상(90168)으로 거부했습니다. 디스크 여유가 1.5GiB뿐이었고, 재생성 가능한 빌드 출력을 지운 뒤 같은 명령을 다시 돌려 통과했습니다. readback `com.taption.studio` 00.03.50 (356), DELIVERY-UUID `0f13bf46-11d4-434f-bd5d-c8a98ca6d206`, `BUILD-STATUS: VALID`, `IMPORT-STATUS: VALID`. 증적 `ios/Reports/TestFlight/00.03.50-356.json`. Internal 그룹 노출과 기기 설치·실행은 별도 확인이 필요하며 아직 확인하지 않았습니다.
- 이 후보의 기기 설치와 실행 확인은 아직 하지 않았습니다.
- 후보 이후 소스(`12d7644e1`, `190199f43`, `05c612df6`, `535b82b42`, 후보 아님): 터치 위젯 도움말 장면을 실제 앱 부품으로 바꾸고 휴대폰 확대·축소 강조 앵커를 고쳤습니다. 손가락 개수 표시를 트랙패드 왼쪽 아래로 옮겼고, 슬라이드 8 제목과 절반 속도 문구를 고쳤습니다. 다음 후보에서 다룹니다.
- 후보 이후 소스의 기기 설치: iPad Pro 12.9(`00008112-000964980E45401E`)에 현재 소스로 만든 Debug 빌드를 설치했습니다. 읽기 확인은 `com.taption.studio` 00.03.50 (356)이지만, 이는 후보 빌드가 아니라 후보 이후 소스입니다. 화면 확인은 아직 하지 않았습니다.

## Candidate-specific unproved gates

- 휴대폰 세로: 확대·축소 단계(4~5)의 강조 누락, 튜어 카드가 강조 대상과 겹치는 문제(`ACTION_ITEMS.md` FEAT-002H).
- 튜어 자동 표시가 첫 실행 스플래시 뒤 편집기에서만 뜨는지 실기기 확인.
- 튜어 강조 위치의 기하 자동 검증(현재 스크린샷 확인만).
- 355 에서 이월된 항목(`ACTION_ITEMS.md`, FEAT-002H 및 기존 항목).
