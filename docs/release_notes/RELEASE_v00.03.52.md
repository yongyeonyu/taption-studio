# Taption 00.03.52 (358)

- Release app version: `00.03.52`
- Document version: `00.03.52-ios`
- App build number: `358`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 357 대비 — **직접 해볼게요**: Help의 제스처·세그먼트 페이지에서 처음엔 예시가 반복되고, 버튼을 누르면 무대가 편집기의 실제 파형, 자막, 플레이헤드, 터치 위젯, 재생 버튼으로 바뀌어 직접 해 볼 수 있습니다. 결과는 예시 데이터에만 적용되며 사용자 프로젝트는 건드리지 않습니다. 기존 연습 패드는 없앴습니다.
- 357 대비 — **창 제스처 차단**: 튜어와 Help 화면 위에서 편집기의 되돌리기, 타임라인 팬·핀치, 볼륨 제스처가 시작되지 않습니다.

## Evidence status

- 시뮬레이터(버전 컷 직전 소스, `ios/Reports/RMN1101A01/`): 직접 해보기 UI 테스트는 iPad·iPhone에서 드래그, 두 손가락 탭, 핀치 인식 통과. 튜어 17단계와 숨긴 클립 칩, 세그먼트 20페이지 감사 통과. 터치 위젯 29페이지 한국어 감사는 스크롤 측정 오류로 보이는 34건이 나와 대기 시간을 늘렸고, 수정 후 재실행 전입니다.
- 이 후보의 설치, 읽기 확인, 실기기 동작과 TestFlight 상태는 아직 확인하지 않았습니다.

## Candidate-specific unproved gates

- 직접 해보기의 실제 손가락 사용, 두 손가락 슬라이스, 휴대폰 폭 파형 표시(`ACTION_ITEMS.md` FEAT-002H).
- 튜어와 Help 페이지의 실기기 확인, 휴대폰 세로 터치, VoiceOver(FEAT-002, FEAT-002H).
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
