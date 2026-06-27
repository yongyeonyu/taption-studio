# Local Test Fixtures

## 목적
- 대표님이 회사에서 직접 앱을 만지지 못하는 시간에도 Codex가 맥북에 있는 실제 SRT와 영상으로 검증한다.
- 자동 개발 배치 중간마다 스냅샷, 자체 테스트 결과, 로컬 fixture 상태를 보고한다.
- 테스트 파일은 저장소에 복사하지 않고 맥북 로컬 경로를 읽기만 한다.

## 기본 Fixture
- Video: `/Users/u_mo_c/Downloads/x5 test/백업/X5_시승기_편집중.MP4`
- SRT: `/Users/u_mo_c/Downloads/x5 test/백업/X5_시승기_편집중.srt`
- Config: `Config/local_test_fixtures.env`

## 확인 명령
```bash
Scripts/check_local_fixtures.sh
```

## 중간 체크포인트 명령
```bash
Scripts/run_progress_checkpoint.sh
```

## 산출물
- Fixture report: `Reports/LocalFixtures/latest.json`
- Fixture summary: `Reports/LocalFixtures/latest.md`
- Snapshot: `Reports/Snapshots/latest.png`
- Unit test log: `Reports/Logs/unit-tests.log`
- Simulator build log: `Reports/Logs/simulator-build.log`
- Snapshot log: `Reports/Logs/simulator-snapshot.log`
- Morning report: `Reports/Morning/latest.md`

## 운영 규칙
- 기능 구현 중간에도 화면 변화가 있으면 스냅샷을 남긴다.
- Core/UX 변경은 자체 테스트 결과를 남긴다.
- 파일 열기 기능 구현 이후에는 이 fixture pair를 실제 import 검증 기본값으로 사용한다.
- 긴 로그는 대표님께 보내지 않고 `Reports/` 아래에 보관한다.
