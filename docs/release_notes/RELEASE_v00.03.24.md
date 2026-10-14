# Taption 00.03.24 (328)

- Release app version: `00.03.24`
- Document version: `00.03.24-ios`
- App build number: `328`
- Request: `REL014C470`. 승인된 그룹 삭제/추적, 자동자막 저장/복원, 하단 팝업 변경을 main 커밋·푸시 후 TestFlight Internal로 배포한다.
- Candidate source: clean main `2d0463365adaf6a0ebaaef8d03c47871a2f644e1`. 승인 변경/버전 체크포인트를 커밋·푸시한 뒤 같은 SHA로 archive/IPA를 생성했다. 후속 배포 기록 문서 커밋은 앱 소스 SHA가 아니다. 근거: `ios/Reports/REL014C470/result.md`.

## Changes

- 그룹 프로젝트 삭제 메뉴에서 대상을 잃던 순서와 메뉴 닫힘/확인창 인계를 수정한다. 그룹 생성·삭제와 대기열 가져오기 단계에 작업 ID, 진행 상태, 실패 사유와 소요 시간을 연결한다.
- 자동자막 저장 버튼이 사용자 기본값을 저장하도록 연결한다. 앱 시작 때 불러온 설정을 새 영상 열기에서 공장 기본값으로 덮던 경로를 수정한다. 저장 전후의 변경 항목을 로그로 남기며, 변경이 없으면 `변경사항 없습니다`를 표시한다.
- 번역 기본값은 언어·출력 형식·서비스·모델을 복원하며 프로젝트별 생성 결과와 요청/응답은 제외한다. 저장 실패는 성공 로그나 비교 기준 갱신으로 처리하지 않는다.
- 시스템의 내보내기 음량 표준화·목표 음량을 다른 설정과 같은 카드/토글/조절 컨트롤로 통일한다.
- 대기열 SRT/영상 목적지 팝업을 메인 하단 메뉴바 바로 위에 표시한다. 영상 다중 선택, SRT 기본 저장 및 출력 동작은 유지한다.

## Evidence status

- PRJ014Y466 집중 검사 정확 23개와 그룹 삭제/폴더 선택 UI의 통과 증거를 재사용한다. 취소/확정, 원본/SRT 해시 보존, 생성/삭제/실패 추적 근거가 있다.
- SET014A468 집중 9개·시뮬레이터 UI 2개의 통과 증거를 재사용한다. 저장 실패, 실제 설정 파일 재로드와 영상 열기, 큐 미리보기, 번역 기본값/결과 분리, 메뉴 재열기·앱 재실행 및 변경/변경 없음 로그를 확인했다.
- POP014B469 현행 팝업 배치의 출력 UI 정확 1/1 PASS를 재사용한다. 카드 전체 표시, 메뉴바 비가림, 다중 선택·닫기/재열기·폴더 선택 취소와 큐 항목 보존을 확인했다. 서로 겹치는 실행을 전체 고유 통과 개수로 합산하지 않는다.
- 기능 소스 3,009개는 마지막 검증과 일치한다. 이번 변경은 버전 소유/활성 노트/배포 기록이며 기능 재수정은 없다.
- 328 버전/활성 노트/체크포인트 정적 일치 PASS. 정확 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1 실행·1 PASS, 실패/스킵/누락 0, zero-execution PASS. 검사 전후 입력 3,906개 변화 0이며 실제 앱 컴파일의 Swift 5·Xcode 27 호환 플래그와 index 비활성화를 확인했다.
- clean main 후보 커밋·푸시 및 원격 SHA 일치 PASS. Release archive와 IPA export exit 0, 버전·번들 ID·소스 SHA·서명 일치 PASS. archive 전후 입력 3,906개 변화 0. IPA는 Apple Distribution 서명, debugging false, beta reports true다. IPA 139,567,668 bytes, SHA256 `516ff6e3a200187a2f4f48b4656a68dac5a167013a1b4aba5f3a368337ac8f68`.
- archive 중 Xcode의 종료 코드 0/추가 출력 없음 진단 2건과 경고 824줄을 보존했다. 최종 exit 0, 산출물 서명·소스 일치 및 Apple import VALID를 각각 확인했다. 진단 때문에 소스·의존성을 변경하거나 같은 검사를 재실행하지 않았다.
- 업로드 UUID `c37f77c2-ff57-4cc9-934c-ecdb107b27ef`: 오류 0, BUILD/IMPORT VALID, INTERNAL_ONLY. ASC 00.03.24 (328)은 VALID/IN_BETA_TESTING이며 지정 Internal 그룹에 자동 연결, 테스터 1명 가시성을 확인했다. 수동 그룹 변경은 필요 없었다. `distribution-verdict.json`, `asc-build328.json`, `asc-group328.json`.
- 배포 결과는 후속 문서 커밋으로 main에 반영한다. 실제 기기 설치·TestFlight 클라이언트 다운로드·동작 검증은 이번에 수행하지 않았다.

## Candidate-specific unproved gates

- 실제 iPad/iPhone 설치·버전/SHA readback과 기존 사용자 설정 저장·재실행, iCloud 그룹 생성·삭제 및 새 추적 로그 관측은 이번 후보에서 아직 검증하지 않았다.
- 대기열 완료 항목 삭제의 입력 단계 실패 1건, 기존 MNU 소음 필터 소스 검사 실패 및 개별 메뉴/기기 입력 미완료 조건을 유지한다. 그룹 프로젝트 삭제 통과와 별도다.
- 앞선 후보의 사용자 영상 VAD/짧은 세그먼트, 전체 출력 완주·싱크/FPS·외부 폴더/앨범 전달과 성능/발열 미완료 조건도 유지한다. Internal 배포는 안정 공개 릴리스나 실기기 동작 완료 판정이 아니다.
