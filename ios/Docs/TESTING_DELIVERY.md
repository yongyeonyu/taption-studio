# 회사 iPad 테스트 배포 전략

## 목표
- 대표님은 회사 셀룰러 iPad에서 결과물을 확인한다.
- 현재 유료 Apple Developer Program 계정이 없으므로 TestFlight 업로드는 아직 불가능하다.
- 당장 확인은 Preview/시뮬레이터 스냅샷/짧은 실행 영상/보고서로 진행한다.
- 최종적으로 유료 개발자 계정 등록 후 TestFlight로 전환 가능한 구조를 유지한다.

## 1순위: 자동 스냅샷
- 회사 셀룰러 iPad에서 앱을 바로 설치할 수 없는 현재 조건의 기본 확인 경로다.
- 시뮬레이터에 앱을 설치하고 실행한 뒤 PNG 스냅샷을 저장한다.
- 실행 스크립트:
```bash
Scripts/capture_simulator_snapshot.sh
```
- 기본 저장 위치:
```text
Reports/Snapshots/latest.png
```

## 2순위: 직접 연결 설치
- 집 MacBook Air에 iPad를 연결할 수 있을 때 사용한다.
- Xcode 서명, Developer Mode, 프로파일 신뢰가 맞으면 가장 빠르다.
- 유료 개발자 계정이 없어도 로컬 개발용 설치는 가능할 수 있지만, 회사 셀룰러 iPad로 원격 배포하는 대체 수단은 아니다.
- 실행 스크립트:
```bash
Scripts/install_connected_device.sh
```
- 특정 기기를 지정할 때:
```bash
DEVICE_ID="<device-id>" Scripts/install_connected_device.sh
```

## 3순위: TestFlight 전환
- 반복 테스트가 늘어나면 TestFlight를 기본 배포 경로로 전환한다.
- 이 경로는 Apple Developer Program 유료 계정 등록 후에만 진행한다.
- App Store Connect 앱 등록, 번들 ID, 서명 인증서, 빌드 번호 정책을 준비한다.
- 내부 테스트 안정화 후 외부 테스트 또는 출시 심사 단계로 이동한다.
- 대표님 iPad에는 TestFlight가 설치되어 있으므로, 유료 계정 전환 후 바로 App Store Connect 앱 생성과 첫 archive/export/upload 검증으로 넘어간다.
- 세부 절차는 `Docs/TESTFLIGHT_SETUP.md`를 기준으로 한다.

## 운영 기준
- 자동 작업은 먼저 스냅샷을 남긴다.
- 대표님이 회사 iPad로 직접 설치해야 할 단계가 오면 직접 설치 스크립트 결과를 보고한다.
- 직접 설치 실패 시에는 실패 원인을 `Reports/Morning/latest.md`에 남기고 스냅샷으로 대체 확인한다.
- 첫 기능 검증은 `메인 화면에서 SRT/영상 열기 -> 자막 에디터 표시 -> 비디오 플레이어 로드 -> 최소 재생 메뉴 동작` 순서로 본다.
- 이 단계에서는 플레이어 고급 메뉴보다 로드/표시/재생 여부를 우선 검증한다.
- 자동 검증 세부 로그는 대표님께 길게 보고하지 않고 `Reports/Automation/latest.jsonl`에 Codex가 읽기 좋은 JSON Lines로 남긴다.
- UI/UX 자동화 식별자와 로그 정책은 `Docs/AUTOMATION_LOGGING.md`를 기준으로 한다.

## TestFlight 준비 체크리스트
- [x] Apple Developer Program 유료 계정 활성화 및 App Store Connect provider 확인
- [ ] App Store Connect 앱 생성
- [ ] 내부 테스터 계정 정리
- [ ] IPA export 테스트: provider/profile 준비 후 재시도
- [ ] TestFlight 업로드 테스트

Historical rerun memo (pre-current-build / pre-current-identity):
- 2026-05-29 rerun `ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  는 current `00.00.01` archive를 다시 성공시켰다.
  (로그: `Reports/Logs/testflight-archive.log`)
- 그 직후 `ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  는 여전히 `No Accounts` + `No profiles for 'com.taption.app' were found`
  로 실패했다.
  (로그: `Reports/Logs/testflight-export.log`)
- 2026-05-28 rerun `ALLOW_PROVISIONING_UPDATES=1 Scripts/archive_testflight.sh`
  는 current `00.00.01` archive를 다시 성공시켰다.
- 그 직후 `ALLOW_PROVISIONING_UPDATES=1 Scripts/export_testflight_ipa.sh`
  는 여전히 `No Accounts` + `No profiles for 'com.taption.app' were found`
  로 실패했다.
- 최신 로그: `Reports/Logs/testflight-archive-rerun-2026-05-28.log`, `Reports/Logs/testflight-export-rerun.log`, `Reports/Logs/testflight-export-rerun-2026-05-28.log`
- readiness log: `Reports/Logs/testflight-readiness-2026-05-28.log` (fresh archive `00.00.01`, current signing identity, export still blocked)

## 직접 설치 체크리스트
- [ ] 테스트 iPad가 집 MacBook Air에 물리적으로 연결 가능
- [ ] iPad Developer Mode 활성화
- [ ] MacBook Air에서 기기 신뢰 완료
- [ ] Xcode Signing Team 설정 완료
- [ ] `Scripts/list_test_devices.sh`에서 기기 확인
- [ ] `Scripts/install_connected_device.sh` 성공 확인
