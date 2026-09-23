# 새 대화 이어가기 프롬프트 · ALL923R001

Taption Studio 작업을 현재 저장소 상태에서 이어가세요. 경로는 `/Users/u_mo_c/Documents/taption studio`입니다. 대표님께 한국어 존댓말로 결과와 남은 제한을 간결하게 보고하세요.

## 복구 순서

1. `git status --short --branch`, `git rev-parse HEAD`, `ios/Taption/Core/Common/AppVersion.swift`, 해당 활성 릴리스 노트를 확인하세요. 원격·App Store Connect·iPad 상태는 필요할 때 새로 읽으세요. 과거 대화의 빌드·설치 상태를 현재 사실로 가정하지 마세요.
2. `.agents/skills/taption-resume-work/SKILL.md`와 수행할 작업의 관련 스킬만 읽으세요. 현재 제품 계약은 `docs/`, durable 미완료 결과는 `docs/planning_queue/ACTION_ITEMS.md`, 실기기 체크리스트는 `test.md`, 실행 증거는 `ios/Reports/`에서 필요한 항목만 찾으세요.
3. 같은 후보·같은 입력에서 이미 통과한 검사는 반복하지 말고, 첫 번째 미입증 게이트부터 진행하세요. 로그와 수치가 실기기 화면·청취·TestFlight 설치를 대체하지 않도록 구분하세요.

## 이어갈 승인 범위와 첫 미완료 게이트

- `PAD927A007`: 현재 Internal 빌드의 iPad TestFlight 클라이언트 설치·출처/버전 readback·실행을 확인하세요. 개발자 직접 설치와 TestFlight 설치를 구별하고, 로컬 프로젝트 삭제가 필요한 앱 제거는 수행하지 마세요. 호스트가 기기 터치를 제어할 수 없으면 가능한 readback을 먼저 하고 필요한 한 번의 사용자 동작만 요청하세요.
- `NSF922V001` / `VAD921D001`: 대표님 원본 Photos 프로젝트에서 음성 필터 On→VAD 시작/모두 시작→완료→Off/재적용→저장·재열기→재생을 확인하세요. Photos/Files 12개 입력 화면 실행, 취소·재시도·프로젝트 전환, peak 메모리와 크래시를 분리해 기록하세요. 합성 20초·1,250초 통과를 원본 프로젝트 통과로 올리지 마세요.
- `NSF922L002`: 동일 음량 원본/필터 비교 파일로 WebRTC, Clear Voice, 결합 필터의 말끝 손실·먹먹함·금속성 잡음을 청취 판정하세요. 이전 수치 미달 3건은 사용자 승인 없이 품질 통과로 닫지 마세요.
- `VAD922P240` / `TMP908P001`: iPad 실제 화면에서 편집 중 재생, retained waveform과 playhead 동기, 120 Hz 표시와 240 Hz 동기 입력 예산을 분리 측정하세요. 실제 Mac 복구본 재열기도 별도 확인하세요.
- `BGR920A001` / `AVS920D001` / `HLP908G003`: 백그라운드 번인·WebM 복구, 44.1 kHz 실제 콘텐츠 A/V 싱크, 도움말의 동작별 실제 화면·언어/테마·접근성을 `test.md`에 정의된 입력으로 확인하세요.

## 종료 기준

원인·해결·재현 가능한 증거를 같은 후보 버전/빌드/소스 SHA에 묶으세요. 확인된 PASS만 `test.md`에서 닫고 durable 작업은 `ACTION_ITEMS.md`에서 갱신하세요. 새 코드를 수정하면 소유자 범위를 먼저 정하고 관련 검사와 Xcode 27 직렬 빌드를 사용하세요. 새 배포가 필요할 때는 버전 계약·실기기·업로드 상태를 각각 확인하세요. 미확인 항목은 OPEN으로 남기세요.
