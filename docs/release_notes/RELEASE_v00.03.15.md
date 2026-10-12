# Taption 00.03.15 (319)

- Release app version: `00.03.15`
- Document version: `00.03.15-ios`
- App build number: `319`
- Request: `IPD012R423`. iPad에서 확인된 저장 공간 점유와 최근 항목 복구·제거 문제를 수정하고 i7 대기열을 검증한다.
- Candidate source: 이 릴리스 노트와 버전 변경을 포함해 main에 고정한 앱 소스 커밋. 정확한 전체 SHA는 `handoff/`의 이번 설치 주기와 `ios/Reports/IPD012R423/`에서 readback한다.

## Changes

- 앱 소유 기록이 있는 Photos 작업 복사본은 관련 없는 외부 provider 북마크가 끊겨도 개별 참조 검사를 진행한다. 원본 사진의 접근성, 파일 동일성, 실제 프로젝트·대기열 참조 보호 조건은 유지한다.
- 최근 `mediaSession`의 SRT bookmark가 새 앱 Documents로 복원되면, 원래 SRT와 같은 폴더에 있던 동반 영상만 재연결한다.
- 홈의 최근 `mediaSession`에 목록 제거 명령을 추가한다. 목록 기록만 제거하며 SRT·MOV 사용자 파일은 유지한다.

## Evidence status

- 318 설치와 실제 캐시 비우기로 35,235,119,400B 작업 복사본이 남은 원인, 최근 항목 2건의 저장 경로 문제, i7 MP4 20개의 기존 대기열 포함 상태를 확인했다. 근거는 `ios/Reports/IPD012R423/result.md`에 있다.
- 319 변경의 iPad 시뮬레이터 집중 검사에서 최근 항목과 생성 문서 소유권 검사 32개가 통과했다. 이 결과는 iPad의 실제 삭제·복구·STT2 실행 증거와 구분한다.
- 319 버전 체크포인트 `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1/1 PASS.
- clean main `2ec7f9c133505793fcbba98bc075edcc95acbc54`의 기기 빌드·설치·실행·전체 SHA readback을 확인했다. 최근 `mediaSession` 두 건의 SRT/MOV 재연결·오래된 카드 제거·재실행과 원본 파일 해시 보존을 실기기에서 확인했다.
- 앱 캐시 비우기는 원본·참조 보호 조건 때문에 35,235,119,400B 분석 복사본을 회수하지 않았다. 대표님이 별도 보존 불필요와 NAS 완성본 보유를 명시한 후 iPad Files에서 해당 MP4 한 개를 최근 삭제 항목까지 제거했다. SRT는 유지됐고 iPadOS Taption Studio 사용량은 40.7→5.47GB로 줄었다. 사용자의 다른 프로젝트와 57/78 대기열은 삭제하지 않았다.
- I7의 MP4 20개가 큐에 들어 있고 STT1 Large Multilingual/STT2 Large V3 Turbo 전체 비교가 켜져 있다. 이전 실패 2건을 포함한 5건이 STT2까지 완료됐다. 다섯 항목의 SRT/MOV 10개를 다시 읽어 큐 proof와 파일 크기·SHA-256·cue 수·영상 길이를 확인했다. 23:29 KST 기준 1건 분석·14건 준비 상태로 큐가 계속 실행 중이다. 물리 근거는 `ios/Reports/IPD012R423/result.md`에 둔다.

## Candidate-specific unproved gates

- 동일 iPad의 남은 I7 MP4 15건 STT2 전체 완료, 출력 재열기, 장시간 열·메모리·배터리와 실제 자막 청취/정확도.
- 캐시 비우기가 보호하는 분석 복사본을 원본 사진의 부재·참조 중 어느 조건 때문에 보존했는지는 미진단이다. 이번 용량 회수는 대표님이 특정 파일 삭제를 승인한 뒤 Files에서 수행한 일회성 정리다.
