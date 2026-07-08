DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T101410Z-cpd
TIMESTAMP=2026-07-06T10:17:11Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T101410Z-cpd.json

역할: 크피디 (KPD)
범위: ACTION_ITEMS.md current live queue (10 items) · NLE/playback/app-launch/subtitle-generation performance owner files · simulator-feasible next slice 선정
읽은 파일:
- `AGENTS.md`
- `docs/agent_communication/cooperation.md`
- `docs/planning_queue/ACTION_ITEMS.md`
- `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift` (전체 흐름 + apply-plan/rowStats/diagnostic 패스)
- `ios/Scripts/analyze_nle_perceived_delay.py` (playback_start 게이트 확인)
- 테스트/owner 존재 확인: `ios/TaptionTests/UI/ContentViewModelTests+WhisperProgressive.swift`, `ios/Scripts/test_analyze_nle_perceived_delay.py`, `ios/Scripts/test_analyze_whisper_progressive_proof.py`, `AudioWaveformExtractor.swift`, `AudioSpeechRegionExtractor.swift`, `WaveformProgressPublishPolicy` 참조 파일

---

## 결론 (먼저)

**대표님, 이번 세션에서 simulator만으로 "제거(close)" 가능한 live action item은 0개입니다.** ACTION_ITEMS.md의 10개 live item 전부 closure 게이트가 **connected-iPad 물리 증거**를 요구하는데(아래 근거) iPad가 연결 안 됐으므로, simulator는 source/build/unit 증거만 만들 수 있고 항목을 옮길 수 없습니다.

따라서 올바른 slice는 **item #1(`touch-latency-...`)의 "Remaining actions #6"이 명시적으로 허용한 "fresh post-C159 primitive reduction"** 안에서, frozen owner 파일(타임라인/터치/경계)을 건드리지 않고 **자막 생성 경로(자막 생성속도)의 per-packet CPU를 줄이는 최소 패치**를 고르는 것입니다. 이건 unit test + generic build + 분석기 게이트로 simulator에서 검증 가능하지만, item을 제거하지는 못합니다(안내용 진행만).

덱스가 실제 구현·검증·판정 owner이며, 아래는 draft/review일 뿐입니다.

---

## findings

### (1) 실제 병목/구조 문제 후보 3개

**후보 A — [구조/치명] 전체 live queue가 simulator로 닫히지 않음 (이번 목표의 진짜 제약)**
ACTION_ITEMS.md `Current blockers by item` + 각 item의 Remaining actions를 교차 확인한 결과, 10개 전부 물리/기기 게이트입니다:
1 physical two-finger UITouch, 2 affected-workflow keyboard 기기 로그, 3 VAD popup/overlay connected-iPad 시각, 4 ruler UI + 기기 proof(현재 iPad `No space left on device`로 blocked), 5 Medium manifest 설치/relaunch, 6 App Store 계정 UI, 7 multiclip touch, 8 low-end phone perf, 9 connected-device ensemble, 10 RNNoise 기기 perf.
→ iPad 미연결 상태에서 simulator는 "닫기"가 아니라 "다음 device 세션 대비 증거 준비"만 가능합니다. 이게 이번 슬라이스 선정의 지배적 제약입니다.

**후보 B — [효율/자막 생성속도] `makeWhisperProgressiveSnapshotApplyPlan`의 중복 O(n) 진단 패스**
`ContentViewModel+WhisperProgressiveRecognition.swift:1230-1232`에서 `generatedSegments`에 대해 `oneLineViolationCount` / `shortDurationRowCount` / `longDurationRowCount`가 **각각 별도 `.filter` 3회**(3×N) 순회합니다. 이 값들은 순수 로그 필드용인데 **모든 progressive snapshot packet마다** 실행됩니다(긴 영상 = 수백 세그먼트 × 다수 패킷). C159가 rowStats를 1-pass로 줄인 것과 같은 계열의, 아직 남은 중복입니다. behavior-neutral 하게 1-pass로 접을 수 있습니다.

**후보 C — [구조/재계산] policy-refresh 시 apply-plan 전체 2회 계산**
`:538-564`에서 `finalPublishesRecognizingRows != publishesRecognizingRows`일 때 `makeWhisperProgressiveSnapshotApplyPlan`(정렬/필터/renumber 포함 O(n log n))을 **처음부터 다시** 계산합니다. 재생 시작/정지 경계에서 발생 가능. 실제로는 `includesRecognizingRows` 차이만 나므로 부분 재사용 여지가 있으나, 정확성 리스크가 있어 이번 최소 슬라이스로는 부적합(후보 B보다 위험).

### (2) 가장 작은 high-impact patch slice 1개 (추천)

**후보 B 채택: Whisper progressive apply-plan의 3개 진단 필터를 1-pass 누산으로 접기.**
- 위치: `makeWhisperProgressiveSnapshotApplyPlan` 내부 diagnostic 계산부(`:1230-1232`)와 helper `oneLineViolationCount`/`shortDurationRowCount`/`longDurationRowCount`(`:1401-1413`).
- 내용: `generatedSegments`를 1회 순회하며 one-line 위반/짧은 duration/긴 duration 카운트를 동시에 집계하는 단일 helper로 대체. 임계값 상수(`minDurationSec`, `hardMaxDurationSec`)는 그대로.
- 왜 이게 최선인가: (a) **behavior-neutral** — 로그 필드 값과 `WhisperProgressiveSnapshotApplyPlan` 필드는 불변, (b) frozen owner 파일(타임라인/터치/경계/Pad·Phone/export/localization) 전혀 안 건드림, (c) 자막 생성 경로의 per-packet CPU를 3N→N으로 줄여 재생/터치와 경쟁하는 detached `.utility` worker 부하 감소, (d) 기존 unit test로 필드 동일성 회귀 검증 가능.
- 리스크: 낮음(micro-opt). 솔직히 말씀드리면 "large speed jump"는 아니고, 진짜 큰 도약(retained CALayer/Metal timeline surfaces)은 규모가 크고 device proof가 필요해 이번 simulator 슬라이스로 부적합합니다. 후보 B는 "가장 작고, 안전하고, simulator로 실증 가능한" 슬라이스라 선정했습니다.

### (3) touched files (예상)
- `ios/Taption/UI/Release/ContentViewModel+WhisperProgressiveRecognition.swift` (진단 helper 3개 → 1개 통합, 호출부 1곳)
- (필요 시) `ios/TaptionTests/UI/ContentViewModelTests+WhisperProgressive.swift` — 통합 helper의 필드 동일성 assert 추가
- **frozen/owner 파일 변경 없음** (AGENTS.md "건드리지 말 것" 목록 전부 회피)

### (4) focused simulator validation commands
```bash
git diff --check
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -only-testing:TaptionTests/ContentViewModelTests+WhisperProgressive -quiet
python3 -m unittest ios/Scripts/test_analyze_nle_perceived_delay.py   # playback_start 게이트 23 tests 회귀 가드
```
주의(정직): `analyze_nle_perceived_delay.py`는 기존 proof-log 분석기라 새 코드를 직접 측정하지 않습니다 — 이번 슬라이스의 실 behavioral 증거는 **unit test 필드 동일성 + generic build**이고, 분석기는 "게이트 미회귀" 보조 증거입니다.

### (5) 완료 후 ACTION_ITEMS 제거 여부 + docs 업데이트
- **제거 불가**: item #1은 physical same-direction two-finger UITouch proof 없이는 열린 채 유지되어야 합니다. 이 슬라이스는 #1의 Remaining actions #6("fresh post-C159 primitive reduction") **진행**일 뿐 closure가 아닙니다. 다른 9개도 무관.
- **필요 docs 업데이트(구현·검증 후, 덱스가)**:
  - `docs/planning_queue/ACTION_ITEMS.md` item #1 Remaining actions #6 문장에 "C159" 뒤로 이번 pass-reduction 랜딩 사실을 1줄 추가(예: 진단 3-pass → 1-pass collapse landed, simulator build+unit proof only, device proof 여전히 미충족).
  - `docs/quality_validation/test_result.md` 최신 row에 focused unit + generic build 결과 append(필드 동일성 unchanged).
  - `docs/planning_queue/complete_action_item.md`에는 **넣지 않음**(item 미완).
  - 버전/빌드 bump 하지 않음 → `validate_version.sh` 불필요.

## defer (이번 범위 밖, 근거)
- 후보 C(apply-plan 2회 계산 부분 재사용): 정확성 리스크 있어 별도 슬라이스로. 재생 경계 회귀 위험.
- retained CALayer/Metal timeline surface / edit-time proxy frame 스냅샷: 큰 도약이지만 규모 크고 frozen 타임라인 owner 접촉 + connected-iPad p95/frame-drop proof 필수 → device 세션 필요.
- 모든 live item의 물리 closure: iPad 재연결 후 덱스가 진행. 특히 item #4는 현재 iPad 저장공간 부족(`No space left on device`) 선해결 필요.

## 덱스 확인 포인트
1. 이 slice가 정말 원하는 "simulator-feasible 최소 슬라이스"인지, 아니면 waveform progress-publish(`AudioWaveformExtractor`/`WaveformProgressPublishPolicy`) 쪽 또는 launch-path(C157/C158 후속) 쪽을 선호하시는지 — 세 후보 모두 simulator/unit 가능, 저는 자막 생성속도·최저 리스크 기준으로 Whisper 진단 pass를 골랐습니다.
2. behavior-neutral 진단 통합이라 로그 필드 값은 불변이어야 함 — 덱스가 unit test 필드 동일성으로 반드시 재검증 요망.
3. item #1을 열어둔 채 "진행만" 기록하는 문서 처리 방침이 맞는지(제거 불가 판단 확인).
4. 파일 미수정 준수 — 위는 draft/review이며, 실제 패치·검증·판정은 덱스 owner. worktree clean 보존(변경 없음).
