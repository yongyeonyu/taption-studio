# Taption 00.03.23 (327)

- Release app version: `00.03.23`
- Document version: `00.03.23-ios`
- App build number: `327`
- Request: `REL014X465`. 승인된 통합 변경을 main에 커밋·푸시하고 TestFlight Internal로 배포한다.
- Candidate source: clean main `c65d661a7b9f6d4fca7869566a320d5cf3037eb7`. 통합 변경과 버전 체크포인트를 함께 커밋·푸시한 뒤 이 SHA로 archive/IPA를 생성했다. 배포 결과만 기록한 후속 문서 커밋은 앱 소스 SHA가 아니다. 근거: `ios/Reports/REL014X465/result.md`.

## Changes

- 대기열 전체를 원본별로 출력하며 SRT를 기본 저장한다. 자막 영상·자막+컷 영상·컷 영상은 여러 개 선택할 수 있고, 시작 전에 SRT 폴더와 선택 영상의 폴더/앨범 목적지를 확인한다.
- 대기열의 현재 파일·인식 구간·처리 단계와 출력 준비·렌더·저장 진행률을 표시한다. 검증된 자막의 출력 준비를 줄이고 정지 자막 계산을 필요한 경계에서 재사용한다.
- 출력 중 공유 캐시가 잘못 해제되는 경로와 파형 작업 실패 상태를 수정한다. 원본 FPS, 프레임 시각, 자막 동기화와 기존 프로젝트 저장 의미를 보존한다.
- 짧은 영상의 무음 초기 구간과 빈 자막 쪽 분할을 원본 1프레임까지 허용한다. 실제 텍스트 자막의 최소 길이와 VAD 최종 경계 정렬 규칙은 유지한다.
- VAD 표시 토글과 늦게 도착한 음성 구간이 기본 파형에 즉시 반영되도록 렌더 식별값을 수정한다.
- 앱 소유 선택·확인·길게 누르기 메뉴에 공통 테마 카드를 적용한다.

## Evidence status

- INT014W464의 현재 정본 앱·검사 컴파일과 대기열 다중 선택/SRT 목적지/취소 UI 정확 selector 1/1 PASS를 재사용한다. 소스 동결 해시와 입력·화면 근거가 있다.
- 변경되지 않은 소유자의 집중 검사 QLG 11개, QEX 14개, QEP 10개, QFL 10개, SGF 16개, VAD 5개는 각 보고서의 최종 정확 selector 결과를 재사용한다. 이 개수를 중복 없는 전체 회귀 통과 수로 합산하지 않는다.
- MNU 집중 검사 결과는 16 PASS/1 FAIL이다. 실패한 `MenuStyleConsistencyTests/noiseFilterUsesSharedPopupCardsAndFooterActions()`와 검사 대상 화면은 기존 HEAD와 같으며, 그 실패를 이번 배포에서 통과로 바꾸지 않는다.
- 327 버전·문서 정적 일치 PASS. `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 정확 1/1 PASS, 실패/스킵/누락 0, zero-execution PASS다. 실행 전후 3,901개 고정 입력이 일치하고 실제 컴파일의 Swift 5 및 Xcode 27 호환 플래그를 확인했다. clean main 커밋·푸시 및 원격 SHA 일치, 3,901개 고정 입력의 archive 전후 일치를 확인했다.


- 327 Release archive와 IPA 내보내기 최종 exit 0, 버전·번들 ID·Apple Distribution 서명·전체 소스 SHA 일치 PASS. IPA 139,433,796 bytes, SHA256 `043d3b7f2c0112bd8970593890ad97e7dd01f09f41367e5f5a9144362006ea04`. 디버깅 비허용과 beta reports 활성화를 확인했다.
- 아카이브 도중 종료 코드 0 명령의 출력 없음 진단 2건과 경고 824줄이 기록됐다. 원본 로그를 보존하며 진단을 없었다고 하지 않는다. 최종 archive exit 0과 서명/소스 검증 및 Apple import 결과는 각각 별도 확인했다. 이 진단 때문에 소스/의존성을 변경하거나 재빌드하지 않았다.
- 업로드 UUID `57489d9f-7cf6-44d6-8966-859dad4d2a42`: 오류 0, BUILD/IMPORT VALID, INTERNAL_ONLY. ASC의 00.03.23 (327)은 VALID/IN_BETA_TESTING이며 지정 Internal 그룹에 자동 연결됐고 테스터 1명 가시성을 확인했다. `distribution-verdict.json`, `asc-build327.json`, `asc-group327.json`.
- 배포 기록은 후속 문서 커밋으로 main에 반영한다. 이번 설치·기기 실행·TestFlight 클라이언트 다운로드는 수행하지 않았으며 아래 실기기 조건은 유지한다.

## Candidate-specific unproved gates

- 실제 iPad/iPhone 설치·버전/SHA readback, 사용자 영상 VAD 표시·저장/재열기, 1프레임 생성/분할과 세 종류 MOV의 완주·싱크/FPS·앨범/외부 폴더 전달은 아직 이번 후보로 검증하지 않았다.
- 팝업 삭제 확인과 홈 길게 누르기 입력은 이전 자동화에서 메뉴 진입 전 막혔으며, 화자/아바타 등 개별 메뉴와 실기기 입력도 미확인이다.
- 실제 i7 영상의 전체 출력 시간·메모리·발열은 미확인이다. 정지 자막 평가 CPU 개선 수치를 전체 영상 출력 속도 개선으로 간주하지 않는다.
- 이전 `temp.md`의 청취·품질·백그라운드·복구 및 기기별 미완료 조건은 유지한다. TestFlight Internal 배포는 안정 공개 릴리스나 실기기 동작 완료의 판정이 아니다.
