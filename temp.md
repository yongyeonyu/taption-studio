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

## OPT927P240 · 코덱스 작성 코드 다방면 리뷰·최적화 (240 Hz 동기 입력 예산)

- 원인: iPad Pro 12.9(6세대) 빌드 239 측정(`ios/Reports/VAD922P240/device-239/performance-comparison.md`)에서 문서 변경 계열이 `4.167 ms` 동기 입력 예산을 약 36배 초과. E5 분할 154 ms, E6 병합 153 ms, E7 삭제 152 ms, E8 추가 153 ms, F2 텍스트 커밋 149 ms, F3 Undo 156 ms, F4 Redo 152 ms. 클립 I1/I3/I4는 4.3~4.9 ms. 모든 변경이 ~150 ms로 같아 공통 커밋 경로(소스 오버레이 write-back·재투영, undo 스냅샷, 저장 상태 재계산, `subtitles` didSet 후속 작업) 중 하나가 문서 전체 규모의 비용을 치르는 것으로 추정. 단계별 수치는 아직 없음.
- 해결: (1) 현재 HEAD Debug 빌드를 iPad에 설치하고 `interaction_performance` 플랜을 Time Profiler와 함께 돌려 기준선과 호출 스택을 확보. (2) 공통 커밋 경로 중 문서 전체 스캔·복사를 편집 범위 비례 작업으로 바꾸거나, 화면 반영 이후 후속 작업으로 분리. 편집 의미·undo·저장·프레임 경계는 유지하고 UI는 변경하지 않음. (3) 같은 기기·같은 픽스처로 A/B 재측정.
- 수용 기준: 같은 기기·픽스처·측정 경로에서 E5~E8, F2~F4, I1/I3/I4의 Tier A p95가 `4.167 ms` 이하이거나, 남은 초과분의 소유자와 원인을 수치로 특정. 관련 소유자 테스트 통과. 120 Hz 화면 반영(Tier B)과 손가락 실기기 체감은 별도 게이트로 OPEN 유지.
- 진행(2026-09-27, 미커밋): 원인 확정·1차 수정. 자막 에디터 트랜스크립트 호스트가 커밋마다 전 행 패킷을 재생성(152 ms). `SubtitleEditorScrubTranscriptSurface.swift`만 수정, 결과 E5~E8·F2~F4 150 ms대 → 5.3~12.1 ms. 증거 `ios/Reports/OPT927P240/summary.md`.
- 남은 일: (a) 행 삽입/삭제 시 전체 reload·flow layout 3.6~3.9 ms, (b) 구조 편집·Undo/Redo의 didSet diff 1.9~3.8 ms, (c) 트랜스크립트 행 순회 1.6~2.0 ms·타임라인 표면 1.5 ms, (d) I1 4.29 ms(O(n) 재매핑). 커밋·Release 빌드 측정·Tier B·손가락 체감 미실시.

## HLP927R001 · 도움말 시스템 요구 4종 (자동번역·실제 UI 사진/영상·터치패드 상세·따라하기 튜토리얼)

- 현황(2026-09-27 조사): 이미 구현된 부분이 큼. `help.json` 417항목·`help_tutorial.json` 201항목, 9개 언어 열. 한국어는 작성본(도움말 N/A 4개), 일·스·프·독·포·힌·중 7개 언어는 전부 `N/A`라 영어 표시 후 Apple 온디바이스 번역을 캐시. 튜토리얼 28단계·5단계 구성. 실제 UI 12fps JPEG 프레임 시퀀스가 영어·한국어 번들(`HelpNatureBlue*.bundle`, 각 약 38 MB)에 28개씩 있음.
- 차이(원인): (1) 7개 언어는 작성 번역 없이 런타임 번역에 의존. (2) 동작 설명 매체가 정지 프레임 연속이며 영상 파일·애니메이션 설명 레이어 없음. (3) 트랙패드 제스처 설명이 5문장으로 짧고, 실제 제스처 소유자(`TimelineTrackpadTouchSurface` 등) 대비 정확성 검증 기록 없음. (4) 사용자가 따라 할 번들 예제 영상·완성 목표가 없음(튜토리얼은 사용자의 자체 영상 전제).
- 해결: 대표님 선택(인터뷰) 확정 후 범위 결정. 기존 튜토리얼 ID·섹션 라우팅·법률 문서 접근은 보존.
- 수용 기준: 선택한 범위의 문구가 카탈로그에 있고 `build_localization.py`·관련 Help 테스트 통과. 트랙패드 문구는 코드의 제스처 판정값(시간·손가락 수·방향)과 일치. 매체는 실제 UI에서 생성. iPad 실기기 재생·언어·테마·접근성은 별도 게이트.

## OPT927P241 · 행 삽입·삭제 시 자막 에디터 목록 부분 반영 (약 −3.7 ms)

- 원인: 구조 편집(E6~E8)에서 `installPresentationRows`가 `reloadData`와 flow layout 전체 재배치를 수행(3.6~3.9 ms).
- 해결: 삽입·삭제 행만 반영하고, 이미 관리 중인 행 높이·중점 배열로 전체 재배치를 피함.
- 수용 기준: E6~E8 Tier A 감소, 스크롤 오프셋·포커스 행 유지, 소유자 테스트 통과, iPad에서 스크롤·오프셋 확인.

## OPT927P242 · 구조 편집·Undo/Redo의 문서 전체 비교 생략 (약 −2~3 ms)

- 원인: `subtitles` didSet에서 `timelineSpliceEditScript(before:after:)`가 전체 prefix/suffix 비교.
- 해결: 편집 소유자가 아는 변경 범위를 `pendingSubtitleTimelineEditScript`로 전달.
- 수용 기준: E5~E8·F3·F4 감소, 타임라인 캐시·Undo 결과 동일, 관련 테스트 통과.

## OPT927P243 · Release(-O) 빌드 실기기 측정

- 원인: 기존 수치는 Debug(-Onone) 테스트 호스트 기준.
- 해결: 같은 픽스처·플랜을 Release 구성 테스트 호스트로 측정(빌드 순차 실행).
- 수용 기준: Debug와 Release 결과를 구분 기록.
- 진행(2026-09-28, 미커밋): P242 포함 소스(`OPT927P243/source.diff`, P242와 동일)를 `-O`로 iPad 측정(`OPT927P243/ip-p243.jsonl`, thermal serious). Tier A p95 Debug→`-O`: E5 6.71→3.96, E6 11.43→4.93, E7 9.87→3.95, E8 10.69→4.48, F2 4.51→1.83, F3 6.92→2.61, F4 6.65→2.53, I1~I4 1.90/0.91/0.95/1.36, D3 3.13. 예산 초과는 E6·E8(n=1)과 C1 재생 시작 26.39(n=1, Debug 2.68; 재생 소유자 표본 편차 의심, 미확정). A1/G2는 콜드 오픈이라 동기 입력 예산 대상 아님.

## CUT927P244 · 컷 편집 모드: 컷 이동·조정·자막 갱신 시간 최적화

- 원인: 현재 `interaction_performance`의 클립 케이스(I1~I4, clip_drag 프록시)는 일반 타임라인 경로이고, Clip Edit 터치위젯 모드(`UI/Release/Features/ClipReorderMode/`, `ContentViewModel+NLEClipReorderMode.swift`)의 lift·이동·확정 후 자막/VAD 재구성은 실기기 수치가 없음. 모드 내부 진단(`nle_clip_edit_input_latency`, `nle_clip_edit_presentation_latency`)만 존재.
- 해결: `nleClipEditingAssertions` 플랜에 위 진단을 수집해 기준선 확보 → 입력마다/확정 1회 경로 중 예산 초과 단계를 소유자 범위에서 수정. 편집 의미·Undo·저장·프레임 경계 불변, UI 불변.
- 수용 기준: 같은 기기·픽스처에서 이동 입력 p95 ≤ 4.167 ms, 확정 후 자막 갱신 수치 기록·개선, `ClipReorderModeCoordinatorTests`·`NLEClipEditSessionPolicyTests` 통과. 손가락 체감은 별도 OPEN.

## SUB927P245 · 자막 편집 모드 최적화

- 원인: 자막 편집 모드(펜슬/F2 진입, `EditorCanvasView+SubtitleEditorEditMode.swift`, `SubtitleFrameTrackGestureManager*`) 진입·경계 드래그·확정 경로 중 E6·E8(-O 4.48~4.93 ms) 외에는 모드 진입/종료 수치가 없음.
- 해결: 진입·종료·드래그 확정 단계 계측 후 초과 단계만 소유자 범위에서 수정. P241(커스텀 레이아웃)은 효과 없어 되돌렸으므로 재시도하지 않음.
- 수용 기준: E5~E8·F2~F4 -O p95 ≤ 4.167 ms, 모드 진입/종료 수치 기록, 관련 소유자 테스트 통과.

## ALL928P246 · 앱 전체 동작(모든 메뉴) 점검·최적화

- 원인: 성능 하네스는 편집·재생·스크럽 케이스만 측정. 설정·내보내기·도움말·프로젝트 목록·백업/복구·음성/STT 등 메뉴 진입·전환의 동기 비용은 측정된 적 없음.
- 해결: (1) 메뉴·화면 진입점 목록을 코드에서 추출(읽기 전용). (2) 각 진입/전환의 메인 스레드 동기 비용을 실기기에서 측정. (3) 4.167 ms 초과 항목만 원인 특정 후 소유자 범위에서 수정. 모든 수정은 UI·동작 불변.
- 수용 기준: 메뉴별 측정표(`ios/Reports/ALL928P246/`), 초과 항목 원인·수정 전후 수치, 관련 테스트 통과. 측정 불가 항목은 사유와 함께 OPEN.
