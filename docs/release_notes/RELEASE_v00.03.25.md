# Taption 00.03.25 (329)

- Release app version: `00.03.25`
- Document version: `00.03.25-ios`
- App build number: `329`
- Request: `DEV014R477`. 대표님이 승인한 main 커밋 후 iPad 설치·실동작 검증.
- Candidate source: `2b9eaa4f441c7b7307ae387351f9e540970a5986`. 정확 승인 49개 경로를 커밋하고 clean main에서 빌드했다. 뒤따르는 검증 문서 커밋은 새 앱 후보가 아니다. 기기 app_launched의 전체 SHA가 이 후보와 일치한다. `ios/Reports/DEV014R477/candidate-commit.json`, `install-readback-proof.json`.

## Changes

- 인식용 오디오 변환 중 RMS/peak 측정값을 재사용해 조건이 맞는 입력의 전체 재읽기를 줄인다. 준비 단계·샘플 진행률과 병렬 작업의 남은 상태를 표시한다. 조건이 다르면 기존 측정 경로를 유지한다.
- 투명 자막 영상의 제한된 프레임 준비/인코딩 중첩과 BGRA 직접 그리기를 적용한다. 대기열은 실행별 동일 입력의 출력 준비를 재사용하며 현재 파일부터 저장한다. FPS/PTS·alpha·품질 설정과 취소/메모리 제한을 유지한다.
- 기존 자막이 있는 편집기 또는 대기열에서 자막 영상·자막+컷 영상을 선택하면 기존 자막 사용/자막 새로 생성/취소를 묻는다. 새 생성은 현재 설정으로 한 번 완료한 후 선택 출력으로 이어진다. 대기열 자막 없는 항목은 정상 처리하고 편집된 컷과 이전 프로젝트 사본을 보존한다.

## Evidence status

- QUE014A472의 오디오 집중 7 tests와 앱 정확 selector 11개 PASS를 재사용한다. PCM 동일성과 fallback/취소/진행 상태 근거가 있으며 Mac의 구성요소 시간 감소를 iPad 전체 성능으로 확대하지 않는다.
- QEP014A474의 파이프라인 패키지 5개 및 고유 앱 selector 17개 최신 PASS를 재사용한다. 제한된 Mac 4K/희소 입력의 HEVC-alpha 중앙값 8.41% 감소·decoded 픽셀/PTS/길이/alpha 동일과 시뮬레이터 그리기 구간 감소는 실제 iPad 완주 속도 증거가 아니다.
- QUE014R476의 고유 정확 selector 19개 최신 PASS, 실패/스킵/누락 0이다. 기존 자막 사용/새 생성/취소, 중복 선택·늦은 완료·실패·문서 변경 차단, 큐의 완료/미완료 혼합 처리와 원본 사본 보존, 편집된 단일 trim 인식 입력을 확인했다. iPad 시뮬레이터 팝업 및 SRT 폴더 취소 UI 2개를 포함한다. 초기 결함·fixture 전제 실패와 수정/재검사 근거를 보존했다.
- 329 버전/활성 노트/체크포인트 정적 일치 PASS. 정확 `TaptionTests/TaptionTests/versionMatchesCurrentReleaseCheckpoint()` 1 실행·1 PASS, 실패/스킵/누락 0 및 zero-execution PASS. 검사 입력 3,813개 불변, 버전 소유 3개 외 기능 소스 불변을 확인했다. 버전 검사 후 기능 소스 변경 없이 이번 후보 커밋에 포함한다. `ios/Reports/DEV014R477/selector-proof-r1.json`, `source-integrity-r1.json`.
- canonical device Debug 빌드/서명 PASS, 소스 입력 3,813개 불변. iPad Pro 12.9-inch (6th generation)/iPadOS 27.0.1/localNetwork에 329 설치·실행·버전/전체 SHA readback PASS. 별도 진단 경로를 해제한 정상 재실행 기본 로그에서도 같은 후보를 확인했다.
- 실기기 큐 20개에서 선택창/취소와 기존·새 선택 후 SRT 목적지 진입을 확인했다. 독립 42.926초 사용자 프로젝트 사본에서 재사용→투명 영상 저장(렌더 1.064초, 인식 재실행 0), 새 생성→합성 영상 저장(출력 요청→파일 확정 47.065초), 새 생성→투명 영상 저장을 완료했다. 원래 큐와 native 파일 39개 바이트 동일.
- 실제 합성 파일 readback SHA/크기와 Photos asset ID, HEVC Main10 3840×2160·2573프레임 전체 decode·60000/1001 기준 PTS 및 자막 프레임을 확인했다. 원래 단일 클립의 소스/타임라인 0~2573프레임 경계가 유지된다. `ios/Reports/DEV014R477/device-verdict.json`, `ipad-burned-output-ffprobe.json`, `ipad-burned-video-packets.json`.
- 현재 설정(VAD ON·컷 분석 OFF·STT2 OFF·빈 구간 복구 OFF)의 첫 새 생성 95.066초 중 모델 준비 86.067초, 같은 세션 재실행 9.208초/모델 대기 0.000230초다. 오디오 준비 0.851/0.794초, 측정 재사용 true. 초기 모델 준비/재사용 비교이며 전후 코드 개선율이나 설정이 다른 328 큐 로그 대비 개선율로 사용하지 않는다.
- 푸시·archive·TestFlight 업로드/처리/Internal 상태 변경 없음. 329는 직접 설치한 Debug 후보이며 TestFlight 328의 기존 VALID는 이 변경의 배포 증거가 아니다. 상세 근거: `ios/Reports/DEV014R477/result.md`, `handoff/00.03.25-329-20261014T130548Z/summary.md`.

## Candidate-specific unproved gates

- 완료·미완료 혼합 큐 전체의 실제 새 생성/복수 종류 출력, 폴더 전달, 실기기에서 편집된 trim/cut 조합의 재생성·출력. 현재 단일 사본/앨범 검증으로 전체 큐를 완료 처리하지 않는다.
- 같은 사용자 입력/설정/빌드 모드의 전후 인식 준비·전체 처리 및 출력 시간, peak memory/장시간 발열, 청취/음성 싱크·아바타·투명도와 Photos 재생 관찰. nominal 로그나 단일 자막 프레임을 전체 품질 판정으로 확대하지 않는다. 328의 STT2/빈 구간 비용은 여전히 별도다.
- Device Hub를 통한 실제 화면 조작/관측을 수행했다. 대표님의 손가락·트랙패드 물리 입력 및 iPhone 대응 표면은 미검증이다. 기기 화면 녹화 capability 미지원으로 스크린샷 상태 변화와 로그를 보존했다.
- 앞선 후보의 미완료 1프레임/짧은 세그먼트·VAD 표시, 그룹 삭제/저장 복원, 기타 물리 입력 조건은 각 temp/test 항목에 유지한다. 이번 자막 선택 구현이 그 조건을 자동으로 완료시키지 않는다.
