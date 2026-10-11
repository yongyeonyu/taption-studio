# Taption 00.03.12 (316)

- Release app version: `00.03.12`
- Document version: `00.03.12-ios`
- App build number: `316`
- Request: `REL012I410`. 검증된 현재 변경을 main에 커밋·푸시하고 TestFlight Internal 및 iPad로 전달한다.
- Source freeze: `ios/Reports/REL012I410/source-freeze.json`. 이 note를 포함한 후보 commit의 전체 SHA를 같은 Reports의 candidate.json과 빌드 provenance로 기록한다. 이후 결과 문서 commit은 설치 소스와 구분한다.
- Delivery scope: clean main 후보에서 archive/export/upload, ASC processing·Internal 그룹/테스터 표시와 iPad 설치·버전/build/source readback·정상 실행·기존 프로젝트/큐 보존. Developer 설치와 TestFlight client 설치는 별개다. 공개 App Store 제출 또는 stable public 전체 판정은 포함하지 않는다.

## Changes

- 일반 모드 위/아래 화살표는 현재 자막의 첫·마지막 유효 프레임으로 이동한다. 외부 키보드의 연필 버튼은 가로/세로에서 자막 세그먼트 편집에 진입한다. 무음 세그먼트도 Shift+좌우의 인접 자막 합치기 팝업을 사용하며 문구·정체성과 정확한 무음 프레임을 보존한다.
- 합치기 팝업 선택 테두리는 현재 테마와 버튼 배경의 보색/대비를 따른다. 단축키 JSON과 도움말에 현재 동작을 반영한다.
- 프로젝트 다중 선택·삭제를 추가한다. 캐시 정리는 참조·파일 정체성·현재 작업을 검사해 앱 소유의 미참조 생성 파일만 회수하고, 모델/원본/대기열/미완료 저장을 보존한다.
- Files 공개 위치는 프로젝트와 사용자 Avatars를 중심으로 운영한다. 확인된 앱 소유 모델/기본 아바타는 Application Support로 비덮어쓰기 이동하고 사용자 파일·복구 폴더를 보존한다. SRT 외부 열기는 독립 읽기 전용 미리보기로 연결한다.
- 컷 정밀도 선택을 대표8단계(−10,−5,−1,0,+1,+5,+6,+10)로 줄이며 기존 중간값은 명시적 선택 전까지 유지한다. 추가 검사의 인접 샘플 조회를 이진 탐색으로 바꾸고 기존 판정/FPS/프레임/저장 의미를 유지한다. 기본 봉인 엔진1.3.4와 원본 FPS/기본 분석 구간은 그대로다.256격자 실험 후보는 포함하지 않는다.
- iPhone 세로 재생 위젯의 오른쪽 버튼 잘림을 수정한다. 기존 버튼 크기/순서/동작을 유지하고 좁은 폭의 간격·여백과 floating footer 앵커를 조정한다.

## Evidence status

- KEY402 exact39, KEY403 exact59, KEY405 exact28, UIF404 앱15/패키지7, PRJ406 unique37, FIL407 unique35, CUT408 unique37의 해당 요청 소스/시뮬레이터 근거를 유지한다. 실행 간 중복과 각 source stage는 Reports/test.md에 분리되어 있으며 이를 하나의 합산 unique 실행으로 표현하지 않는다.
- 최종 RUN409 R2 집중60 + 변경 없는 실제 컷 실행기8의 합집합68 PASS, 누락/실패/스킵0. 현재 소스의 iPhone/iPad 가로·세로 재생9버튼, 줄바꿈/Enter·Undo/Redo와 iPad 독립 프로젝트의 저장·앱 재실행·제목 탭 재열기에서 문구/UUID/프레임/FPS 유지 PASS.
- 봉인1.3.4 Simulator 통제 영상32행 metadata 유지, +10 flash/hard/gradual/micro4종 exact PASS. micro−10/−5 미검출을 별도로 기록한다.4096 분할은 첫 backend 콜백81.530→40.773초, 전체81.533→90.725초이며 전체 속도 또는 정상 앱 첫 컷 화면 시간의 개선 PASS가 아니다.
- 새316 checkpoint, canonical archive/export/upload와 ASC/기기 전달의 결과는 이 요청 Reports 및 test.md에 실행 후 기록한다. 본 note의 작성만으로 설치/배포 PASS를 선언하지 않는다.
- 생성 localization check PASS, 영어2664/2664 authored·N/A0. 전체 한국어는2505/2664 authored·N/A159로 공개 한국어 shipping gate는 미충족이며 이번 Internal 전달과 구분한다. 변경된 한국어 문구의 기존 요청 검증은 유지한다.

## Candidate-specific unproved gates

- iPhone 세로 더보기 저장/팝업 닫힘과 최근 카드 중앙 터치, 전체 safe-area/VoiceOver/큰 글꼴,320pt 실제 화면. iPhone 가로 저장과 iPad 최근 제목 탭은 시뮬레이터에서 확인했다.
- 현재 소스의 실제 외부 키보드 F2/연필/Shift+좌우/Enter/Esc·IME/회전 조합. 합성 Esc와 XCTest F2→F1 매핑은 물리 입력 PASS가 아니다.
- 동일29:56 정상 앱의 첫 컷 화면·전체 시간/전체 정답·자막 스냅, peak memory/열/취소/백그라운드/동시 편집과 >120,000프레임 원본.256격자 pilot은 전체 정답 미통과로 기본 승격 NO_GO다.
- 실제 Files/provider·모델/아바타 migration과 기존 복구 루트,35.24GB 생성 복사본의 최종 원본/참조 검사·실제 할당 회수 및 iPadOS 저장 공간 갱신. 이름만으로 사용자 자료를 삭제/이동하지 않는다.
- STT2/빈 구간 재검증·누락 음성/전체 자막 품질·사람 청취 및 그 밖의 temp.md/test.md 입력별 gate. Internal 배포와 설치가 이 검증을 대신하지 않는다.
