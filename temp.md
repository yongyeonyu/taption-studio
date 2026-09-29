# 새 대화 이어가기 프롬프트 · ALL923R001

## ALL930R257 · 승인된 미커밋 변경 main 반영·TestFlight 배포

- 원인: 편집·재생·키보드·스마트 컷 변경이 미커밋이고 main의 기존 2개 커밋도 미푸시다.
- 해결: 지정 9개 테스트 모음을 Xcode 27 호환 플래그와 build lock으로 재실행하고 selector/실행 수를 확인한 뒤, 승인 경로만 커밋·origin main 푸시한다. 새 후보를 archive/export/upload하고 VALID·Internal 그룹·테스터 노출을 확인한다. `.kiro/`는 제외한다.
- 검증 기준: TRACE 0건, 요청 모음 모두 xcresult에 존재, 새 실패와 알려진 실패 구분, 버전 4개 소유자 일치, SHA·IPA 해시·ASC readback 보존. 기기 설치·손 확인·AUDI_A6 스마트 컷 실측은 별도 OPEN이다.
- 사전 제약: Claude 검증 wrapper는 확인했으나 Claude CLI가 없어 caveman·ponytail 활성화 불가. Codex가 직접 수행한다. 증거: `ios/Reports/ALL930R257/`.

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

- 기준선(2026-09-28, Debug, 하네스 J1~J6 `ios/Reports/CUT927P244/ip-cut-base.jsonl`, thermal serious): J1 모드 진입 p50 107.7 / p95 118.8 ms, J2 라이브 이동 2.29 / 2.47, J3 리프트 해제·자막 갱신 32.5 / 508.7, J4 삭제 스테이징 9.5 / 10.1, J5 취소 25.5 / 26.3, J6 확정 3.71(n=1). 트림/컷/조인/이동(I1~I4) 3.5~4.8. J는 코디네이터·모델 경로만(썸네일 UI 제외).
- 범위 확장(대표님 2026-09-28): 컷 편집·컷 순서 이동·컷 삭제·조정 등 모든 편집 동작을 240 Hz 예산 안으로.
- 원인(단계 계측, 임시 코드 제거함): 같은 원본에서 잘린 300개 클립마다 파일 stat·자산 생성을 반복. (1) 썸네일 디스크립터 `attributesOfItem` 300회(진입 약 74 ms), (2) 컴포지션 캐시 키 `resourceValues` 300회(호출당 약 18 ms), (3) 런타임 자산 `AVURLAsset` 300개 생성(첫 호출 약 290 ms), (4) 시크 프리뷰 캐시 조회·키 계산 300회(첫 리빌드 약 158 ms).
- 수정(미커밋): 네 곳 모두 한 번의 호출 안에서 소스 URL/식별자별로 한 번만 계산해 공유. 결과 문자열·자산 공유 의미는 기존(이전 클립 자산 재사용, 오디오 향상 경로의 소스별 공유)과 동일.
- 결과(Debug, 같은 픽스처): J1 진입 107.7→37~39 ms, J3 p95 508.7→33.2 ms(p50 32→18), J5 취소 25.5→10.8 ms, J2 2.3 ms·J6 3.8 ms 유지. 증거 `ios/Reports/CUT927P244/ip-cut-fix6.jsonl`.
- 남은 일: 진입 시 인자 스냅샷·자막 사전 분할·프리뷰 세션 준비(각 9~14 ms), 삭제 스테이징 정책 9.5 ms, 확정/취소 후 seek·로그 3~4 ms. 이 픽스처는 컷을 가로지르는 자막 때문에 리프트 해제 시 재매핑이 안전하지 않다고 판정되어 취소 경로로 끝남(fail-closed 설계로 판단, 코드 변경 안 함) — 성공 경로 수치는 실제 영상 검증에서 확보.
- -O 실측(같은 픽스처, `ios/Reports/CUT927P244/opt/ip-cut-opt.jsonl`): J1 진입 19.1 / 22.2 ms, J3 6.5 / 20.1, J5 4.76 / 4.88 초과. J2 0.83, J4 2.77, J6 1.59, I1~I4 0.8~1.1, E5 2.88, E6 4.27, E7 3.88, E8 4.26, F2~F4 1.9~2.6. 소스 동결 후 관련 테스트 747개 통과(`focused-r1.log`).
- 2차(미커밋): 진입 시 `nleClipReorderResolvedSourceURLByClipID`가 클립 300개마다 파일 존재 확인(-O 12.2 ms) → 소스 URL별 1회로 공유. -O 실측(`diag-o2/ip-cut-diag-o2.jsonl`): J1 19.3→7.0 ms(p95 11.0), 나머지 J2 0.59·J3 6.35·J4 2.74·J5 4.68·J6 1.5. 관련 테스트 747개 재통과(`focused-r2.log`; `NLEClipEditSessionPolicyTests`는 패키지 테스트라 이 스킴에서 미매칭, 패키지 미변경).
- 남은 초과(-O 단계 분해): J1 = 편집 엔진 begin 3.0 + 썸네일 디스크립터 1.1 + 자막 행 분할 0.8 + 프리뷰 세션 2.0 ms. J3·J5(이 픽스처는 취소 폴백) = 타임라인 표시 갱신·seek 3.7 + 라이브 프레임맵 취소 발행 1.5 ms. 모두 300클립 전체를 한 번 도는 일회성 전환 비용이며, 입력마다 도는 J2는 0.6 ms로 예산 안.
- 3차(미커밋): 취소·놓기 후 재생 컴포지션 재구성 판정에서 캐시 키 문자열이 클립마다 ID 이스케이프(Foundation 치환 5회×3)를 반복(2.4 ms) → 이스케이프 대상 문자가 없으면 그대로 반환(출력 동일). 준비된 컴포지션이면 쓰지 않는 투영·렌더 계획 계산을 판정 뒤로 이동. 최종 -O(`ios/Reports/ALL928P246/final/ip-final.jsonl`, thermal nominal): J5 취소 4.75→2.98 ms(예산 안), J3 p50 6.5→4.53, J1 6.88, J2 0.70, J4 2.61, J6 1.50, I1~I4 0.9~1.4. 남은 초과: J1 진입(엔진 사전 분할 2.0·프리뷰 세션 1.8·seek 0.9 ms), J3 p95 17.7(이 픽스처의 취소 폴백 경로). 사전 분할은 타임라인 코어 전체 재조정이라 이번에 손대지 않음.

## SUB927P245 · 자막 편집 모드 최적화

- 원인: 자막 편집 모드(펜슬/F2 진입, `EditorCanvasView+SubtitleEditorEditMode.swift`, `SubtitleFrameTrackGestureManager*`) 진입·경계 드래그·확정 경로 중 E6·E8(-O 4.48~4.93 ms) 외에는 모드 진입/종료 수치가 없음.
- 해결: 진입·종료·드래그 확정 단계 계측 후 초과 단계만 소유자 범위에서 수정. P241(커스텀 레이아웃)은 효과 없어 되돌렸으므로 재시도하지 않음.
- 수용 기준: E5~E8·F2~F4 -O p95 ≤ 4.167 ms, 모드 진입/종료 수치 기록, 관련 소유자 테스트 통과.
- 단계 분해(-O, 임시 계측 `ios/Reports/SUB927P245/diag/ip-sub-diag.jsonl`): E6 병합 4.27 ms 중 표시 소비자 발행 3.06, 타임라인 스플라이스 0.47, 병합 준비 0.42. E8 추가 4.16 ms 중 소비자 3.16, 스플라이스 0.68. 교정 제안·린트·이중언어·로그는 합 0.2 ms 미만. 
- 소비자별(-O, `diag2/ip-sub-diag2.jsonl`): 자막 에디터 목록 약 2.7 ms(행 표시 데이터 0.8~0.9, 정규 색인 0.25, 행 높이·색인 재구성 0.56, reload 0.09, 레이아웃 0.93), 타임라인 표면 0.35~0.43, 코디네이터 중복 ID 검사 0.11~0.12.
- 수정(미커밋): 목록 설치 시 이미 만든 정규 UUID→행 색인을 재사용해 같은 사전을 두 번 만들지 않음(`SubtitleEditorScrubTranscriptSurface.swift`). 관련 테스트 770개 통과(`ios/Reports/CUT927P244/focused-r3.log`).
- 최종 -O(`final/ip-final.jsonl`, thermal nominal): E5 3.87, E6 5.09, E7 3.70, E8 4.25 ms. E 케이스는 표본 1개라 실행마다 ±1 ms 흔들려(E6 4.27→4.47→5.09) 이번 0.2 ms급 절감은 케이스 수치로 입증 못 함. 남은 큰 덩어리는 구조 편집 시 목록 레이아웃 0.9 ms와 행 재구성 0.9 ms. 하네스에 E5~E8 12회 반복 추가. 최종 -O(n=12): E5 2.68/2.88, E6 병합 3.73/5.33, E7 3.26/3.44, E8 추가 3.56/4.25 ms(p50/p95). 남은 초과: E6 p95, E8 p95(0.08 ms 초과). 병합 비용은 목록 행 재구성 0.9·레이아웃 0.9·스플라이스 0.5·병합 준비 0.45 ms로 분산되어 있음.

## SIL928V247 · 무음 세그먼트 삭제·추가 동작 검증

- 원인: 무음(gap) 세그먼트 삭제·추가는 E7/E8 하네스가 일반 자막 행으로만 측정. 무음 행 전용 삭제·추가의 결과(인접 행 경계·프레임·Undo)와 비용 검증 기록 없음.
- 해결: 하네스에 무음 행 삭제·추가 케이스를 추가해 결과 정합성(프레임 경계 연속·Undo 복원)과 Tier A를 실기기에서 측정. 초과·불일치 시 소유자 범위에서 수정.
- 수용 기준: 정합성 검사 통과, p95 ≤ 4.167 ms 또는 초과 원인 수치 특정.
- 진행(09-28 19시): 하네스에 S1(무음 삭제, 12회)·`sil928_silence_edit_correctness`(삭제 50/50 경계·추가 프레임·각 Undo 복원) 추가, 미빌드. 무음 추가는 기존 E8(`addSubtitleFromSilenceSegment`)이 측정 중(p95 4.43 ms). 삭제 경로는 `registerSubtitleEdit(before:)` 범위 없이 전체 비교를 탐 → 측정 후 판단.
- 결과(trace1): 정합성 검사 전부 통과(삭제 50/50 경계·간격 행 제거·다른 자막 불변·Undo 복원, 추가 프레임 일치·Undo 복원). S1 무음 삭제 p50/p95 4.31/4.46 ms로 예산 0.3 ms 초과, 무음 추가(E8) 3.51/3.96 ms 예산 안.

## KBD928V248 · 키보드 올라오는 동작·소프트 키보드 실제 편집 검증

- 원인: F1/F2는 텍스트 컨트롤러 내부 경로 프록시. 소프트 키보드 표시(레이아웃 이동)와 실제 키 입력 편집은 실기기 검증 기록 없음.
- 해결: iPad 실기기 XCUITest로 자막 행 편집 진입 → 소프트 키보드 표시 → 실제 타이핑 → 확정까지 수행하고 키보드 표시 지연·입력 반영·레이아웃 가림 여부 기록. 자동화 불가 부분은 대표님 손 확인으로 분리.
- 수용 기준: 키보드 표시·실제 입력 반영 XCUITest 통과(선택자 xcresult 확인), 표시 지연 수치 기록. 손가락 체감은 별도 OPEN.
- 진행(09-28 23시): 미착수. 기존 `run_touch_keyboard_xcui_device_test.sh` 경로는 Xcode 27 필수 플래그(`SWIFT_VERSION=5`, Lifetimes 등)를 넘기지 않고 빌드 락도 안 잡아, 플래그를 붙인 직접 호출로 `testPhysicalDeviceTimelineTouchKeyboardEditProof`를 돌릴 예정.
- 진행(09-29 01시): 실기기 XCUITest `testPhysicalDeviceEditModeEnterExitCyclesKeepSoftwareKeyboardContract()` 추가(외부 키보드 없이 연필 진입 → 키보드 표시 → 0.8초 유지·숨김 이벤트 없음 → 키보드 닫기 키 → 키보드 사라짐·편집 모드 종료·1초 재등장 없음, 10회 반복, 회차별 소요 시간 첨부). 빌드 성공, 실행은 iPad `설정 → 개발자 → UI 자동화 활성화`가 꺼져 있어 'Timed out while enabling automation mode'로 테스트 본문 시작 전 실패.

## PLB928R249 · 재생 중 클립 경계·자막 경계 멈칫 근본 원인 수정

- 원인: 미확정. 후보 (1) 클립 경계에서 멀티소스 플레이어 아이템 전환/컴포지션 재구성, (2) 자막 경계에서 활성 자막 변경 시 메인 스레드 동기 작업(행 포커스 이동·재구성), (3) 재생 시계(`PlaybackRefreshClock`)의 경계 스냅/seek. C1 재생 시작 -O 26.39 ms(n=1)도 관련 가능.
- 해결: 재생 중 경계 통과 시점의 프레임 간격·메인 스레드 스톨을 실기기에서 계측해 후보를 구분한 뒤 확인된 원인만 소유자 범위에서 수정. 재생 동기·프레임 경계 의미 불변.
- 수용 기준: 경계 통과 구간 Tier B 프레임 간격 p95 ≤ 8.33 ms·드롭 0(120 Hz), 원인 수치 근거 기록, 관련 재생 테스트 통과. 실제 체감은 대표님 확인으로 별도 OPEN.
- 진행(09-28 19시): -O 기준선(`ios/Reports/ALL928P246/menus3`) C2 60초 재생 = 120 Hz 초과 간격 74회·최장 280 ms·tick당 main hop 1612, C3 = 18회·최장 285 ms. C2/C3에 임시 CADisplayLink 샘플러(`TEMP-PLB928-TRACE`, 하네스 전용)를 넣어 끊김 시각·프레임을 클립/자막 경계 프레임과 대조하도록 준비, 디스크 부족(여유 1.7 GB)으로 링크 실패해 미측정.
- 원인 확정(09-28 23시, `ios/Reports/PLB928R249/trace2~7`): 멈칫은 클립 경계가 아니라 **모든 자막 경계**에서 발생(편집 세션 재생 경계당 130~280 ms, 일반 재생 20~40 ms). 편집 세션 재생(`playbackEditingSessionSelectionFollowActive`)은 경계마다 `selectedSubtitleID`를 루트 publish → `ContentView` 전체 재평가. 메인 스레드 샘플링 결과 그 안에서 ① `AppLanguageCatalog` 템플릿 정규식을 호출마다 컴파일(18%), ② `.fileExporter`가 매 body마다 SRT 전체 포맷(11%).
- 적용: ①은 카탈로그 로드 때 한 번만 컴파일(`AppLanguageCatalog.swift`), ②는 내보내기 창이 열릴 때만 문서 생성(`ContentView.swift`). 편집 재생 최장 멈춤 280 → 158 ms, 시뮬레이터 797개 통과.
- 남은 것: 경계당 루트 재평가 자체(SwiftUI 그래프 ~70%, `SubtitleFrameTrackLocalizedPlaybackVisualLayer.configure` 12%, 번역 원문 언어 추정 5%). 근본 해결은 편집 재생 중 하이라이트 전환을 루트 선택 publish 대신 visual transaction bus로 옮기고 선택은 일시정지 때 1회 확정하는 방식 — 대표님 결정 대기. 임시 계측(`TEMP-PLB928-TRACE`, 하네스 + 자막 목록 2개 scope, C2N 케이스)은 커밋 전 제거.
- 근본 수정(09-28 24시, 대표님 승인): 편집 세션 재생 중 경계마다 하던 `selectedSubtitleID` 루트 publish를 없앰. 첫 경계에서 편집 커서 행 선택을 한 번 해제하고, 실시간 대상은 `pendingPlaybackSelectionSyncID`로 유지, 정지 시 flush가 확정(`ContentViewModel+PlaybackSubtitleSync.swift`). 편집 화면의 하이라이트/편집 세션 갱신은 bus 트랜잭션(`carriesEditingFollowSelection`)을 받아 기존 선택 변경 처리기를 그대로 호출(`EditorCanvasView.swift`), 해제·정지 확정은 중복 처리 안 함. 비지역화 경계는 기존 즉시 publish 유지.
- 결과(trace8, iPad -O): 편집 재생 60초 `ContentView` 재평가 69 → 3회, 100 ms 초과 멈춤 66 → 1회(재생 시작 직후 1회), 남은 경계 멈춤 대부분 10~60 ms(자막 진입 시 편집 화면 갱신 추정, 스택 미확보). 시뮬레이터 822개 통과(단위 테스트 3개 기대값을 새 계약으로 갱신 + bus 전달 테스트 1개 추가). 실기기 편집 재생 중 키보드·캐럿·하이라이트 손 확인 OPEN.
- 남은 경계 멈춤 분리(09-29 00시, trace10, 표면별로 bus 소비를 끄고 12초씩 재생): 일반 재생은 bus 소비 표면을 모두 끄면 30 ms 초과 6 → 0회. 자막 에디터 패널(하이라이트 행·경고 미리보기 팝업)만 끄면 6 → 1회, 영상 자막 오버레이만 끄면 6 → 2회, 타임라인 트랙·플레이헤드는 영향 없음. 편집 재생은 표면을 모두 꺼도 그대로(8~9회) → 원인은 편집 화면 선택 미러(`editorModeTransitionStore` 편집 세션 갱신 → `EditorCanvasView` 재평가).
- 다음 수정 후보(대표님 결정): ① 에디터 패널의 재생 하이라이트·경고 팝업을 SwiftUI @State 대신 bus 직결 레이어로 ② 영상 자막 오버레이 텍스트 교체를 SwiftUI body 밖에서(현재 매 body마다 `String(reflecting:)`로 설정·세그먼트 식별자 생성) ③ 편집 재생 중 편집 세션 선택 갱신을 정지 시 1회로. 임시 계측(`TEMP-PLB928-TRACE`, 표면 스킵 스위치 포함)은 커밋 전 제거.
- ①·② 수정(09-29 15시): ① 에디터 패널 — 일반 재생에서 유지 전사면(retained transcript)이 이미 경계를 그리고 목록은 얼어 있으므로, 첫 경계 이후에는 패널 `@State`(`playbackBusOverride`)를 갱신하지 않고 관찰되지 않는 leaf 객체만 갱신 → 경계마다 패널 전체가 아니라 마커·경고 미리보기 팝업만 다시 계산. 정지 시 가운데 맞춤은 leaf의 마지막 행을 사용. 전사면은 재생 구동 중 패널이 넘기는 미러 선택을 적용하지 않음(한 경계 늦은 값이 포커스를 되돌리지 않게). ② 영상 자막 오버레이 — 재생 중 매 프레임 body에서 스타일·자막 전체를 `String(reflecting:)`로 만들던 식별 문자열을 값이 같으면 재사용(문자열 결과 동일). 시뮬레이터 관련 15개 모음 322개 통과. iPad 전후 측정(PX 표면별 12초 재생) OPEN.
- ③ 수정(09-29 16시): 편집 재생에서 첫 경계가 편집 세션의 재생 시각 선택(키보드 유지)을 한 번 publish한 뒤, 이후 경계는 `PlaybackEditingFollowSelectionMirror.deferredSessionSelectionID`에만 기록하고 `editorModeTransitionStore` 갱신을 건너뜀(키보드 유지 호출은 매 경계 유지, 음성 스크립트 모드는 기존대로). 정지 시(선택 확정 스킵 분기 또는 `isPlaying` false) 마지막 대상을 한 번 적용, 일시정지 중 실제 선택 변경은 보류값을 폐기(`EditorCanvasView.swift`, `EditorCanvasView+Keyboard.swift`). 시뮬레이터 4개 모음 688개 통과. iPad 전후 측정·키보드/캐럿 손 확인 OPEN.

## RVD928V250 · 앨범 20분 실제 영상으로 자막 인식·전체 편집·240 Hz 예산 검증

- 원인: 지금까지 수치는 합성 픽스처(30분·자막 1,000개·클립 300개, 컷을 가로지르는 자막) 기준. 실제 촬영 영상의 인식→편집 전 과정과 컷 편집 성공 경로는 실기기 수치가 없음.
- 해결: 대표님이 `Taption Tests` 앱에서 앨범의 20분 영상을 한 번 열면(사진 선택은 사람만 가능), `TAPTION_BETA_DEVICE_TEST_USE_CURRENT_VIDEO=1`로 자막 인식(Whisper) → `interaction_performance`(E/F/I/J 전 케이스) → 에디터 워크플로·무음 행·키보드 검증을 순서대로 실행.
- 수용 기준: 인식 자막 수·실행 시간 기록, 편집 케이스별 Tier A p95와 정합성 결과를 실제 영상 기준으로 기록, 예산 초과 항목은 원인 수치 특정. 청취·손가락 체감은 별도 OPEN.
- 진행(09-29 02시): 대상 = NAS `AUDI_A6.mov`(20:50.3, 4K 59.94p HEVC 10-bit, 58 Mbps, 9.07 GB, AAC; B-frame 없음), 기준 자막 = 같은 폴더 `아우디 취합_한글.srt`(420개, 0~3분 53개 → `ios/Reports/RVD928V250/reference_ko.srt`). 범위: 앞 3분. iPad UI 자동화 동작 확인(01:47). 방식: `TaptionUITests/RemoteControlUITests.swift`(수동 전용 원격 조작 테스트, devicectl 파일 명령) + `$KIROCREW_SCRATCH/rc.py`로 실제 앱을 소프트 키보드·메뉴·제스처로 조작. `/tmp/sg-dd-opt` DerivedData가 빌드 중 외부에서 삭제돼 `~/Library/Developer/Xcode/DerivedData/taption-opt`로 이전.
- 실기기 발견(09-29 03~04시, `ios/Reports/RVD928V250/rc/`·`app-latest2.jsonl`):
  1. [수정·빌드] `Taption Tests` 앱에서 앨범 버튼 → 즉시 크래시(TCC: NSPhotoLibraryUsageDescription 없음). `TaptionTestsApp/Info.plist`에 사진·마이크·음성 인식 설명 3개 추가 → 권한 창 정상.
  2. [수정·빌드, 인과 미입증] Apple SpeechTranscriber가 26초 뒤 `assetInstallationUnavailable`로 실패(설치 요청 nil). nil이면 locale 예약 후 상태 재확인, 실패 시 초기/예약 후 상태를 오류에 기록하도록 수정. 수정 빌드 재실행은 성공(477개)했지만 그때 `asset_status_before=installed`라 새 분기를 타지 않음 → 첫 실패가 설치 진행 중 일시 상태였을 가능성도 남음.
  14. Apple 인식 자체는 13초인데 자동 자막 단계가 634초 걸림: '컷·공백 정렬'이 컷 분석 완료를 기다리는 동안 결과를 붙잡고 있고, 그동안 화면에 진행률·자막이 전혀 없음. 50분 전 같은 영상의 컷 분석 결과도 재사용되지 않음(다시 약 10분).
  3. 자동 자막 실패 시 사용자에게 보이는 사유 없음(팝업 'Auto Caption failed' 영어 그대로, 한국어 문구·원인 없음). 버튼 상태는 VAD 성공인데 'VAD failed'로 표기.
  4. 편집기 유휴 상태에서 앱이 애니메이션 idle을 보고하지 않음(XCUI 탭마다 60~120초 대기) → 상시 애니메이션 존재 추정. 원인 미특정.
  5. iOS 행 감지(Hang) 배너: 편집 모드 진입 1,031 ms, 한글 입력 543~551 ms, 시간 편집 입력 532 ms, 실행 취소 683 ms, 클립 이동 확정 589~731 ms(`timeline_drag_surface_frame_sync evaluation_latency_max_ms=734`).
  6. 실행 취소가 한글 조합 중간 상태를 한 단계로 기록: '가' 입력 후 취소 → '소설ㄱ'(음절 깨짐 경고).
  7. 편집 모드에서 맨 앞 Backspace로 합치기 → 합치기는 되지만 편집 모드·키보드가 닫힘.
  8. 자막 시간 편집 팝업: 키보드가 올라오면 '적용' 버튼이 '이후 자막 모두 이동' 토글을 가려 끌 수 없음. 토글 기본값이 매번 켜짐(전체 밀기 기본). 시간 칸을 탭하면 전체 선택 없이 중간에 커서 → 값이 섞임(예: 0000:28.71).
  9. 읽기 전용 배율에서 행 삭제(X) 버튼이 보이지만 반응 없음(편집 가능 배율 안내 없음).
  10. 클립 편집 모드에서 클립 이동 확정 후 자막 493→609개: 클립 경계를 넘는 자막 116개가 같은 텍스트로 쪼개짐(영상 전체 범위). 이후 실행 취소는 '취소할 편집 없음'인데 버튼은 '19개 가능' 표시 → 되돌릴 수 없음.
  11. 클립 ID가 분할마다 이어 붙음(`clip_0_…_cut_329_cut_463_…`), 129개 클립이면 마지막 ID가 1KB 이상 → 키 비교·해시 비용.
  12. 컷 분석 20:50 4K 영상 약 18분, 결과 129개(파일명은 133 clips). 진행 팝업 '전체 진행 74%'인데 남은 단계 26%·16분 남음으로 전체 진행률이 실제와 어긋남.
  13. Whisper Small: 약 5분에 499개 자막, 첫 자막 '[끝]' 환각(0:17~0:22). 앱 오버레이와 영상 번인 자막이 겹쳐 보임(원본이 자막 입힌 영상이라 정상).
- 미실행(시간): 무음 구간 삭제·분할 후 자막 추가, 클립 분할·삭제·합치기, 검색 이동, 3분 전체 대조. 자동화 한계: XCUI typeText로는 한글 조합이 안 되어 실제 키 탭으로 입력, 방향키 typeText는 문자로 삽입됨(앱 문제 아님).

## CLP928R251 · 클립 이동 모드: 썸네일 아래 자막 영역 드래그로 클립 이동

- 원인: `ClipReorderThumbnailProvider.swift`의 카드에서 클립 들어올리기(`thumbnailGesture`)는 썸네일 그림에만 붙어 있고, 아래 자막 영역(`ClipEditSubtitleViewport`)은 세로 스크롤과 자막 탭 선택만 처리.
- 해결: 자막 영역에 같은 들어올리기 수명주기(`beginDragIfNeeded`→`updateDrag`→`endDragIfNeeded`)를 쓰는 동시 드래그를 추가. 처음 움직임이 가로 우세일 때만 클립 이동, 세로 우세면 기존 자막 스크롤 유지, 탭은 기존 자막 선택 유지.
- 수용 기준: 앱 빌드 성공, 관련 단위 테스트 통과. 실기기에서 자막 영역 가로 드래그 = 클립 이동, 세로 드래그 = 자막 스크롤, 탭 = 자막 선택(대표님 손 확인 OPEN).
- 진행(09-28 23시): 구현 완료(미커밋). iPad -O 빌드 성공, `ClipReorderModeCoordinatorTests` 포함 시뮬레이터 797개 통과. 손 확인 OPEN.

## CLP929R254 · 클립 편집 모드 이동 확정 후 자막 쪼개짐(493→609)·실행 취소 불가

- 증상(RVD928V250 #10, 09-29 03:54 iPad): 클립 이동 확정 후 클립 경계를 넘는 자막 116개가 같은 텍스트 두 조각으로 쪼개짐(예: 37.29–37.42 / 37.42–42.19 "보시면은 제일 끝에…", 경계 frame 2243). 실행 취소 버튼은 활성인데 누르면 `subtitle_edit_undo_unavailable`.
- 원인 후보: ① 세션 준비 계획(`ClipReorderPlan`)이 없거나 쓰이지 않아, 이전 클립 경계마다 무조건 자르는 `NLESubtitleTrimSync.recomputedSubtitles` 경로로 확정됨(재결합 없음) ② 확정 뒤 다른 경로가 자막을 다시 써서 Undo delta 기준(after)과 현재 문서가 어긋남.
- 원인 확정(09-29 08시): 기기 프로젝트(03:45 저장, 한 원본의 연속 클립 129개·경계를 넘는 자막 111개)와 원격 조작 기록 대조. 클립 편집 모드에서 [이동]+[→] → 선택 클립(2243–2695) 경계에 걸친 자막을 안전하게 옮길 수 없어 settle이 실패하고 문서를 진입 상태로 복원했지만 모드는 계속 열려 있음 → 다음 동작에서 타임라인 revision 불일치(충돌) → `cancelNLEClipReorderPreservingConcurrentChanges`가 이미 원래 순서인 문서에 무조건 자르는 경로를 실행 → 경계를 넘는 모든 자막이 같은 텍스트 두 조각(609)으로 쪼개지고 Undo 기록 없이 문서만 바뀜 → 최신 Undo 항목의 delta가 현재 문서와 맞지 않아 실행 취소 불가. 같은 계열로 "옮겼다 되돌린 뒤 확인"도 다시 계산한 자막(새 ID)을 Undo 없이 남김.
- 수정: `ContentViewModel+NLEClipReorderMode.swift` — settle이 실패 여부를 반환, 충돌 취소에서 복원할 순서가 현재와 같으면 자막을 건드리지 않음, 원래 순서로 확인하면 진입 문서로 복원. `ContentView.swift` — settle 실패 시 이미 복원된 문서를 그대로 두고 모드만 닫음.
- 검증: 새 테스트 3개(실패한 settle 뒤 충돌 취소, 옮겼다 되돌린 확인, 유지된 경계의 자막 보존+Undo/Redo). 앞의 두 개는 수정을 빼고 돌리면 실패함을 확인(`ios/Reports/CLP929R254/r4-unfixed`). 시뮬레이터 `ContentViewModelTests+NLEClipEditing` 74개 선택자 전부 실행·통과, `ClipReorderModeCoordinatorTests`·`NLESubtitleTrimSyncTests` 통과, 단 기존 성능 예산 테스트 `thirtyMinuteThousandSubtitleReorderKeepsEveryCueWithItsClip()` 1개는 Debug 시뮬레이터 p95 초과로 실패(이번에 바꾸지 않은 파일). 실기기 확인 OPEN.
- 해결: 시뮬레이터 재현 테스트로 원인 확정 후, 인접성이 유지된 경계의 같은 원본 조각은 하나로 되돌리고, 확정 뒤 Undo 기록과 문서가 일치하도록 수정.
- 수용 기준: 같은 원본에서 잘린 연속 클립 + 경계를 넘는 자막 + 무음 행 픽스처에서 클립 이동 확정 시 자막 수 불변·텍스트 중복 없음, 실행 취소로 클립·자막 원상 복구, 다시 실행으로 재적용. 관련 테스트 통과. 실기기 확인은 별도 OPEN.

## KBD928R252 · 편집 중 트랙패드 스크럽 시 소프트 키보드가 간헐적으로 내려갔다 올라옴

- 원인(09-28 22:37 기기 로그·녹화): 스크럽 중 편집 행의 UITextView가 다시 마운트될 때 키보드 유지용 숨은 필드가 응답자를 넘겨받아야 하는데 `first_responder_claimed=false`. 편집 화면이 다시 마운트되면 새 유지 필드가 먼저 등록된 뒤, 사라지는 이전 필드의 마지막 update가 자신을 다시 등록하고 해제됨 → 단일 weak 슬롯이 nil이 되어, 새 필드가 다시 update될 때(로그상 약 8초 뒤)까지 모든 유지 시도가 실패. 등록 순서에 따라 생겨 간헐적.
- 해결: `EditorTextInputNavigationController`가 유지 필드를 여러 개 weak로 등록하고, 응답자 → 창에 붙은 최신 필드 → 최신 필드 순으로 선택.
- 수용 기준: 재마운트 순서를 재현한 단위 테스트 통과(수정 전 실패 조건), 관련 키보드 테스트 통과, 실기기 편집 중 스크럽 반복 시 키보드 유지(대표님 손 확인 OPEN).

## LLC929F253 · 잘라낸 클립 내보내기에 무손실 컷(LosslessCut 방식) 적용

- 원인/현황: 영상 내보내기는 자막 오버레이 전용(알파 MOV)과 자막 입힌 영상(모든 프레임 재인코딩) 두 가지뿐. 클립을 잘라내도 결과 영상은 항상 전체 재인코딩되어 화질 손실·시간 소요. Final Cut 번들 내보내기는 원본을 통째로 복사(컷은 FCP가 적용).
- 참고: mifi/lossless-cut은 GPL-2.0 Electron+FFmpeg 데스크톱 앱 → 코드·FFmpeg 빌드를 유료 App Store 앱에 넣을 수 없음. 기법만 AVFoundation/VideoToolbox로 직접 구현: ① 키프레임 경계 스트림 복사(재인코딩 없음, 컷이 키프레임에 맞춰짐) ② 스마트 컷(컷 지점~다음 키프레임만 재인코딩, 나머지 복사 → 프레임 정확).
- 제약: 자막을 영상에 입히는 경우 자막이 있는 프레임은 재인코딩이 필수라 무손실 불가. 적용 대상은 '자막 미입힘 컷 편집 영상' 내보내기(SRT 별도/소프트 자막 트랙). 스마트 컷은 원본과 인코더 파라미터(SPS/PPS) 불일치 시 일부 플레이어 재생 문제 가능(LosslessCut도 실험 기능).
- 해결(안): 새 내보내기 경로 — 타임라인 클립 순서대로 원본 샘플을 `AVAssetReaderTrackOutput(outputSettings: nil)` → `AVAssetWriterInput(outputSettings: nil)`로 복사, 경계 GOP만 VideoToolbox로 동일 코덱 재인코딩, 오디오는 샘플 단위 트림 후 복사. 소스별 코덱/해상도 불일치 시 해당 구간 재인코딩 폴백.
- 수용 기준(결정 후 확정): 컷 경계 프레임 정확(프레임 대조), 복사 구간 비트 동일, 재생(사진 앱·QuickTime·FCP) 정상, 소요 시간 기존 대비 측정, 실기기 증거.
- 결정(09-29): 자막 미입힘 컷 편집 영상 + 켜고 끄는 소프트 자막 트랙, 스마트 컷(경계 GOP만 재인코딩), 스타일 패널 영상 내보내기 선택지에 추가. SRT는 기존 'SRT 자막 출력'으로 별도 저장.
- 구현(09-29): 엔진 `Core/Release/Export/SmartCut/SmartCutVideoExporter.swift`(GOP 복사·경계 재인코딩·AAC·tx3g), 타임라인 매핑 `SmartCutTimelineRequestBuilder.swift`(메인 트랙 하드 컷만, 빈 구간·겹침·전환·필러는 거부), `ContentViewModel+ExportVideo.swift`의 `requestSmartCutVideoExport()`(기존 내보내기 세션·진행 팝업·사진 저장 재사용), 버튼 '컷 편집 영상 출력 (무손실)', 문구 영어·한국어. 엔진 버그 수정: 디코드 리더 첫 버퍼가 이전 프레임 그림을 담아 재인코딩 구간 첫 프레임이 1프레임 밀림 → 한 GOP 앞 키프레임부터 디코드.
- 검증: 생성한 H.264 픽스처(키프레임 10프레임 간격)로 두 클립(순서 바꿈, 양끝 GOP 중간 컷) 내보내기 → 57프레임 전부 원본 프레임 순서 일치, 복사+재인코딩 합계 일치, 자막 트랙 1개·샘플 2개. 빌더 매핑·빈 구간 거부 테스트 통과. OPEN: 실기기 4K HEVC 10비트(AUDI_A6) 실행·소요 시간, 사진/QuickTime/Final Cut 재생·자막 트랙 켜기, B-frame 원본.

## BGT929P256 · 남은 240 Hz 예산 초과분 축소 (무음 삭제·자막 병합·컷 편집 진입)

- 원인: 무음 삭제는 이웃 자막 타이밍만 바꾸는데도 전체 정렬·색인 재계산(`preservingSubtitlePersistentIndices`)과 문서 전체 비교 이력 등록을 거침(p95 4.46 ms). 두 행 병합은 문서 전체를 두세 번 훑어 대상 행을 찾고 전체 재정렬·재색인(p95 5.3 ms, 나머지는 목록 행 재구성·배치). 컷 편집 진입(6.9 ms)의 최대 비용은 경계 걸침 자막 사전 계산(2.0 ms)으로 타임라인 핵심 로직.
- 해결: 무음 삭제는 바뀐 범위만 `commitSubtitles(_:replacingBeforeRange:)` + 범위 이력 등록. 병합은 캐시된 id 색인으로 두 행을 찾고, 문서가 이미 시간순이며 병합 행 주변 순서가 유지될 때만 범위 교체(결과는 기존 일반 경로와 동일, 아니면 기존 경로). 컷 편집 진입은 타임라인 핵심이라 이번에 손대지 않음.
- 수용 기준: 결과 문서·Undo 동일(관련 테스트 통과), iPad -O `interaction_performance`에서 S1(무음 삭제)·병합 p95 개선 수치 기록.
- 진행(09-29 17시): 두 수정 적용, 시뮬레이터 3개 모음 656개 통과. iPad 측정 중(`ios/Reports/BGT929P256/`).
- 결과(09-29 18시, r3, iPad -O, 발열 nominal, 12회): S1 무음 삭제 p50/p95 4.23/4.42 → 3.56/3.94 ms(예산 안). E6 병합 p50 3.61 → 3.48 ms(차이가 흔들림 범위), p95 3.75 → 5.24 ms(12회 중 한 번 튄 값으로 추정, 미확정). E5·E7·E8 변화 없음. J1 컷 편집 진입 p50 6.67 ms 그대로(미착수). D3 줌 스윕 실패 44건은 이전 실행(trace10·ALL final)과 동일한 기존 실패.
- 자막 목록 행 재구성(09-29 19시, r4): 커밋 패킷의 교체 범위만 목록 행에 이어 붙이는 경로를 넣어 시뮬레이터에서 동작 확인(범위 교체를 망가뜨리면 실패하는 테스트로 확인). iPad E6 병합 p50 3.48 → 3.49 ms로 효과 없음 → 되돌림. 이유: 자막 목록의 layoutKey가 `subtitleSourceRevision`을 포함해, 편집마다 SwiftUI `configure`가 행 2,000개 전체를 다시 만들고(installFullPresentations) 그 뒤 다음 편집에서 이 경로의 전제(패킷과 행 1:1)가 깨짐. 실제 줄일 대상은 편집마다의 전체 재설치이며, 목록 갱신 소유 구조(패킷 vs configure) 변경이 필요해 대표님 결정 대기. 목록 배치(reloadData, 약 0.9 ms)는 OPT927P241에서 부분 반영 레이아웃이 효과 없어 되돌린 이력 있음.
- 전체 재설치 비용 측정(09-29 20시, r5, iPad -O, 발열 nominal, 12회, 임시 계측 `TEMP-BGT929-TRACE`): E5~E8·S1 편집마다 `installFullPresentations`가 정확히 1회, 회당 p50 약 78~81 ms(최대 83.6). 그중 약 75~78 ms가 행 2,000개 `rowPresentationProvider` 호출, 나머지 약 3 ms가 행 설치. F2~F4(구조 편집 1회)는 2회·약 160 ms. tier A(E6 p50 3.44)에는 포함되지 않음 → E6 수치는 안 줄지만 편집 직후 다음 화면 전에 메인 스레드 약 80 ms 멈춤(120 Hz 약 10프레임)이 실재. 증거 `ios/Reports/BGT929P256/r5/ip-r5.jsonl`. 다음: 구조 변경(layoutKey 분리 + 패킷 선반영 시 재설치 생략 + 표시값 차분 갱신) 대표님 결정 대기. 임시 계측은 커밋 전 제거.
- 구조 변경(09-29 21~23시, 대표님 승인): `SubtitleEditorScrubTranscriptHostView.configure`가 공유 입력(투영·폭·글자 크기·시간 표시·편집 모드·마커·설정·스타일·프리미엄·편집 허용)이 같으면 전체 재설치 대신 행별 재사용(`installIncrementalPresentations`). 행 재사용 조건 = index 제외 세그먼트 동일 + 행 토큰(`SubtitleEditorScrubTranscriptRowReuseToken`: 행 높이·홀짝·겹침·신뢰도 낮음·미저장 타이밍/텍스트·린트) 동일. 삽입/삭제로 홀짝만 바뀐 행은 `parityRowOverlayColors`로 교대 배경만 교체. 토큰 provider는 `SubtitleEditorPanelView.scrubTranscriptRowReuseToken(for:)`(provider와 읽는 입력 동기 유지 필요). 결과(r8, iPad -O, nominal): 편집 1회당 목록 갱신 약 80 ms → 병합 3.2, 삭제 2.7, 추가 2.7, 구조 편집(F2~F4) 약 160 → 4.5~5.4 ms. 분할 17 ms·무음 삭제 31 ms는 r8 기준 홀짝 재구성분이며 r9 수정(무음/겹침 행도 홀짝 색 제공)의 기기 재측정은 미실행. 테스트 `DocumentEditRebuildsOnlyChangedRowPackets()`, `RowInsertRepaintsLaterRowParityWithoutRebuildingThem()` 추가, 9개 모음 775개 통과. 임시 계측(`TEMP-BGT929-TRACE`, `TEMP-PLB928-TRACE`) 모두 제거. OPEN: 분할·무음 삭제 재측정, 행 모양 손 확인(교대 배경·경고색).

## ALL928P246 · 앱 전체 동작(모든 메뉴) 점검·최적화

- 원인: 성능 하네스는 편집·재생·스크럽 케이스만 측정. 설정·내보내기·도움말·프로젝트 목록·백업/복구·음성/STT 등 메뉴 진입·전환의 동기 비용은 측정된 적 없음.
- 해결: (1) 메뉴·화면 진입점 목록을 코드에서 추출(읽기 전용). (2) 각 진입/전환의 메인 스레드 동기 비용을 실기기에서 측정. (3) 4.167 ms 초과 항목만 원인 특정 후 소유자 범위에서 수정. 모든 수정은 UI·동작 불변.
- 수용 기준: 메뉴별 측정표(`ios/Reports/ALL928P246/`), 초과 항목 원인·수정 전후 수치, 관련 테스트 통과. 측정 불가 항목은 사유와 함께 OPEN.
- (1) 완료: 메뉴 24개 정적 목록 `ios/Reports/ALL928P246/menu-inventory.md`(Luna 읽기 전용). 대부분 플래그만 켜고 무거운 일은 Task로 미룸. 열 때 동기 작업이 있는 5곳을 하네스 M1~M5로 추가.
- (2) 실측(-O, `ios/Reports/SUB927P245/rep/ip-rep.jsonl`, n=6): M1 설정 열기 임시 작업공간 용량 스캔 p50 128.0 / p95 138.9 ms, M2 테마 카탈로그 0.18, M3 폰트 재등록 0.04, M4 아바타 팩 0.05, M5 최근 프로젝트 0.12 ms.
- (3) 수정(미커밋): M1 `refreshTemporaryWorkspaceUsage()` 스캔을 백그라운드로 옮기고 결과만 메인에서 반영(설정은 직전 값으로 즉시 열리고, 스캔이 끝나면 새 값으로 바뀜). 최종 -O: M1 128.0→0.00 ms(p95 0.37). 관련 테스트 815개 통과(`ios/Reports/CUT927P244/focused-r4.log`).
- 미측정(OPEN): 도움말 슬라이드 디코드, Whisper 프리웜 본문, 페이월·번역·오디오 향상 시트 열기, AI 설정 하위 패널.

## EDX929B255 · 실제 영상 편집에서 찾은 편집 UX 버그 묶음 (RVD928V250 #6·#7·#8·#9)

- 증상: ① 한글 '가' 입력 후 실행 취소 → '소설ㄱ'(조합 중간 상태가 Undo 한 단계) ② 편집 모드 맨 앞 Backspace 합치기 후 편집 모드·키보드 닫힘 ③ 시간 편집 팝업: 키보드가 '적용' 아래 '이후 자막 모두 이동' 토글을 가림, 시간 칸 탭 시 전체 선택 없이 커서가 중간 → 값이 섞임 ④ 읽기 전용 배율에서 행 삭제(X) 무반응·안내 없음.
- 원인·해결:
  ① 자막 텍스트는 180~220 ms 디바운스마다 Undo 한 단계로 기록되는데, 한글 조합(marked text) 중에도 커밋돼 '소설ㄱ'이 한 단계가 됨. → 텍스트 뷰가 조합 중인 행을 `SubtitleTextCompositionState`로 알리고, 조합 중 커밋은 화면엔 그대로 반영하되 `SubtitleEditHistory.foldTextEditIntoNewest`로 같은 행의 다음 커밋과 한 단계로 합침(다른 행 편집·Undo 뒤에는 합치지 않음).
  ② 오버레이 Backspace 합치기 후 편집 세션 대상이 사라진 행(뒤 자막)에 그대로 남아 입력칸이 내려가고 키보드가 닫힘(09-29 03:53 로그: target=지워진 행, 0.5초 뒤 keyboard did_hide). → 합친 뒤 편집 대상을 합쳐진 앞 자막으로 옮기고 캐럿을 이음 지점에 둠(`requestDocumentEndCaretOnNextFocus(utf16Offset:)`).
  ③ 시간 팝업 레이어는 키보드 안전 영역을 무시하는데 이 팝업만 키보드 높이를 받지 않아 카드가 키보드 뒤로 깔림. → 키보드 높이만큼 뷰포트를 줄여 카드가 키보드 위에 맞춰지고 내용이 스크롤되게 함. 시간 칸은 편집 시작 시 전체 선택. 토글 기본값(이후 자막 이동=켜짐)은 커밋 a9ef84a3e의 의도된 기본값이라 바꾸지 않음(대표님 결정 대기).
  ④ 읽기 전용 배율에선 행 버튼 영역이 `allowsHitTesting(false)`인데 삭제 X는 활성 모양. → 두 표면(SwiftUI 행·스크럽 미러) 모두 비활성 모양(기존 0.42 투명도)으로 표시. 새 문구·UI 추가 없음.
- 수용 기준: 항목별 재현 단위 테스트(수정 전 실패 조건) 통과, 관련 시뮬레이터 테스트 통과, 실기기 손 확인은 별도 OPEN. UI 추가·변경은 사전 고지.
