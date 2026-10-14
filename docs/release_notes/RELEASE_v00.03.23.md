# Taption 00.03.23 (327)

- Release app version: `00.03.23`
- Document version: `00.03.23-ios`
- App build number: `327`
- Request: `REL014X465`. 승인된 통합 변경을 main에 커밋·푸시하고 TestFlight Internal로 배포한다.
- Candidate source: INT014W464에서 고정·검증한 통합 변경 66개 경로와 이번 버전 체크포인트. clean 후보의 전체 SHA와 파일 해시는 `ios/Reports/REL014X465/`에 기록한다. 배포 결과만 기록한 후속 문서 커밋과 앱 소스를 구분한다.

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
- 327 버전·문서 정적 일치 PASS. `TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 정확 1/1 PASS, 실패/스킵/누락 0, zero-execution PASS다. 실행 전후 3,901개 고정 입력이 일치하고 실제 컴파일의 Swift 5 및 Xcode 27 호환 플래그를 확인했다. clean main 커밋/푸시, archive/IPA 서명·소스 확인, 업로드·ASC 처리·Internal 가시성은 다음 단계에서 각각 기록한다.

## Candidate-specific unproved gates

- 실제 iPad/iPhone 설치·버전/SHA readback, 사용자 영상 VAD 표시·저장/재열기, 1프레임 생성/분할과 세 종류 MOV의 완주·싱크/FPS·앨범/외부 폴더 전달은 아직 이번 후보로 검증하지 않았다.
- 팝업 삭제 확인과 홈 길게 누르기 입력은 이전 자동화에서 메뉴 진입 전 막혔으며, 화자/아바타 등 개별 메뉴와 실기기 입력도 미확인이다.
- 실제 i7 영상의 전체 출력 시간·메모리·발열은 미확인이다. 정지 자막 평가 CPU 개선 수치를 전체 영상 출력 속도 개선으로 간주하지 않는다.
- 이전 `temp.md`의 청취·품질·백그라운드·복구 및 기기별 미완료 조건은 유지한다. TestFlight Internal 배포는 안정 공개 릴리스나 실기기 동작 완료의 판정이 아니다.
