# Taption 01.03.83 (415)

- Release app version: `01.03.83`
- Document version: `01.03.83-ios`
- App build number: `415`

## 변경 내용

- 자막 스타일의 `텍스트 높이`에서 `+`는 위로, `-`는 아래로 이동하도록 조절 방향을 수정했습니다.
- 텍스트 높이 범위를 기준 720p 화면 전체를 이동할 수 있는 `-720...720`으로 확장했습니다.
- 작은 스타일 미리보기에서도 영상 높이에 비례해 위치가 이동하며, 플레이어와 출력은 자막이 영상 경계를 넘어 화면 밖으로 나갈 때까지 좌표 이동을 계속합니다. 기존 프로젝트의 저장된 자막 위치는 유지합니다.
- 기존 `01.03.82`의 영상 분석 컷 경계 저장 내구성과 이전 hotfix를 유지합니다.

## 검증

- 자막 스타일 설정/위치 계산 focused test `17/17 PASS`
- 플레이어/자막 영상 출력 parity focused test `4/4 PASS`
- generic iOS build
- iPad 시뮬레이터 자막 스타일 화면 확인
- 연결된 iPad 최종 device rebuild/install/automatic launch, 설치 버전 `com.taption.app 01.03.83 (415)` readback와 running-process 확인

이전 실행 시도 한 번은 잠긴 iPad에서 거부되었고, 잠금 해제 뒤 재시도와 최종 자동 실행은 성공했습니다.

## 남은 수동 확인

- 연결된 iPad에서 텍스트 높이 `- / +` 방향과 전체 이동 범위 확인
- 큰 양수/음수 위치를 적용한 자막의 플레이어/출력 결과 확인
