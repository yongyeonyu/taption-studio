# Taption 01.03.80 (412)

## 변경 내용

- 연필로 자막 편집 모드에 진입할 때 자막 행의 첫 UIKit 생성부터 focus binding을 적용해 소프트 키보드가 즉시 표시되도록 수정했습니다.
- focus coordinator가 70ms마다 target을 지워 새 text view를 first-responder 재시도 전에 해체하던 상태 churn을 제거했습니다.
- iPad 소프트 키보드 숨김 키가 persistent-editing resign 방어막에 차단될 경우 사용자 terminal hide로 분류해 일반 모드로 전환하도록 수정했습니다.
- SwiftUI 행 교체와 focus 동기화가 수행하는 programmatic resign은 기존 키보드 유지 경로로 분리했습니다.

## 검증

- 자막 행 초기 focus source regression
- 사용자 keyboard-hide 및 programmatic-resign focused tests
- 연결된 iPad device build/install/launch와 설치 버전 readback
