# 미완료 검증 근거

`temp.md`에 남은 요청별 수용 기준을 둔다. 이 파일은 아직 판정하지 못한 조건과 근거 위치만 기록한다. 완료된 구현·배포·검사 상세는 각 `ios/Reports/` 산출물과 Git 기록에 있다. 시뮬레이터 통과를 실기기 동작으로 간주하지 않는다.

## 화면·입력

- `QEP013B448`: 6개 소스 구현과 대기열/메뉴/출력 집중 검사 132/132, 최종 전원 분류·미리보기·실패 기록 iPhone 8/8을 통과했다. iPad·iPhone 각각 하단·두 슬라이더 조작/재열기·출력 위 팝업/폴더 피커의 정확한 3개 selector별 PASS. 후속 `REL013C449`의 00.03.19 (323)은 버전 체크포인트 1/1, archive/IPA 버전·dirty 소스·서명 확인을 거쳐 TestFlight `VALID`·`IN_BETA_TESTING`, Internal 그룹 연결·테스터 1명 가시성을 확인했다. 동일 앱 소스를 후속 main 커밋 `9839486d1`로 정상 푸시하고 원격 SHA 일치·깨끗한 작업 트리를 확인했다. 실제 사용자 영상의 충전 미연결 처리·실시간 영상/자막·청취·싱크·열/메모리와 앨범/폴더 출력은 물리 설치·동작 검증 전까지 남긴다. 근거: `ios/Reports/QEP013B448/result.md`, `ios/Reports/REL013C449/result.md`, `ios/Reports/GIT013D450/result.md`.

- `SIL013X444`: iPad 한국어 화면과 사용자 영상의 VAD·무음 삭제 후 자막/음성 싱크가 남았다. iPhone 작은 팝업의 두 슬라이더 조작·재열기는 `QEP013B448`의 해당 selector에서 PASS다. 근거: `ios/Reports/SIL013X444/result.md`, `ios/Reports/QEP013B448/result.md`.
- `VPC013W443`: iPhone 시뮬레이터의 번역 안내창이 가린 세로 미리보기 실제 화면과 물리 기기 배치를 확인해야 한다. 근거: `ios/Reports/VPC013W443/result.md`.
- `TRN013V442`·`HDR013T435`: iPhone 전환창 실제 진입, 모든 효과 카드 중간 프레임과 출력의 일치, 사용자 iPad의 전환 방향·재편집·색감이 남았다. `IMG_2153` 원본의 HDR 종류·동적 메타데이터와 전환 전/중/후 색 비교는 원본 접근이 필요하다. 근거: `ios/Reports/TRN013V442/result.md`, `ios/Reports/HDR013T435/result.md`.
- `QUE013P434`: 사용자 iPad에서 대기열 박스의 좌우 여백과 실제 터치 영역을 확인해야 한다. 근거: `ios/Reports/QUE013P434/result.md`.
- `VAD013D433`: 사용자 프로젝트의 VAD 표시 ON/OFF, 결과 없는 영상의 분석·취소·발열, 저장·재실행·재열기와 기존 자막/컷 불변을 확인해야 한다. 근거: `ios/Reports/VAD013D433/result.md`.
- `FCK012B414`·`KEY012P405`·`KEY011G403`: 실제 외부 키보드의 F2·방향키·Shift+Enter·Esc, 한글 조합, 편집 포커스와 합치기 팝업 취소/확정이 남았다. 개별 조건은 `temp.md`의 KEY 항목을 따른다. 근거: 해당 ID의 `ios/Reports/`.
- `RUN012T409`: iPhone 세로 더보기와 iPad 최근 카드의 실제 탭/저장, 작은 화면·큰 글꼴·VoiceOver·실제 키 입력이 미관측이다. 근거: `ios/Reports/RUN012T409/result.md`.
- `HLP005F323` 및 이전 UI 요청: 도움말 28개 실제 재생과 단축키 도움말의 조합키·제목 줄맞춤, iPad/iPhone 손 입력·청취·접근성은 해당 `temp.md` 조건대로 남긴다. 근거: `ios/Reports/HLP013K436/result.md` 및 각 요청의 `ios/Reports/`.

## 컷·자막

- `SIL013C430`·`REV013M438`·`RCV013A447`: 실제 iPad의 VAD→무음 컷→STT→영상 컷 분석 전체 흐름, 자막·음성 싱크·발열과 장시간 출력/취소가 남았다. 기존 컷과 최종 정확 프레임 복구를 함께 보존하는 소스 경로는 `RCV013A447`에서 구현했고, iPad 시뮬레이터 27/27·iPhone 6/6 집중 검사와 정확한 selector·실행 수 확인을 통과했다. 수동·무음 출처, 삭제/재배열 원본 구간의 저장·재열기, 자막 편집·취소·Undo 근거는 `ios/Reports/RCV013A447/result.md`에 있다. 이는 사용자 긴 영상의 물리 동작 완료가 아니다. 이전 근거: `ios/Reports/SIL013C430/result.md`, `ios/Reports/REV013M438/result.md`.
- `CUT013P432`: +1…+3의 엄격한 정확도·시간 순서는 입증되지 않았다. 동일 29:56 영상의 iPad 첫 화면 컷·전체 시간·오탐/누락·자막 스냅·저장/재열기·메모리·발열·취소 A/B가 남았다. 근거: `ios/Reports/CUT013P432/result.md`.
- `CUT012B408`·`CUT011P388`: NAS 입력과 기존 iPad 결과의 바이트/경로 동등성이 미입증이다. 256격자 정확도, 실제 iPad의 첫 결과·조건부 추가 검사·자동 스냅·저장/재열기와 기본 빠른 경로 승격은 보류한다. 근거: `ios/Reports/SIM012V418/result.md`, `ios/Reports/CUT012B408/result.md`.
- `CUT010F378`·`CUT010S379`: 2177프레임 거부의 앱 최종 게시 결과와 5456프레임 LED 화면 변화/실제 점프컷 구별은 원본으로 다시 확인해야 한다. 근거: `ios/Reports/CUT010F378/`.
- `STT011Q387`·`STT011G385`·`STT010M382`: 전체 음성·자막 대조, 빈 무음 구간 STT2 실제 추론, 34~37초 인사말, 재생성·저장 후 개선률과 청취가 남았다. 312 물리 실행의 STT2는 thermal gate로 0행이었다. 근거: `ios/Reports/SIM012V418/result.md`, `ios/Reports/STT011Q387/result.md`, `ios/Reports/STT011G385/result.md`.

## 대기열·출력·파일

- `QUE013U441`·`QEX013P429`: 물리 iPad에서 단일 폴더 피커 뒤 개별/통합 SRT·MOV·사진 출력, 컷 편집 프레임/음성 싱크와 취소·재열기를 확인해야 한다. iPhone 시뮬레이터의 접기 탭 후 목록 잔류도 원인·실기기 판정이 남았다. 근거: `ios/Reports/QUE013U441/result.md`, `ios/Reports/QEX013P429/result.md`.
- `QSV013M428`: 실제 대기열 완료 항목의 저장 버튼, 개별/그룹 게시와 사용자 항목 재열기를 물리 iPad에서 확인해야 한다. 근거: `ios/Reports/QSV013M428/result.md`.
- `QOP013L426`: 같은 iPad 항목의 개선 전후 열기 시간·화면 표시·저장/재열기를 계측해야 한다. 기존 프로젝트 적용 기준은 11.102초와 2.300초다. 근거: `ios/Reports/QOP013L426/result.md`.
- `QUE012P421`: 실제 12분 큐 영상의 첫 컷·전체 처리 시간, SRT/MOV 출력·재열기와 열/메모리를 검증해야 한다. 통제 영상의 시간 단축을 사용자 영상에 외삽하지 않는다. 근거: `ios/Reports/QUE012P421/result.md`.
- `QUE012S420`: 폴더 전체 추가 후 실제 iPad에서 시작을 눌렀을 때 재선택 창 없이 처리·저장·재열기되는지 확인해야 한다. 근거: `ios/Reports/QUE012S420/result.md`.
- `LLC003S297`·`LLC929F253`: 실제 iPad 촬영 원본과 장시간 HEVC의 스마트 컷 경계·AAC 싱크·품질·청취·발열을 검증해야 한다. 근거: `ios/Reports/SCT013S431/result.md`.
- `FCK012A413`·`FCK012D416`·`FIL012S407`: iPad Files/provider의 CP949/EUC-KR SRT 미리보기·가져오기, WebVTT 저장, 기존 공개 폴더 복구와 다른 앱 파일 연결을 확인해야 한다. 근거: 각 ID의 `ios/Reports/`.
- `FCK012C415`: 선택형 음량 표준화의 실제 iPad 전체 영상·Opus 출력, 중단/백그라운드, 청취·발열·배터리가 남았다. 근거: `ios/Reports/FCK012C415/`.
- `PRJ012S406`·`PRJ006F339`: 사용자 iPad의 실제 문서 용량 회수, 외부 참조·권한 거부, 삭제 뒤 재실행·재열기가 남았다. 근거: `ios/Reports/PRJ012S406/result.md`, `ios/Reports/PRJ006F339/`.

## 장시간·기기

- `IPD012R423`: i7의 STT2 ON MP4 20건 중 마지막 관측에서 남은 15건의 완료, 결과물 재열기·청취와 장시간 열·배터리를 확인해야 한다. 근거: `ios/Reports/IPD012R423/result.md`.
- `QUE005B337` 및 기존 큐 요청: 짧은 SD 두 영상의 백그라운드 전체 완료는 0/2다. 실제 원본·권한·만료·GPU/lease 원인을 분리하고 큐 저장·재개·출력·보존을 확인해야 한다. 근거: `ios/Reports/QUE005B337/` 및 관련 큐 ID의 `ios/Reports/`.
- `BGR920A001`·`AVS920D001`: 장시간 영상 출력과 120,000프레임 초과 원본은 `temp.md`의 미완료 기준대로 유지한다. 근거: 각 ID의 `ios/Reports/`.
