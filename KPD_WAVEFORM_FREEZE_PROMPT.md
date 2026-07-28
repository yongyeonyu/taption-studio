# KPD build 654 웨이브폼 멈춤 디버깅 프롬프트

`/Users/u_mo_c/Documents/taption`에서 직접 작업한다.

이 프롬프트는 build 654에서 대표 프로젝트의 웨이브폼이 준비되는 순간
앱 화면과 터치 응답이 수 초 동안 멈추는 문제만 다룬다.
`KPD_DEBUG_PROMPT.md`와 `KPD_OWNER_DIRECTIVES.md`는 수정하지 말고, 그 문서의
제품 계약과 작업 범위를 보존한다. 관련 없는 변경도 건드리지 않는다.

## 목표

다음 순서로 원인을 구분하고 가장 작은 수정으로 해결한다.

1. 동일한 실제 iPad 프로젝트에서 Metal 웨이브폼 표면 ON/OFF A/B로
   수 초 멈춤이 `TimelineWaveformGPUSceneUIView`에 종속되는지 먼저 판정한다.
2. 현재 빠져 있는 `nextDrawable()` 대기와 명령 버퍼 수명 전 구간을 계측한다.
3. CAMetalLayer 표시 방식, drawable 수명, 중복 제출 및 in-flight backpressure를
   일관되게 고친다.
4. 웨이브폼이 나타난 뒤에도 드래그·줌·재생의 모든 표면이 동일 프로젝트
   프레임으로 터치 릴리스 전에 계속 갱신되게 한다.

240Hz 목표는 동기화 계약을 훼손하지 않는 범위에서만 적용한다. 빈 웨이브폼,
오래된 웨이브폼, 한 표면만 움직이는 상태, 릴리스 후 일괄 갱신은 모두 실패다.

## 기준 소스와 물리 기기 로그

- 현재 `main`: `aca17a720c1e7151f06863271fb37aad582dd157`
- 앱 버전/빌드: `01.06.22 (654)`
- 로그:
  `/Users/u_mo_c/Library/Mobile Documents/iCloud~com~taption~app/Documents/TaptionLogs/TaptionLogs-20260728-220827.txt.gz`
- 대상 세션:
  `960B5CD4-EEAC-48C2-9BEE-CA3C981E588C`
- 대상 프로젝트:
  `How-to-Filter-Your-Ideal-Type-A-Married-Person-s-Guide-mp4_3.fcpxml`
- 프로젝트 조건: 60fps, 101557프레임, 2개 클립, 실제 자막 프로젝트

로그 헤더의 `commit_sha=c2e75c1`, `build_tag`, `source_date=2026-07-12`는
현재 `main`과 일치하지 않는다. `BuildInfo.swift`의 수동 상수가 오래된
상태이므로 헤더 SHA를 build 654의 정확한 소스 증명으로 사용하지 말고,
이 출처 오류도 별도 수정·테스트 대상으로 포함한다.

## 로그에서 확인된 사실

### 1. 웨이브폼 데이터 복원은 성공했다

`2026-07-28T13:07:56.671Z`부터 다음 순서가 기록됐다.

- `waveform_timeline_coverage`: `status=ok`,
  `waveform_coverage_exact=true`, 121869 peaks, 101557 total frames
- `waveform_loaded`: project bundle cache hit, 전체 79ms,
  `main_actor_apply_elapsed_ms=0.48`
- `project_waveform_peak_asset_restored`: background 130ms,
  `main_actor_apply_elapsed_ms=3`
- `timeline_gpu_waveform_budget`: `encode_submit_ms=0.082958`,
  722 visible peaks
- `timeline_gpu_waveform_surface_swap`: `legacy_to_gpu`, `status=presented`,
  project frame 588

따라서 “파형 추출 실패”나 “캐시 miss”를 현재 원인으로 단정하지 않는다.

### 2. GPU 표면 교체 직후 수 초 단위 입력 공백이 시작됐다

물리 터치 입력 요약의 시간 순서는 다음과 같다.

| 터치 시퀀스 | 종료 시각 | 확인된 멈춤 |
|---|---:|---:|
| 35 | 13:07:57.901Z | visual callback gap 1054.195ms, main-thread busy 1059.03ms, 그중 unattributed 1057.83ms |
| 36 | 13:08:05.244Z | visual callback gap 6275.556ms, sample rate 3.27Hz |
| 38 | 13:08:08.389Z | touch-to-first-preview 3122.755ms, move-to-visual p95 2966.296ms |
| 39 | 13:08:16.700Z | touch-to-first-preview 1.618ms, move-to-visual p95 1.199ms로 회복 |

시퀀스 36은 6.28초 입력 공백인데 측정된 main-thread busy max는
4.09ms뿐이다. 시퀀스 38도 3.12초 표시 지연인데 main-thread stall count가
0이다. 현재 계측은 실제 멈춤 창 일부를 놓치고 있다.

같은 구간의 자동화 이벤트도 `13:07:57.898Z` 다음 프레임 갱신이
`13:08:05.241Z`에 나타나 터치 로그와 수 초 공백이 일치한다.
프로세스 crash, jetsam, thermal pressure 또는 memory-pressure 종료는
로그에서 확인되지 않았고 이후 입력은 정상 속도로 회복했다.

### 3. GPU 제출 시간 지표는 핵심 대기 구간을 포함하지 않는다

현재 `TimelineWaveformGPUScene.swift`의 `render(scene:packet:)`은
`@MainActor` 소유 뷰에서 다음 순서로 실행된다.

1. `metalLayer.nextDrawable()`
2. `commandQueue.makeCommandBuffer()`
3. `let begin = CACurrentMediaTime()`
4. encode, `present`, `commit`
5. `encode_submit_ms` 기록

따라서 로그의 `0.082958ms`는 `nextDrawable()` 대기를 포함하지 않는다.
빠른 GPU 지표가 수 초 멈춤을 반증하지 못한다.

또한 현재 코드는 다음 조합을 사용한다.

- `maximumDrawableCount = 3`
- `allowsNextDrawableTimeout = true`
- `presentsWithTransaction = true`
- `commandBuffer.present(drawable)`

Apple의 CAMetalLayer 문서에 따르면 transaction-synchronized presentation을
사용할 때 command buffer의 `present(_:)`와 섞지 않는 일관된 표시 계약이
필요하다.

- https://developer.apple.com/documentation/quartzcore/cametallayer/presentswithtransaction
- https://developer.apple.com/documentation/quartzcore/cametallayer/nextdrawable%28%29
- https://developer.apple.com/documentation/quartzcore/cametallayer/allowsnextdrawabletimeout

`makeRenderCommandEncoder` 실패 시 이미 얻은 drawable을 commit하지 않고
반환하는 경로도 있다. `isReadinessSubmissionPending`은 설정·해제되지만
후속 제출을 제한하지 않는다. 동일 프레임의 `renderLastPresentation()`이
layout, configuration, resident-buffer 완료, pinch 경로에서 중복 호출될
가능성도 계측되지 않았다.

### 4. Metal 표면 전에도 더 작은 메인 스레드 스파이크가 있었다

GPU 교체 전인 터치 시퀀스 30에는 main-thread busy max 398.52ms,
unattributed 393.8ms가 있다. 여러 pinch 샘플도 4.167ms 예산을 넘었다.
따라서 Metal A/B가 수 초 멈춤을 제거하더라도 초기 프로젝트 연결,
웨이브폼 저장, 첫 표면 materialization 및 pinch 스파이크를 별도
문제로 계속 측정한다.

## 경쟁 가설

아래를 순서대로 구분하고, 증거 없이 하나를 원인으로 확정하지 않는다.

1. **최우선:** 메인 스레드의 `nextDrawable()` 대기 또는 drawable pool 고갈
2. `presentsWithTransaction`과 `commandBuffer.present`의 혼용으로 생기는
   표시/반환 지연
3. 동일 waveform revision/frame의 중복 렌더 제출과 무제한 in-flight 증가
4. drawable 획득 후 encoder 생성 실패 또는 다른 조기 반환으로 인한
   drawable 수명 누수
5. `project_waveform_source_peak_asset_saved`의 파일 작업 또는 표면 준비
   완료 콜백이 메인 스레드를 점유하는 경로
6. GPU 교체와 무관한 기존 프로젝트 attach/materialization 스파이크

## 실행 순서

### P0. 동일 물리 프로젝트로 킬스위치 A/B

`TimelineWaveformGPUScenePolicy`에 이미 있는
`AISS_TIMELINE_GPU_SCENE=0|1`을 사용한다.

- 동일 iPad, 동일 앱 소스, 동일 대표 프로젝트, 동일 시작 프레임,
  동일 “프로젝트 열기 → 웨이브폼 표시 대기 → 연속 드래그/핀치” 절차를 쓴다.
- 첫 진입과 재진입을 분리해 각 조건을 최소 5회 반복한다.
- ON/OFF 각각 screen recording, touch input JSONL, automation JSONL을 남긴다.
- OFF에서 수 초 공백이 사라지면 Metal scene 내부로 범위를 좁힌다.
- OFF에서도 재현되면 waveform 저장/프로젝트 attach와 상위 timeline
  presentation coordinator를 우선 계측한다.
- synthetic media나 짧은 대체 fixture를 제품 판정 근거로 쓰지 않는다.

### P0. 렌더 전체 수명 계측

단조 시계 기준 시작점을 `nextDrawable()`보다 앞으로 옮기고 아래 단계를
각각 측정한다.

- render entry와 호출 reason
- draw-plan 생성
- `nextDrawable` 시작/종료/대기 시간, nil/timeout 여부
- command-buffer 생성
- render-pass/encoder 생성
- encode
- commit
- scheduled/completed
- drawable presentation acknowledgement
- 현재 in-flight 수와 최대치
- waveform revision, buffer generation, packet generation, project frame,
  content width, drawable size

정상 프레임은 sampling하고, 각 단계가 4.167ms를 넘거나 전체가 8.333ms를
넘거나 callback gap이 100ms를 넘으면 무조건 한 건을 기록한다.
메인 run-loop observer와 render-stage ID를 연결해 지금의 “unattributed”를
어느 단계가 점유했는지 판정한다. 로그 자체의 비용도 별도로 측정한다.

### P0. Metal 표시와 drawable 수명 수정

A/B와 단계별 측정 결과에 따라 다음 불변식을 만족시키는 가장 작은 수정을 한다.

- 모든 실패 가능한 draw-plan, pipeline, descriptor, encoder 준비를
  drawable 획득 전에 끝낸다.
- drawable을 얻은 뒤에는 반드시 유효한 command buffer에 commit하거나
  안전하게 반환되는 단일 종료 경로만 둔다.
- `presentsWithTransaction`을 유지할지 끌지 한 방식만 선택하고 Apple 문서와
  일치시키며, 두 표시 방식을 혼용하지 않는다.
- 메인 입력 콜백에서 drawable을 기다리지 않는다.
- 최대 in-flight 수를 명시적으로 제한하고, 완료되지 않은 동일
  revision/generation/frame 제출은 새 최신 packet으로 coalesce한다.
- `isReadinessSubmissionPending` 또는 동등한 상태를 실제 제출 게이트로
  사용하고, 완료·실패·취소 모든 경로에서 균형 있게 해제한다.
- 동일 generation/revision/frame/size에 대한 중복
  `renderLastPresentation()`을 제거한다.
- 새 표면 준비 중에는 마지막 정상 웨이브폼을 유지하고, 빈 화면으로
  되돌리지 않는다.

### P1. 비-Metal 스파이크 분리

- `project_waveform_source_peak_asset_saved`의 201.37ms 작업이 어느 큐에서
  실행됐는지 확인하고 파일 serialize/write/fsync와 main-actor callback을
  분리 측정한다.
- 프로젝트 attach, 첫 subtitle/clip materialization, waveform resident
  buffer 작성 및 pinch settle을 별도 signpost로 나눈다.
- Metal OFF에서도 남는 80~398ms 스파이크는 별도 원인으로 고친다.
- 백그라운드 준비 결과를 적용할 때 전체 문서/웨이브폼을 매 입력 프레임
  재구성하지 않는다.

### P1. 빌드 출처 로그 정상화

`BuildInfo.swift`의 오래된 수동 SHA 때문에 다른 소스가 같은 헤더로
수집되지 않게 한다. 빌드 시점에 실제 commit SHA/tag/date가 주입되거나,
최소한 버전 빌드 절차가 불일치를 검증해 실패하도록 한다. 이 작업은
렌더 멈춤 수정과 별도 테스트/커밋 단위로 보고한다.

## 필수 회귀 계약

수정 후에도 다음을 모두 만족해야 한다.

- 고정 중앙 playhead의 handle과 full-height tail은 움직이지 않는다.
- 드래그·스크럽·핀치·재생의 매 입력 프레임에서 비디오, 룰러, 웨이브폼,
  클립과 화살표, 자막 블록과 텍스트, 활성 에디터, 선택과 하이라이트가
  하나의 정확한 프로젝트 프레임을 표시한다.
- 터치 릴리스 전 변경되고, 릴리스 때 밀린 UI를 한꺼번에 적용하지 않는다.
- 새 GPU 표면 준비 중에도 기존 웨이브폼이 남고, 교체는 동일 frame,
  content width, total-frame identity가 준비된 한 transaction에서 이뤄진다.
- 소스 FPS, 프레임 경계, 자막 타이밍, 프로젝트 및 export 결과를 바꾸지 않는다.

## 통과 기준

물리 iPad에서 ON 조건 10회의 프로젝트 열기/웨이브폼 준비/재진입을 검증한다.

- 웨이브폼 준비와 GPU 교체 뒤 touch/visual callback gap 100ms 초과 0건
- 수 초 단위 입력/표시 공백 0건
- synchronous input/render submission 각 4.167ms 이내
- 120Hz iPad input-to-visible p95 8.333ms 이내
- drawable wait, in-flight count, scheduled/completed/presented가 모두 로그로
  대조 가능하고 미회수 drawable 0건
- 웨이브폼 blank/stale/length mismatch 0건
- 전체 표면 frame/scale/offset mismatch 0건
- 첫 진입과 재진입 결과를 각각 보고
- GPU OFF/ON A/B 수치를 함께 보고

generic build, simulator test, 물리 설치/readback, 물리 로그, screen recording의
화면 관찰은 각각 분리해 보고한다. build나 모델 상태만으로 물리 화면 동작이
고쳐졌다고 주장하지 않는다.

## 완료 보고

다음 순서로 짧게 보고한다.

1. 경쟁 가설별 판정 근거와 확정 root cause
2. 수정 파일과 핵심 불변식
3. focused test 실행 수와 generic build 결과
4. 설치된 물리 iPad 버전/build readback
5. OFF/ON 첫 진입·재진입 수치
6. 전체 표면의 화면 관찰 증거
7. 남은 수동 검증

이 작업에서 엔진 이동, 광범위한 렌더 구조 재작성, 음성인식 또는 관련 없는
UI 수정은 하지 않는다. 오너의 명시적 요청 없이 commit, push, TestFlight
업로드를 하지 않는다.
