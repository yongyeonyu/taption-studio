# Taption 00.03.33 (337)

- Release app version: `00.03.33`
- Document version: `00.03.33-ios`
- App build number: `337`
- Request: `ALL015R481`. 기존 142개 미완료 조건의 실행, main 커밋·푸시, 실기기 검증과 TestFlight Internal 전달. 공개 심사 제출은 제외한다.
- Candidate source: 버전 checkpoint를 포함하는 main 커밋. 전체 SHA와 clean 상태는 `ios/Reports/ALL015R481/candidate337-commit.json`에 기록한다.

## Changes

- `PRJ015R493`: 이전 앱 컨테이너의 관리 프로젝트 경로를 정확한 상대 경로와 기존 외부 북마크 우선순위로 복구한다. 동명 외부 프로젝트와 다른 컬렉션을 합치지 않는다.
- `VAD015S492`: 직접 원본 재생 경로에서 프로젝트별 VAD 결과 없음·저장된 빈 결과·저장된 발화 범위를 구분한다. 이전 프로젝트 상태를 물려받지 않는다.
- 대기열 확장 높이 예산을 조정해 충분한 영역에서 완전한 카드 3개가 보이게 한다. 작은 화면의 clamp와 독립 스크롤은 유지한다.
- 프로젝트 내보내기 대상 선택을 기존 공통 팝업 선택 컨트롤로 통일하고 자식 접근성 식별자를 보존한다. 도움말 검증 경로와 캡처만 수정하며 배포 도움말 자산은 교체하지 않는다.

- `PRJ015A488`: 현재 처리 파일로 미리보기 식별 정보를 갱신해 두 번째 큐 파일을 편집 없이 Home으로 나갈 때 불필요한 개별 프로젝트가 생성되는 문제를 수정했다. 현재 job/item/execution과 편집기 소유권을 확인한다. 출력 경로와 이름 충돌 검사는 기존 editor 프로젝트 저장소를 함께 사용한다.
- `VAD015P489`: 프로젝트의 비동기 composition 파형 갱신이 복원된 VAD 발화 구간을 지우지 않도록 보존 의도를 전달한다. 메타데이터가 없는 프로젝트는 이전 발화 구간을 비운다. 재분석·정밀도·프레임 의미를 바꾸지 않는다.
- `PRJ015C490`: 자동 저장의 기준선 갱신이 실행 중인 자기 task를 취소하지 않게 해 그룹 자식의 편집 영수증/큐/컬렉션 게시까지 완료한다. 해시와 실제 취소 검사는 유지한다.
- 335의 같은 세션 그룹 목록 등록과 편집기 팝업 반환 경계 수정 및 이전 후보의 수정은 유지한다. 전체 큐 파일별 출력, 영상3종 다중 선택, SRT 기본 저장과 프로젝트 형식은 유지한다.

## Evidence status

- 337 후보 e936b885f7eb0d79ad0217b9891de69c7662fc4c의 버전/checkpoint1개·device Debug·Release archive/서명·iPad 설치/실행 fullSHA 확인을 완료했다. TestFlight337은 VALID/READY_FOR_BETA_TESTING이며 Internal 그룹·테스터1명 가시성을 확인했다. iPad TestFlight337은 사용자가 직접 설치·열기 후 Device Hub 버전 화면과04:09:04Z 실행 로그 fullSHA 일치로 확인했다. 아래 명시된 추가 실제 동작과 iPhone337은 별도 미완료다. 근거 `ios/Reports/ALL015R481/release337/` 및 `test.md`.
- 동결 소스009a007cc의 R22 최근 경로32개, R19 VAD4selector/10case, R21 대기열10개, R4 회전/접기 실제 UI1개 PASS를 해시 일치로 재사용한다. R8 출력 대상 iPad→MacBook→iPad 선택 및 대비, R23 registry2개, R10 도움말21/28 실제 탐색2개 PASS. 07/17 및28전체 동작은 미완료다.

- 정적 버전 검사와 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 실제 1개 실행 PASS. `checkpoint336-tests.json`에 정확한 실행 노드를 보존했다.
- R15 정확3selector/5case PASS: 연속 두 무오디오 파일의 미편집 자동 저장 제외/편집 예외, 저장 VAD 또는 빈 범위의 비동기 갱신 후 유지, 저장 프레임45/90 보존. `focused-r15-tests.json`, `focused-r15-source-freeze.json`.
- R17 정확3selector/3case PASS: 실제 편집모드 종료의 그룹 영수증/큐/컬렉션 게시를 두 번 완료하고 task 미취소·pendingPublication 해제를 확인했다. 일반 편집 종료 자동 저장과 명시적 그룹 저장 회귀도 통과했다. R16 신규검사의 optional Bool assertion 컴파일 실패는 수정 후 재실행했으며 실행 통과로 세지 않는다. `focused-r17-tests.json`.
- 335 실기기 그룹 자동 저장은 두 번 native파일만 기록하고 취소됐고, 수동 저장이 영수증 해시와 editGeneration을 복구했다. 이 근거는336 수정 전 재현이다. `group335-physical/autosave-repeat-1/`.
- 334 iPad i7: 실제20파일을17완료/3발화없음으로 완주했다. 시작부터 외부SRT 마지막 전달까지68분1.859초. SRT20개/2,172cue의 순서와 문구 일치, 체크포인트 대비 최대1ms 차이와 최종LF 차이는 formatter 경로로 구분했다. 20분7초/22분19초 원본 포함, VAD ON/CUT OFF. 지속 RSS/열·영상출력·인식 품질의 통과를 뜻하지 않는다. `ipad334-i7-external-output/`.
- 335 테스트 앱 NLE/컷 assertion 워크플로는 실패0으로 완료했다. 모델 호출이며 실제 제스처나 저장 FCPXML roundtrip은 아니다. `beta335-model-assertion-verdict.md`.
- 334 TestFlight VALID/Internal 그룹·테스터 가시성과 iPhone 실제 다운로드/실행/full SHA 확인은 이전 후보 근거다. 336의 배포나 설치를 대신하지 않는다.
- 333 동일0092 warm5 p50 20.011초/p95 21.936초/최대22.092초. 330 p50 21.472초 대비 관측값6.80% 감소이며 최초 STT2준비175.620초가 포함된197.776초 실행은 별도다. 품질/전체큐 개선율로 일반화하지 않는다.
- 버전 validator/checkpoint, clean main/원격SHA,337 build/서명/install/fullSHA, 물리동작, archive/upload/processing/Internal와 양기기 TestFlight설치는 각각 새 근거로 판정한다.

## Candidate-specific unproved gates

- `RCV015D491`: iPhone 검증 자료 전송 중 앱 데이터가 사라졌으며, 사용자가 현재 복구 상태를 수용하고 iPad 검증·다음 후보 배포를 계속하도록 2026-10-15 명시 승인했다. 역사적 지원 데이터 복원 불명확성은 알려진 제한으로 유지한다. 원본 프로젝트 13개/127개 파일과 환경설정은 보관본으로 복원하고 기기 readback 해시 일치를 확인했다. 아바타와 앱 지원 데이터의 원래 내용·추가 복구는 미확인이다. 제품 코드의 삭제 결함으로 분류하지 않는다. `mixed335-output/recovery/original-restoration-verdict.json`과 `test.md`에 별도 기록했다.
- 새 독립2파일 큐 완료→Home에서 미편집 개별카드 부재 및 같은세션 그룹등록. 실제 편집/명시 저장 예외와 원본 보존.
- 그룹 자식 첫/두번째 자동저장 saved=true, receipt proof·queue/collection editGeneration 일치, cold reopen 편집 유지.
- iPad i7 검증용0092 프로젝트 재열기 후 저장24VAD구간 유지, 표시OFF/ON/OFF, 후속 빈프로젝트에 이전 범위가 남지 않음.
- 혼합큐의 재사용/새생성·복수영상·폴더/앨범 전달과 Help28 실제동작/언어/테마/접근성의 남은 기준은 temp.md에 유지한다.
- NAS Audi20:50/Porsche29:56 원본의 해시와 전체 독립 decode는 확인했으나 앱 완주는 미완료다. 44:17/120,000프레임초과·별도21개/LRF 원본의 접근 부족, 실제SD·외부키보드·직접청취/손가락/트랙패드, 지속자원/Release성능의 미입증 기준을 수치나 시뮬레이터로 닫지 않는다. i7의20분초과원본과 해당 누락자료를 혼동하지 않는다.

- 새 후보에서 최근 프로젝트 열기/삭제 보존, VAD 프로젝트 전환/표시, 세로 카드3개·회전/접기, 출력 대상 선택/가독성을 Device Hub로 확인한다. 기존 사용자 자료는 설치 전후 보존 대조한다.

- `QUE015I495`: 원격 입력 검증 중0074가 보관 항목으로 이동해 큐20개로 표시됐다. 전체21개 자료는 유지됐고 정확 queue/collection 파일 복원·readback·재실행21/21을 확인했다. 보관 입력 원인은 미확정이며 독립 큐로 후속 검증한다. Device Hub 원격 클릭의 간헐적 `noWindowsAvailable`은 추가 UI 검증의 환경 제한으로 남긴다.
