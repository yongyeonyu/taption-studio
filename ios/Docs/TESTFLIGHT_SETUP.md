# TestFlight 배포 운영 계획

## 목표
- 대표님이 회사 iPad의 TestFlight에서 최신 빌드를 직접 설치해 확인한다.
- Codex는 집 MacBook Air에서 빌드, archive, export, 업로드 준비를 자동화한다.
- App Store Connect 인증 정보는 repo 밖에 보관한다.

## 현재 전제
- 대표님은 아직 유료 Apple Developer Program 계정이 아니다.
- TestFlight 배포는 Apple Developer Program 가입 후 가능한 미래 경로다.
- 대표님 iPad에는 TestFlight 앱이 설치되어 있으므로, 유료 계정 전환 후에는 바로 내부 테스트 흐름으로 넘어갈 수 있다.
- 유료 계정 전까지 회사 셀룰러 iPad 확인은 `Reports/Snapshots/latest.png` 스냅샷과 필요 시 짧은 실행 영상 보고를 기본으로 한다.

## 현재 앱 설정
- Bundle ID: `com.soseolgayumossi.iPadSubtitleEditor`
- Display Name: `Taption`
- Version: `00.00.03`
- Build: `2`
- Minimum OS: `iOS/iPadOS 18.0`
- iPad: 가로 고정, full screen 요구
- iPhone: 세로 방향 정책은 유지하되 UI 구현은 후순위
- Version policy: `Docs/VERSIONING.md`

## 유료 개발자 계정 전환 후 필요한 수동 작업
1. App Store Connect에서 새 iOS 앱을 만든다.
2. Bundle ID는 `com.soseolgayumossi.iPadSubtitleEditor`를 선택한다.
3. SKU는 `taption-ios-001`로 고정한다.
4. 내부 테스터에 대표님 Apple ID를 추가한다.
5. TestFlight 내부 테스트 그룹을 만든다.
6. 첫 빌드가 올라오면 iPad TestFlight 앱에서 초대를 수락한다.

## 현재 상태
- 대표님 iPad에는 TestFlight 앱 설치 완료.
- Release Archive 생성은 성공.
- iPad 가로 고정 설정의 Store validation warning은 `UIRequiresFullScreen`으로 해결.
- IPA export는 유료 Apple Developer Program/Xcode account/App Store Connect provider/provisioning profile 미연결로 차단.

현재 export 오류:
```text
No Accounts
No profiles for 'com.soseolgayumossi.iPadSubtitleEditor' were found
```

이전 provider 미연결 상태에서 보였던 오류:
```text
No provider associated with App Store Connect user
No profiles for 'com.soseolgayumossi.iPadSubtitleEditor' were found
```

현재 rerun logs: `Reports/Logs/testflight-archive.log`, `Reports/Logs/testflight-export.log`
  (직전 기록: `Reports/Logs/testflight-archive-rerun-2026-05-28.log`, `Reports/Logs/testflight-export-rerun.log`, `Reports/Logs/testflight-export-rerun-2026-05-28.log`), `Reports/Logs/testflight-readiness-2026-05-28.log`

이 오류는 코드 문제가 아니라 Apple Developer Program, Xcode Accounts sign-in,
App Store Connect provider, 앱 레코드, 프로비저닝 프로파일 준비 단계다.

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
