# Taption 00.03.53 (359)

- Release app version: \`00.03.53\`
- Document version: \`00.03.53-ios\`
- App build number: \`359\`
- Candidate source: the \`main\` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 358 대비 — **터치 위젯 튜토리얼**: 도움말의 터치 위젯 탭이 "예제로 배우기" 하나로 바뀌었습니다. 예제 임시 복사본이 실제 편집기에서 열리고, 16단계마다 동작 한 줄과 포인트 한 줄을 보여 줍니다. 요청한 동작을 실제로 하면 다음 단계로 넘어갑니다. 끝내면 예제는 저장되지 않고 닫힙니다.
- 356 이후 누적: 편집 튜어 카드 위치, 영상 위 카드 터치, 튜어와 도움말 위의 창 제스처 차단.

## Evidence status

- 시뮬레이터(컷 직전 소스, \`ios/Reports/RMN1101A01/pr5.xcresult\`): 튜토리얼 UI 테스트 통과. 잘못된 제스처 거부, 건너뛰기, 맞는 제스처 통과, 끝내기를 확인했습니다. 나머지 단계는 자동화로 돌리지 않았습니다.
- 이 후보의 설치, 읽기 확인, 실기기 동작과 TestFlight 상태는 아직 확인하지 않았습니다.

## Candidate-specific unproved gates

- 튜토리얼 16단계의 실제 손가락 통과(iPad, iPhone), 외부 키보드 연결 상태.
- 튜어의 실기기 확인, 휴대폰 세로 터치, VoiceOver(\`ACTION_ITEMS.md\` FEAT-002, FEAT-002H).
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(\`ACTION_ITEMS.md\`).
