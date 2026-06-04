# TestFlight 배포 운영 계획

## 목표
- 대표님이 회사 iPad의 TestFlight에서 최신 빌드를 직접 설치해 확인한다.
- Codex는 집 MacBook Air에서 빌드, archive, export, 업로드 준비를 자동화한다.
- App Store Connect 인증 정보는 repo 밖에 보관한다.

## 현재 전제
- Apple Developer Program 계정과 App Store Connect provider는 현재 접근 가능하다.
- 대표님 iPad에는 TestFlight 앱이 설치되어 있으므로 앱 레코드와 프로비저닝이 준비되면 바로 내부 테스트 흐름으로 넘어갈 수 있다.
- 현재 남은 외부 blocker는 App Store Connect 앱 이름 `taption` 충돌과 Xcode account/provisioning 재연결이다.

## 현재 앱 설정
- Bundle ID: `com.taption.app`
- Display Name: `taption`
- Version: `00.00.04`
- Build: `4`
- Minimum OS: `iOS/iPadOS 18.0`
- iPad: 가로 고정, full screen 요구
- iPhone: 세로 방향 정책은 유지하되 UI 구현은 후순위
- Version policy: `Docs/VERSIONING.md`

## 유료 개발자 계정 전환 후 필요한 수동 작업
1. App Store Connect에서 새 iOS 앱을 만든다.
2. Bundle ID는 `com.taption.app`를 선택한다.
3. SKU는 `taption-ios-001`로 고정한다.
4. `taption` 이름 충돌이 계속되면 owner-approved 대체 App Store app name을 정한다.
5. 내부 테스터에 대표님 Apple ID를 추가한다.
6. TestFlight 내부 테스트 그룹을 만든다.
7. 첫 빌드가 올라오면 iPad TestFlight 앱에서 초대를 수락한다.

## 현재 상태
- 대표님 iPad에는 TestFlight 앱 설치 완료.
- Apple Developer Portal에 `com.taption.app` App ID 등록 완료.
- App Store Connect 앱 생성은 시도했지만 `taption` 이름이 이미 사용 중이라 아직 미완료.
- Release Archive 생성은 성공.
- iPad 가로 고정 설정의 Store validation warning은 `UIRequiresFullScreen`으로 해결.
- IPA export는 현재도 Xcode account/provisioning profile 미연결로 차단.

현재 export 오류:
```text
No Accounts
No profiles for 'com.taption.app' were found
```

이전 provider 미연결 상태에서 보였던 오류:
```text
No provider associated with App Store Connect user
No profiles for 'com.taption.app' were found
```

현재 rerun logs: `Reports/Logs/testflight-archive.log`, `Reports/Logs/testflight-export.log`
  (직전 기록: `Reports/Logs/testflight-archive-rerun-2026-05-28.log`, `Reports/Logs/testflight-export-rerun.log`, `Reports/Logs/testflight-export-rerun-2026-05-28.log`), `Reports/Logs/testflight-readiness-2026-05-28.log`

이 오류는 코드 문제가 아니라 Xcode Accounts sign-in, 앱 레코드, 프로비저닝
프로파일 준비 단계다.

## Codex 자동화 명령
Archive 생성:
```bash
Scripts/archive_testflight.sh
```

App Store Connect용 IPA export:
```bash
ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh
```

TestFlight 업로드:
```bash
ASC_API_KEY="<key-id>" ASC_API_ISSUER="<issuer-id>" Scripts/upload_testflight.sh
```

## 인증 정보 보관 원칙
- `AuthKey_<key-id>.p8` 파일은 repo에 넣지 않는다.
- 권장 위치: `~/.appstoreconnect/private_keys/AuthKey_<key-id>.p8`
- API 키 값과 Issuer ID는 자동화 실행 환경변수로만 넘긴다.

## 실패 시 판단 순서
- Archive 실패: Xcode 프로젝트, 서명, 빌드 오류를 먼저 본다.
- Export 실패: Apple Developer Program provider, Apple Distribution 인증서, App Store Connect 프로파일을 본다.
- Upload 실패: App Store Connect 앱 생성 여부, API 키 권한, bundle ID 중복 여부를 본다.
- iPad 미노출: TestFlight 처리 대기, 내부 테스터 초대, 빌드 승인 상태를 본다.
