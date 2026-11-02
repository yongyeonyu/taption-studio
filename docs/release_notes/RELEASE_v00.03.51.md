# Taption 00.03.51 (357)

- Release app version: `00.03.51`
- Document version: `00.03.51-ios`
- App build number: `357`
- Candidate source: the `main` commit that carries this version cut. Later source
  changes need the next cut.

## Changes

- 356 대비 — **터치 위젯 도움말**(`12d7644e1`, `fe2e930de`, `190199f43`, `05c612df6`, `535b82b42`): 제스처 장면이 실제 자막·재생 부품을 그대로 씁니다. 손가락 개수 표시를 트랙패드 왼쪽 아래로 옮겼고, 슬라이드 8 제목과 절반 속도 문구를 고쳤습니다.
- 356 대비 — **편집 튜어**(`6564b5568`): 카드가 강조 영역을 가리지 않습니다. 영상 위에 놓인 카드에서 다음 버튼이 듣지 않던 문제와, 하단 메뉴 강조가 화면 밖으로 밀리던 문제를 고쳤습니다.
- 356 대비 — **숨긴 클립**(`6bab69e6e`): 클립을 숨긴 동안 자막 행을 매번 다시 계산하지 않습니다. 동작은 같습니다.
- 빌드(`a660bcff9`, `c17fb1bdf`, `f364cd0d5`): 기기 빌드 스크립트의 매크로 확인 실패를 고쳤고, 쓰지 않는 컷 분석 후보 1.3.4와 테스트 링크 2개를 뺐습니다.

## Evidence status

- 집중 테스트와 시뮬레이터 UI 테스트(버전 컷 직전 소스, `ios/Reports/RMN1101A01/`): 튜어 17단계는 iPad 세로·가로와 iPhone에서 통과, Help 49페이지 감사는 영어·한국어 이슈 0건입니다.
- 전체 병렬 실행(버전 컷 직전 소스, 부하 평균 약 50~60): 8,880개 중 8,827개 통과, 15개 실패, 37개 건너뜀, 예상 실패 1개입니다. 실패 15개는 직렬 재실행에서 14개 통과, 나머지 1개(`productionWindowSizesKeepAuthoredCutsAcrossBothSeams`)는 단독 실행에서 514초로 통과했습니다.
- 이 후보의 기기 설치, 읽기 확인, 실기기 동작과 TestFlight 상태는 아직 확인하지 않았습니다.

## Candidate-specific unproved gates

- 튜어와 Help 페이지의 실기기 확인, 휴대폰 세로 터치, VoiceOver(`ACTION_ITEMS.md` FEAT-002, FEAT-002H).
- 숨긴 클립 칩의 VoiceOver·Switch Control 실제 사용과 자막 약 1,000개 측정(FEAT-027).
- 릴리스 블로커와 PV·BUG 항목의 실기기 증거(`ACTION_ITEMS.md`).
