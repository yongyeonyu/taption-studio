# 버전 관리 정책

## 기준
- 데스크탑 AI Subtitle Studio와 같은 `XX.XX.XX` 형식을 사용한다.
- iPad/iPhone 앱의 첫 개발 버전은 `00.00.00`부터 시작한다.
- 릴리즈 노트 파일명은 `RELEASE_v00.00.00.md` 형식을 따른다.
- 문서 버전은 `00.00.00-ios` 형식을 따른다.
- 현재 릴리즈 체크포인트는 `01.00.19 (75)`이며, 최신값은 `docs/README.md`, `docs/quality_validation/test_result.md`, live Xcode project를 우선 확인한다.

## 단일 기준
- release checkpoint 기준 버전: `Taption/Core/Common/AppVersion.swift`
- 앱 내부 표시 버전: `CFBundleShortVersionString` (`MARKETING_VERSION`)
- TestFlight/App Store 빌드 번호: `CURRENT_PROJECT_VERSION`

## 증가 규칙
- 기획/구조/초기 골격: `00.00.xx`
- 사용자 테스트 가능한 기능 묶음: `00.01.00`, `00.02.00`
- v1 출시 후보: `01.00.00`
- TestFlight 재업로드는 같은 앱 버전 안에서 `CURRENT_PROJECT_VERSION`만 1씩 올린다.

## 운영 규칙
- 버전 변경 시 `AppVersion.current`, `MARKETING_VERSION`, 관련 릴리즈 문서를 함께 맞춘다.
- 자동 검증은 repo root 기준 `cd ios && Scripts/validate_version.sh`를 사용한다. 이 스크립트는 버전 값뿐 아니라 해당 버전의 릴리즈 문서 존재와 build 표기도 함께 확인한다.
- Apple 업로드 과정에서 `00.00.00` 표기가 거부되면, 내부 앱 버전은 유지하고 App Store Connect 제출용 표시 버전만 Apple 요구 형식으로 별도 매핑한다.

## 릴리즈 체크포인트
- 기능 1개가 자동 테스트와 스냅샷 검증까지 끝나면 체크포인트 후보로 본다.
- 체크포인트에는 `ACTION_ITEMS.md`, 릴리즈 문서, 자동화 로그/스냅샷 경로를 정리한다.
- 커밋/푸시는 대표님 승인 또는 사전에 합의된 자동 운영 범위 안에서만 한다.
- 푸시 후 다음 큰 작업은 새 채팅에서 시작해 토큰 사용량을 낮춘다.
- 새 채팅 시작 시에는 현재 릴리즈 문서와 `AGENTS.md`를 먼저 읽어 맥락을 복구한다.
