# Taption 00.03.25 (329)

- Release app version: `00.03.25`
- Document version: `00.03.25-ios`
- App build number: `329`
- Request: `DEV014R477`. 연결된 iPad에서 앞선 최적화와 자막 선택 기능을 확인하기 위한 다음 후보를 준비한다.
- Candidate source: 대표님의 명시적 main 커밋·설치·검증 승인에 따라 이 329 버전 컷 커밋을 후보로 확정한다. 커밋 직후 전체 SHA와 clean 상태를 `ios/Reports/DEV014R477/candidate-commit.json`에 기록하고 그 HEAD에서 빌드한다. 기존 설치본은 별도로 읽은 00.03.24 (328)이며 새 후보의 readback과 구분한다.

## Changes

- 인식용 오디오 변환 중 RMS/peak 측정값을 재사용해 조건이 맞는 입력의 전체 재읽기를 줄인다. 준비 단계·샘플 진행률과 병렬 작업의 남은 상태를 표시한다. 조건이 다르면 기존 측정 경로를 유지한다.
- 투명 자막 영상의 제한된 프레임 준비/인코딩 중첩과 BGRA 직접 그리기를 적용한다. 대기열은 실행별 동일 입력의 출력 준비를 재사용하며 현재 파일부터 저장한다. FPS/PTS·alpha·품질 설정과 취소/메모리 제한을 유지한다.
- 기존 자막이 있는 편집기 또는 대기열에서 자막 영상·자막+컷 영상을 선택하면 기존 자막 사용/자막 새로 생성/취소를 묻는다. 새 생성은 현재 설정으로 한 번 완료한 후 선택 출력으로 이어진다. 대기열 자막 없는 항목은 정상 처리하고 편집된 컷과 이전 프로젝트 사본을 보존한다.

## Evidence status

- QUE014A472의 오디오 집중 7 tests와 앱 정확 selector 11개 PASS를 재사용한다. PCM 동일성과 fallback/취소/진행 상태 근거가 있으며 Mac의 구성요소 시간 감소를 iPad 전체 성능으로 확대하지 않는다.
- QEP014A474의 파이프라인 패키지 5개 및 고유 앱 selector 17개 최신 PASS를 재사용한다. 제한된 Mac 4K/희소 입력의 HEVC-alpha 중앙값 8.41% 감소·decoded 픽셀/PTS/길이/alpha 동일과 시뮬레이터 그리기 구간 감소는 실제 iPad 완주 속도 증거가 아니다.
- QUE014R476의 고유 정확 selector 19개 최신 PASS, 실패/스킵/누락 0이다. 기존 자막 사용/새 생성/취소, 중복 선택·늦은 완료·실패·문서 변경 차단, 큐의 완료/미완료 혼합 처리와 원본 사본 보존, 편집된 단일 trim 인식 입력을 확인했다. iPad 시뮬레이터 팝업 및 SRT 폴더 취소 UI 2개를 포함한다. 초기 결함·fixture 전제 실패와 수정/재검사 근거를 보존했다.
- 329 버전/활성 노트/체크포인트 정적 일치 PASS. 정확 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1 실행·1 PASS, 실패/스킵/누락 0 및 zero-execution PASS. 검사 입력 3,813개 불변, 버전 소유 3개 외 기능 소스 불변을 확인했다. 버전 검사 후 기능 소스 변경 없이 이번 후보 커밋에 포함한다. `ios/Reports/DEV014R477/selector-proof-r1.json`, `source-integrity-r1.json`.
- 실기기 연결/설치 앱 조회: iPad Pro 12.9-inch (6th generation), iPadOS 27.0.1, localNetwork, Developer Mode Enabled. 설치 앱 com.taption.studio 00.03.24 (328)을 읽었다. 329 빌드/설치/실제 상호작용으로 세지 않는다.
- 대표님이 main 커밋 후 iPad 설치·검증을 승인했다. 푸시·archive·TestFlight 업로드/처리/Internal 상태 변경은 이번 승인 범위에 없다. TestFlight 328의 기존 VALID는 이 변경의 배포 증거가 아니다.

## Candidate-specific unproved gates

- 승인된 clean 후보 SHA 확정 뒤 실기기 빌드/서명/설치·버전/전체 SHA readback. 기존 사용자 큐·프로젝트·원본 보존을 비교한다.
- 실제 iPad의 자막 사용/새 생성/취소와 완료·미완료 혼합 큐, 자막 영상/자막+컷 영상 저장 완주, 현재 설정 적용 및 편집 컷 유지. 시뮬레이터/테스트 대역 결과를 실제 Whisper 인식과 영상 저장 결과로 대신하지 않는다.
- 같은 사용자 입력/설정의 인식 준비·전체 처리 및 출력 시간·peak memory/발열, 자막/음성 싱크·아바타·투명도/FPS와 파일/앨범 전달. 328 로그에서 확인된 STT2 전체 비교/빈 구간 복구 비용은 앞선 오디오·영상 최적화와 구분한다.
- 앞선 후보의 미완료 1프레임/짧은 세그먼트·VAD 표시, 그룹 삭제/저장 복원, 기타 물리 입력 조건은 각 temp/test 항목에 유지한다. 이번 자막 선택 구현이 그 조건을 자동으로 완료시키지 않는다.
