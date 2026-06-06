# TestFlight 배포 운영 계획

## 목표
- 대표님이 회사 iPad의 TestFlight에서 최신 빌드를 직접 설치해 확인한다.
- Codex는 집 MacBook Air에서 빌드, archive, export, 업로드 준비를 자동화한다.
- App Store Connect 인증 정보는 repo 밖에 보관한다.
- 첫 공개 릴리즈 device scope는 `iPad landscape only`로 유지한다.

## 현재 전제
- Apple/TestFlight 상태는 시간 민감하므로 실제 업로드 직전 App Store Connect에서 다시 확인한다.
- 대표님 iPad에는 TestFlight 앱이 설치되어 있으므로 iPad 대상 빌드가 처리되면 바로 내부 테스트 흐름으로 넘어갈 수 있다.
- 빌드 device compatibility는 업로드되는 binary의 target settings를 따른다. 현재 public/TestFlight 기준은 `iPad only`.

## 현재 앱 설정
- Bundle ID: `com.taption.app`
- Display Name: `taption`
- Version: `00.00.06`
- Build: `15`
- Build: `14`
- Minimum OS: `iOS/iPadOS 18.0`
- Device families: `iPad only`
- iPad: 가로 고정, full screen 요구
- iPhone: 첫 공개/TestFlight 릴리즈 범위에서 제외
- Next device roadmap: `iPad portrait -> iPhone support`
- Version policy: `Docs/VERSIONING.md`

## 다음 업로드 전 수동 확인
1. App Store Connect 앱 레코드의 현재 공개 이름과 in-app display name `taption`을 혼동하지 않는다.
2. Bundle ID는 `com.taption.app`를 유지한다.
3. SKU는 `taption-ios-001`로 유지한다.
4. iPad screenshot, App Review note, metadata copy가 모두 `iPad landscape only` 범위를 말하는지 확인한다.
5. 내부 테스터와 내부 테스트 그룹에 최신 빌드가 붙는지 확인한다.
6. 첫 빌드가 올라오면 iPad TestFlight 앱에서 초대를 수락한다.

## 현재 상태
- 대표님 iPad에는 TestFlight 앱 설치 완료.
- Apple Developer Portal에 `com.taption.app` App ID 등록 완료.
- Release Archive 생성은 성공.
- Local IPA export도 성공 (`Reports/Logs/testflight-export.log`).
- iPad 가로 고정 설정의 Store validation warning은 `UIRequiresFullScreen`으로 해결.
- App Store Connect의 앱 레코드/테스터/빌드 처리 상태는 외부 시스템이므로 실제 업로드 직전 다시 확인한다.

현재 rerun logs: `Reports/Logs/testflight-archive.log`, `Reports/Logs/testflight-export.log`
  (직전 기록: `Reports/Logs/testflight-archive-rerun-2026-05-28.log`, `Reports/Logs/testflight-export-rerun.log`, `Reports/Logs/testflight-export-rerun-2026-05-28.log`), `Reports/Logs/testflight-readiness-2026-05-28.log`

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
- Upload 실패: App Store Connect 앱 레코드 상태, API 키 권한, bundle ID 중복 여부를 본다.
- iPad 미노출: TestFlight 처리 대기, 내부 테스터 초대, 빌드 승인 상태를 본다.
