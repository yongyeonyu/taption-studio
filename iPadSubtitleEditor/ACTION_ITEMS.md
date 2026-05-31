# ACTION_ITEMS.md

## 운영 규칙
- 이 파일은 **현재 queue만** 유지한다.
- 기본값은 상단 미완료 1개만 처리하는 것이다.
- 완료 항목은 `complete_action_item.md`로 옮긴다.
- 사용자가 채팅에서 우선순위를 직접 바꾸면 그 지시를 우선한다.

## Current Queue

- [ ] 유료 기능: 자막 입힌 영상 고품질 출력 기능 추가
  - 현재 영상에 편집된 자막을 오버레이해서 새 영상으로 인코딩 / 출력한다.
  - 기존 데스크탑 앱에 있던 "자막영상 출력" 기능을 iPad 앱에 맞게 이식한다.
  - 출력 영상은 원본 영상 해상도 기준으로만 생성하고, 임의 저해상도 / 저품질 프리셋으로 낮추지 않는다.
  - 인코딩 목표는 현재 영상 품질을 최대한 유지하면서 자막만 burned-in overlay로 추가하는 것이다.
  - 기능은 유료 기능으로 묶고, 무료 상태에서는 진입 / 안내 / 업그레이드 흐름을 제공한다.
  - 구현 전 데스크탑 앱의 기존 출력 동작, 자막 렌더링 위치, 품질 정책을 먼저 확인한다.

- [ ] Android 네이티브 앱 개발 트랙 시작
  - iPad 앱을 억지로 크로스플랫폼으로 바꾸지 않고 Android는 Kotlin + Jetpack Compose 기반 별도 네이티브 앱으로 시작한다.
  - 영상 재생은 Media3 ExoPlayer, 자막 입힌 영상 출력 / 인코딩은 Media3 Transformer 기반으로 검토한다.
  - 1차 범위는 파일 열기, 영상 재생, SRT 로드, 자막 리스트 / 타임라인 / 플레이헤드 최소 구현이다.
  - iPad 앱과 공유할 것은 UI 코드가 아니라 SRT 파싱, 프레임 양자화, 1~3프레임 공백 병합, 자막 겹침 오류 판정 같은 동작 스펙과 fixture 테스트다.
  - 유료 기능은 Android에서 Google Play Billing으로 별도 구현하고, iPad의 유료 기능 정책과 제품 용어만 맞춘다.
  - 안정화 후에만 순수 로직 공유 후보를 Kotlin Multiplatform으로 분리할지 결정한다.

## 현재 hotfix 묶음 메모
- touch-widget completion / sensitivity / edge drag focus
- waveform / ruler direct scrub
- paired video + subtitle import recovery
- voice retry suppression
- split subtitle preview parity
- undo / redo focus follow
- subtitle boundary drag playhead snapping
