# KPD 오너 지시 트랙

> 오너 직접 지시(계약·구조·UI·음성인식)의 단일 추적 문서. 과거의
> `KPD_DEBUG_PROMPT.md`(타임라인 결함 5건)·`KPD_WAVEFORM_FREEZE_PROMPT.md`(654
> 파형 멈춤)는 전 항목 종결되어 2026-07-29 삭제 — 잔여는 이 문서와
> `docs/planning_queue/ACTION_ITEMS.md`가 승계.

- 기준: `main` = `dc9f85648` / `AppVersion.current` = `01.06.33` / iPad build `665`
- **미완료 작업만 남긴다.** 랜딩된 항목은 릴리스 노트와 Git이 기록한다
  (657~663 = `RELEASE_v01.06.25.md` ~ `RELEASE_v01.06.31.md`)
- 최근 판정 근거: `handoff/01.06.32-664-*`, `handoff/01.06.33-665-*`

---

## 1. 오너 확정 계약 1~16 (불변 — 전 작업의 판정 기준)

### 프레임 단일 진실 (1~9)

1. **클립 세그먼트** 이동의 실시간 프레임 위치 일치
2. **자막 세그먼트** 실시간 이동 위치 일치
3. **비디오 미리보기** 실시간 이동 위치 일치
4. **자막 에디터의 자막** 실시간 이동 위치 일치
5. 1~4는 **편집 모드 / 일반 모드에 동일 적용**
6. **플레이헤드는 항상 화면 중앙 고정. 절대로 움직이지 않음**
7. 위 규칙은 **화면 확대·축소 등 줌 동작에서도** 실시간 동기화
8. 위 전 부분을 담당하는 **글로벌 함수**를 만들어 동기화가 그곳을 통과. 전체 앱의 시간은
   **프레임 기준 단일 변수**로 두고 **모든 함수의 기준점**이 됨
9. 이 모두를 적용한 상태로 **240Hz 예산(4.167ms) 안에 완료**

### 동작 중·후 불변 (10~12)

10. **모든 동작에서** 화면이 240Hz 예산 안에서 실시간 변경
11. 드래그·줌에서 **편집/일반 모드 무관** 실시간 싱크. **UI는 동작 중 절대 깨지거나 변형 금지**
12. **동작 후에도** 싱크 불일치로 UI가 틀어지면 안 됨 (클립↔자막 얼라인 등)

> 11은 동작 중(transient), 12는 동작 후(persistent). **둘 다 실패 조건이다.**

### 웨이브폼 정확성 (13~14)

13. **웨이브폼 길이 = 동영상 길이** 항상 일치
14. **프레임→시간 양자화 함수**로 웨이브폼도 프레임 단위 정렬

### 표면 확장 (15~16)

15. 글로벌 세그먼트(화면박스·빨간 줄)도 싱크 대상
16. 자막 에디터 중앙 고정 포커싱 (시작=맨 위, 중간=중앙, 끝=맨 하단)

**동기화 대상 표면은 6개다.** 프레임 기준: 동영상 프레임, 혼합 소스는 **최대 fps**.
시간↔프레임 변환은 기존 API(`FrameClockSync.*`, `FrameTimeQuantizer.rate(for:)`)만 사용.

> ⚠️ `FrameTimeQuantizer.seconds(from:)`는 양자화 함수가 아니다 — `CMTimeGetSeconds` +
> 가드뿐, fps를 받지 않는다. (A-1 참조)

**현재 상태:** 드래그 경로 661 실기기 PASS. **재생·시크 경로도 665 실기기 PASS** —
`interaction_project_playback_boundary_lane_sync` ok(경계 교차 2/2, 허용 초과 0),
`interaction_project_seek_settle_lane_sync` ok(4/4 정착, 타임아웃 0, 레인 스팬 0).

---

## 2. 계약 대비 공백 — 잔여

### A-1. `seconds(from:)` 오용 감사

웨이브폼 duration 양자화 자체는 랜딩됨(`SourceDurationQuantization`, fps 없으면 fail-closed).

- [ ] `FrameTimeQuantizer.seconds(from:)` 사용처 **21개 파일 전수 감사** — 양자화가 필요한
      자리에 쓰였는지, 단순 초 변환인지 분류

### A-2. 검증에서 빠진 경로 (계약 3·4) — **665에서 종결**

재생·시크 per-lane 검증과 비디오 레인 선행 모두 665 실기기에서 통과했다.
트랜스포트 점프는 664의 260~418ms 미정착에서 **0.87~0.96ms 전 레인 정착**으로 바뀌었다
(`transport_next_boundary` / `_previous_boundary` / `transport_frame_jump`, 모두 `lane_settled=true`).

- [ ] 잔여 1건: 재생 시작·정지 경계에서 자막 레인이 파형보다 3~15프레임 뒤지고
      `lane_playback_state_mixed=true`인 기록 3건. 범인 미확정

### A-5. 단일 변수 승격 (계약 8) — **배선은 이미 존재했다. 잔여 1건** (`a93966a4c`)

`rg` 전수 결과 6표면이 이미 한 funnel(`applyPlaybackTickState` → `playTimePublisher` →
`tickOnce()`)을 지난다. 공백은 배선이 아니라 **판독 불가**였다: 레인이 어느 발행값을 소비했는지
이름댈 수 없었고, 시간 위젯은 프레임을 기록조차 안 했다. 둘 다 추가했다.

`nleTimelinePrimaryFPS` 최대 fps 해석은 **이미 테스트로 핀되어 있었다**(4/4 PASS).

**🔴 잔여 — 재생 중 수평 투영 이중 발행 (계약 8 실위반)**

`tickOnce()`가 같은 샘플 시각에서 오프셋을 **둘** 만든다:

| 소비자 | 오프셋 계산 | 성격 |
|---|---|---|
| 리테인드 4레인 | `centerX − contentWidth·time/duration` | 연속 |
| Metal 파형 | `centerX − contentWidth·frame/totalFrames` | 양자화 |

정지 중에는 앵커 정책이 양자화해 일치한다. **재생 중에는 최대 `0.5 × pointsPerFrame` 벌어진다**
— 유닛 확증 4pt로, 레인 허용치 `contentOffsetTolerance` 0.5pt의 **8배**다. 고배율은 수십 pt급.

- [ ] 통합하려면 패킷이 **샘플된 오프셋을 채택**해야 하고, 그 전에
      `TimelineWaveformGPUScene.applyTimelinePinchGeometry`가 생성자의 프레임 기반 재계산에
      의존하는 것을 끊어야 한다. 그 파일이 타 트랙 점유라 미착수. 트립와이어 테스트로 고정해 둠
- ⚠️ **반대 방향(4레인을 양자화) 금지** — 재생 스크롤이 프레임 단위 계단이 되는 가시 변경이다
- [ ] Metal 씬이 레인 원장에 기록하지 않는 문제(같은 파일 점유)
- [ ] 시간 위젯·에디터를 레인 **비교**에 넣을지 = 오너/덱스 결정. 둘 다 퍼블리시 주도라
      외삽 중 클록보다 구조적으로 늦어 지금 넣으면 **가짜 실패**가 된다
- [ ] 혼합 fps **재투영** = 오너 결정. 승격은 되지만 기존 클립 프레임을 재투영하지 않아
      150프레임이 30fps 도메인인 채 60fps로 읽힌다(테스트로 핀됨). 프레임 산술·영속성 변경이라 임의 변경 금지
- ⚠️ 외부 조사 R-4: Chromium도 **lock-free가 아니라 블로킹 스냅샷 복사**다. lock-free 전제 금지

---

## 3. UI — 오너 판단 대기

- [ ] **빨간 점선 글로우**: 1pt 코어 + radius 1.5 글로우로 복원된 상태. 실기기 육안 확인
- [ ] **B-3 스크럽/정지 표면 불일치 9항목**: 오너가 "전부 배송 목록 기준 통일" 확정했고
      661 표면 승격으로 대부분 흡수됨. **승격 후 실제로 남은 불일치가 있는지 재대조 필요**
- [ ] **화이트모드·편집기 시각 변경분** 실기기 육안 (대비 교정 196건 랜딩, 수치는 통과)

---

## 4. 구조 개편 — 잔여

### C-1-잔여. 엔진 이관 마무리

61파일 이동은 661 완료(`Core/Engine/{Frame,Presentation,Policy,Waveform,Sync}`,
`EngineVersion` 01.00.00 + `validate_version.sh` 게이트 + import 경계 테스트).

- [ ] 당시 다른 트랙이 점유 중이라 빠진 정책 파일 이관:
      `HardwareKeyboardPresumptionPolicy`, `KeyboardHideContextClassifier`,
      `KeyboardNavigationOverlayPolicy`, `EditorInputScenePolicy`, `SubtitleEditor*Policy`,
      663 신규 `SubtitleEditorScrubSurfacePromotionPolicy`

### C-2-잔여. 고정부/변동부 분리 — 다른 표면 확대

자막 트랙 완료. **나머지 표면에는 분리가 없다:** `ruler` / `waveform` / `clip_strip` /
`video_preview` / `subtitle_editor` / `chrome`.

- [ ] 각 표면에 `SegmentTimelineStaticSurfaceRebuildLedger.registerSurface(role:)` +
      `recordRebuild(role:)` 결선 (2줄씩 — role 상수는 이미 존재)
- [x] ~~`CacheKey`의 `pixelWidth` 때문에 줌 스텝마다 글리프 재래스터~~ → **설계 변경 불필요로 종결.**
      문서의 전제 두 개가 실측에서 틀렸다:
      - **"줌 스텝마다"가 아니라 "줌 커밋마다"다.** 핀치 `.changed`는 비변형 프리뷰 스케일만 읽어
        GPU 리테인드 변환에 넘긴다. 키가 바뀌는 건 제스처 릴리즈 1회뿐이고 **입력 프레임 예산 밖**이다
        (666 세션 줌 커밋 5회).
      - **현재 래스터에 말줄임이 아예 없다.** `renderTile`이 `.byClipping`이다
        (`.byClipping` 레퍼런스와 pixelDiff 0, `.byTruncatingTail`과는 260). "폭을 빼면 말줄임이
        잘림으로 바뀐다"는 서술은 현행 코드에 해당하지 않는다.

      그럼에도 폭을 뺄 수 없는 진짜 이유 3중: (a) 키의 `displayLines`가 이미 폭 파생값이라
      폭 무관 키의 **재사용 상한이 19%**(저줌 실측 8/43·7/35), (b) 타일이 `UIImage.draw(in:)`으로
      스케일 합성돼 stale 폭 타일은 **가로 스트레치 = 줌 계약 위반**, (c) 내재 폭 래스터+클립은
      **픽셀 동일 실패**(pixelDiff 164 — 우측 인셋 밴드에 원본에 없는 잉크). 완벽히 해결해도
      상한 이득은 커밋당 1.3~1.7ms이고, 커밋 비용의 절반 이상은 폭과 무관한 c119 페이지 합성이다.

- [ ] **🆕 별건 — 타일 캐시가 LRU 여유 없이 즉시 축출한다.** `retainOnly(activeKeys)`가 현재 프레임
      활성 키 외 전부 축출해서, 고정 줌에서 소스 윈도를 4 뷰포트 밖으로 팬했다 되돌아오면
      **재래스터 72회·축출 72회·48.2ms**, 게다가 팬 스텝마다 c119 페이지 2장 전량 재합성(최대 12,288px 폭).
      방금 버린 타일을 되돌아와서 다시 굽는다. **폭 키보다 이쪽이 재래스터의 지배 요인일 가능성이 크다.**
      바운디드 LRU는 메모리 증가를 수반하므로 상한 결정 필요

### C-3. 표면 × 변경 종류 전용 함수화

**미착수.** 표면 7 × 변경 종류 7 매트릭스, 각 칸 최소 작업 명시, "작업 없음" 칸 명시 확정,
분기 없는 정적 디스패치, 계약 8 글로벌 함수를 유일한 진입점으로.
"표면 교체" 항목 포함(교체 전후 픽셀 동일성 — `TimelineSurfaceSwapParityTests`가 시작점).
⚠️ 매트릭스가 계약 1~16 축소 근거가 되면 안 됨. 각 칸은 측정으로 확정.

### C-4. 자막 인덱스 재구축 억제 — **3항목 전부 종결** (`5b2471977`)

문서 숫자가 코드보다 뒤처져 있었다. 663~666 실기기 로그 재측정:

| | 문서(구 사이클) | 지금 |
|---|---|---|
| 전량 재구축 | 107회/세션 | 세션당 최대 **6회** (n=55, p50 0.175ms / max 6.269ms) |
| 미완료 | 17회 | **0** (60 started → 57 completed + 3 dropped) |
| `rebuild_reason` | "없음" | **이미 존재** (12종 + 히스토그램 상시 동봉) |

- **예산 위반 아님**: 55건 전부 `is_playing=false`·`is_interaction_active=false`·
  `is_timeline_drag_active=false`. 최대치 6.269ms는 686자막 인식 스트리밍 publish 1건으로 제스처 밖이다.
  `suppressed_rows_since_last`가 전부 0이라 레이트리밋이 숨긴 재구축도 없다.
- **미완료 17회 = 계측 결함이었고 이미 수정됨**. 지금 남은 비대칭은 반대 방향(터미널만 있고
  `started` 없는 50건)이고 전부 `drop_reason=cancelled`, 즉 250ms 디바운스가 잡아먹은 스케줄이다.
- **증분 갱신은 이미 구현돼 있었다**(`replacingText` / `replacingContiguousEntries` / `rebuildingTail`).
  없던 것은 **타이밍 편집 경로의 회귀 핀**이었고 그걸 추가했다(경계 조정·20스텝 드래그 커밋·분할·병합).

- [ ] 잔여 1건: **실기기에서 자막 타이밍 편집 1회**. 663~666 로그에 타이밍 편집이 **0건**이라
      (하네스가 내비게이션 드래그·인식만 수행) 위 증명은 전부 시뮬레이터 유닛이다

### C-5. NLE 구조 재검토 — 마지막 단계

**전제:** 결함·회귀 수정 완료 + 계측 신뢰 확보 후. 결함을 안고 비교하면 잘못된 안을 채택한다.

| 안 | 내용 | 판정 재료 |
|---|---|---|
| 0 | 현행+수정 (베이스라인) | **먼저 측정** |
| 1 | 핫패스 SwiftUI 제거 | `settle_materialization_ms` max 332ms 겨냥 |
| 2 | 전 표면 단일 Metal | 오너 의견 부합. ⚠️ R-8: **GPU 텍스트+AX 공존 선례 없음** — 위험 상향 |
| 3 | native 코어 | 단독 효과 8% 미만 — 안 1·2 결합 시만 |
| 4 | 디스플레이링크 단일 라이터 | 안 1·2와 조합 |

- [ ] 과거 Metal 테스트 범위 확인 (웨이브폼만인지 전체인지 — 전자면 "무효" 판정 미성립)
- [x] ~~`content_width` 비례 계산 탐색~~ → **반증(665)**. 100% 줌에서 `visible_peak_count`는 오히려 **감소**하고(774 vs 저줌 5,750), 드래그 구간 `timeline_frame_x_cache_rebuild` 0건, 재머티리얼라이즈도 줌 변경당 1건뿐이다. 폭 비례 CPU 순회는 없다.
      직접 원인은 `nextDrawable()`의 메인스레드 블로킹이 맞다(완료 0.45~1.47ms vs 표시 21.6~26.4ms).
      ⚠️ **단, `1e1de14e1`이 그것을 고쳤다는 귀속은 666에서 반증됐다 — 아래 A-9 참조. 릴리스 노트·커밋 메시지의 해당 문장은 정정 대상이다.**
- [ ] **남은 질문**: 표시 지연 21.6~26.4ms의 이유. **"content_width 960,000pt 때문"이라는 전제부터 틀렸다** — 665 세션 `DCAC50D2-…` 13개 레코드에서 지연은 폭이 아니라 **`drawable_wait_ms`와 1:1로 갈린다**(대기 5.06~6.46 → 지연 21.6~26.4 / 대기 0.005~0.29 → 지연 14.7~16.0, 예외 0건). `completed_latency_ms`는 양쪽 모두 0.45~1.47로 **GPU 비용은 동일**하고, 지연 값은 `first_input_resolved_display_interval_ms=8.338`의 **정수배**(2×=16.68, 3×=25.01)에만 앉는다. 즉 컴포지터가 비싸진 게 아니라 **제출이 리프레시 데드라인을 넘겨 한 리프레시를 통째로 밀린 것**이다. 부수 반증: fit 줌(1,366pt)에서도 CPU 99.2% 구간에 같은 스톨·19.56ms가 났다
      - 반증된 후보: **드로어블 크기**(`drawable_width/height=2732×144`가 content_width 1,366·94,639·288,616 전부에서 동일 — `drawableSize = bounds×scale`, `TimelineWaveformGPUScene.swift:962`), **960,000pt 레이어**(리테인드 창 = `min(contentWidth, viewportWidth×4)` = 5,464pt, `TimelineTrackHostView.swift:1049`; 유일하게 contentWidth 폭인 밀도 띠 컨테이너는 `presentation=individual_blocks`·`band_count=0`으로 비활성), **줌 전용 오프스크린 합성**(타임라인 레인에 `shouldRasterize=true`·줌 조건부 마스크 없음)
      - 계측 추가(667 필요): `presented_step_ms`·`presented_step_min_ms`·`presented_submit_phase_ms` — `MTLDrawable.presentedTime` 기반 실제 리프레시 격자. **판정식**: 지연이 `presented_step_min_ms` 정확히 1배 늘 때 `presented_submit_phase_ms`도 같은 폭으로 늘면 데드라인 미스, 위상이 그대로인데 지연만 늘면 컴포지터 비용

### A-9. 666 귀속 반증 — 드로어블 게이트는 **한 번도 발화하지 않았다**

- [x] **계측 결함 아님(반증)**. exit 카운터는 emit 경로에 정상 연결돼 있다: emit 루프가 `allCases`를 돌며 `count>0`만 쓰고, **같은 레코드에 `exit_duplicate_submission_count`·`exit_waveform_not_resident_count`는 찍혔다**. `.presentedDrawableBackpressure`는 `allCases` 소속·`logName` 존재·`rawValue 9 < 13`. 따라서 **부재 = 진짜 0**이다. CI 고정: `testBackpressureExitIsCountableAndNameableSoAZeroMeansZero()`
- [x] **게이트가 조건에 도달 못 함(확정)**. 게이트는 `nextDrawable()` **앞**에서 평가되고(`TimelineWaveformGPUScene.swift:1341` vs `:1355`), 레코드의 `checked_out_drawable_count`는 **획득 후** 값이다(`:1357` 증가 → `:1362` emit). 즉 게이트가 본 값은 로그값 −1 = **2**였고 경계는 3이라 `2<3`으로 통과했다.
      666 두 세션(`D0A78DE5` 기본 / `66E3B566` present-b) `drawable_wait_ms` 보유 22 레코드가 **예외 0으로** 갈린다: 획득후 1 → 대기 0.293~0.315(n=2) / 획득후 2 → **0.006~0.015**(n=3) / 획득후 3 → **1.586~7.009**(n=17). **막히는 지점은 정확히 게이트가 통과시킨 그 획득이다.**
- [x] **`1e1de14e1`은 666에서 동작상 무효(inert)**. 그 커밋이 추가한 모든 경로는 `hasPendingCoalescedPresentation`(백프레셔 exit로만 세팅) 또는 새 게이트 거절에 걸려 있는데, 666 GPU 레코드 14건 전부 `exit_presented_drawable_backpressure_count` 부재 + `coalesced_render_request_count=0`이다. 665→666 앱 소스 변경은 이 파일 **1개뿐**(`changed-files.log`). ⇒ **100% 줌 `request_wall_p95` 14.31→0.92는 이 커밋에 귀속할 수 없다.**
- [ ] **그럼 무엇이 옮겼나 — 줌이 아니라 디코더다.** 3세션 15개 레인에서 느린 레인을 예측하는 유일한 필드는 `maximum_input_decoder_completion_latency_ms`다(예외 0):

      | run | 느린 레인 | dec_max | rw_p50 | 그 외 레인 dec_max / rw_p50 |
      |---|---|---|---|---|
      | 665 | **100%** | 18.04 | 6.58 | 3.46~5.46 / 0.38 |
      | 666 기본 | **50% settled_2** | 18.03 | 6.43 | 2.16~6.91 / 0.39~0.54 (**100%는 2.16 / 0.52**) |
      | 666 present-b | **50% settled_1·2** | 22.78·25.48 | 6.52·6.41 | 2.15~6.76 / 0.41~0.52 |

      스톨은 사라진 게 아니라 **디코더가 ~18ms 이상 걸리는 레인으로 따라 이동**했다. 665·666 모두 스톨 구간에서 `exit_duplicate_submission_count` 증가분이 **정확히 0**(= 입력마다 새 패킷, dedup 없음)이라는 점도 같다. 인과 방향(디코더가 메인액터를 막아 제출이 뭉치는 것인지, `nextDrawable()` 블록이 디코더 완료 **전달**을 늦춰 18ms로 읽히는 것인지)은 **미확정** — `presented_submit_phase_ms`(667)와 디코더 완료의 발생/전달 분리 계측이 필요
- [ ] **조치(미검증)**: 게이트 경계를 풀 크기 3 → `usableDrawableCount`(=2)로 정정. 화면에 스캔아웃 중인 드로어블은 다음 프레임이 대체하기 전까지 회수 불가이므로 실사용 깊이는 2다. 666 조건이라면 이 경계가 17건을 거절했을 것. **667 판정**: `exit_presented_drawable_backpressure_count > 0`(0이면 이번에도 무효 → 되돌릴 것) + 드래그 구간 `drawable_wait_max_ms < 4.167`. **역효과 감시**: 지속 처리량이 `2/presented_latency` = 16.9~19.1ms 기준 **105~118fps**로 120Hz를 밑돌 수 있다 — `presented_generation_lag_max`가 2를 넘거나 파형이 다른 레인보다 눈에 띄게 늦으면 계약 위반이므로 되돌린다
- [ ] CPU 측 `Int32`/`Float` 좁은 타입 전수 조사 (GPU는 대상 아님 — Metal double 미지원)
- 판정: 성능 수치가 아니라 **계약 1~16 무위반 + 합격 기준 전 항목 0**. 실기기만 인정

---

## 5. 음성인식 — 잔여

### 5-A. 성능 결함 (기기 FAIL, 미해결)

**⚠️ 이 항목의 기존 범인 지목은 665에서 철회됐다.** 662의 p95 94ms를 `subtitle_segment_vector_render`
(저줌 노드 밀도)에 귀속시켰으나, 664·665 모두 **하트비트를 측정한 적이 없고**(인식 암이 먼저 실패),
fit-zoom 드래그 기록은 643블록에 대해 `body_eval_count=0`·`main_hop_count=0`·전체 재빌드 0이다.
저줌 상시 비용이 드래그 경로에 존재하지 않는다.

- [ ] **인식 완료 후 재생 하트비트를 일단 한 번 측정할 것** (합격선 p95 50ms / max 120ms).
      측정 전제 = 인식 자막 N>0. 665부터 자막 0개면 `precondition_unmet`으로 기록되므로
      빈 타임라인 수치가 PASS로 둔갑하지 않는다

### 5-B. 스피치 로드맵 — 오너 확정 (2026-07-29)

S1(디코드 컨텍스트)·S2(단어 타임스탬프·VAD 에지 스냅·프레임 양자화)·S3-L1/L2(결정론 규칙 +
Apple NaturalLanguage 경계)는 661 랜딩, 기기 게이트 PASS.

| 단계 | 내용 | 상태 |
|---|---|---|
| S3-L3 개인화 | 오너의 수동 분할·병합 편집을 학습 신호로 (기존 `SubtitleLearning` 게이트 패턴) | 후속 — 미착수 |
| S4 LoRA | 인식률 도메인 적응. 오너 교정 자막+오디오 → LoRA → `whisperkittools` CoreML 변환 → 모델 카탈로그. Whisper·WhisperKit MIT — 유료 앱 OK | 후속 — **🔒 훈련 = Mac 로컬 MLX 확정**. ⚠️ 분할·합침은 LoRA 대상 아님(S3 담당) |

### 5-C. 프로브 판독 — 픽스처 확보됨, 판독 미실행

28분 실음성 프록시로 A/B 인프라는 갖춰졌다(덱스가 4~5개 레인 동시 실행 가능).

- [ ] 프로브 판독: 경계 결함(dropped/duplicate 몰림 → 윈도우 늘림) vs
      드리프트(confidence 하강 → 줄임/리셋). `(job_id, window_index)`별 최대 `probe_revision`
- [ ] Apple 청킹 도입 여부 판단, A/B로 우위 증명 (나쁘면 도입 안 함)
- [ ] Apple `mean_confidence` 실기기 판독 — 레인은 664에 랜딩됐고 첫 실행에서
      **Apple이 큐별 confidence를 실제로 준다는 사실은 확인**(`sample_count_max=2`). 값 판독만 잔여

---

## 6. 열린 관찰 항목

### D-1. 저줌 밀도 띠가 한 번도 발동하지 않는다 (665 근거)

오너는 "저줌=밀도 띠 전환"으로 확정했고 띠는 664에 랜딩됐다. 그런데 **실기기에서 단 한 번도
발동한 적이 없다.** 665의 새 계측 `subtitle_density_strip_decision` 6건이 전부
`presentation_ownership=not_owned`, `suppressed_by_ownership_window_count=240`,
`reason=invalid_geometry`(`mean_block_width_pt=0`)다.

원인은 배치다 — 띠는 벡터 씬 **안에** 있고 벡터 씬은 핀치 중에만 레인을 소유한다.
즉 띠는 **핀치 중에만** 그릴 수 있고, 저줌 상시 상태(사용자가 보는 대부분의 시간)에는
SwiftUI 페이지가 개별 블록을 그린다.

- [ ] 띠를 상시 경로로 옮길지, 아니면 **폐기**할지 판정. 폐기 후보인 이유: 665 기록의
      `visible_block_count`가 25·73이고(뷰포트 윈도잉이 이미 643→수십으로 줄임)
      드래그 경로의 블록 비용이 0으로 측정됐다 — 띠가 풀려던 문제가 그 자리에 없을 수 있다
- [ ] 판정 전제 = 하트비트 실측 1회(5-A). 그 전에는 어느 쪽도 근거가 없다
- 외부 조사 R-5: 뷰포트 앵커 희소 구조+bbox 컬링이 선례. **노드 풀링은 선례 못 찾음**

### D-2. 스크럽 커밋 view-update 경고 — **종결 불가 확정, 원인은 계측 fail-open 3중**

664의 `explicit_in_view_update_warning_count: 0`은 "안 일어남"이 아니다. 검증 결과:

- **"스크럽을 안 해봤다" 가설은 폐기.** 664는 실제로 스크럽 커밋을 15회 했다
  (`subtitle_editor_scrub_center_handoff_requested` 15건, 핸드오프 후 쓰기 32건).
- **fail-open 1 (결정적)**: 그 0을 센 스트림에 **SwiftUI 런타임 경고가 담길 수 없다.**
  수집원이 앱 컨테이너 JSONL뿐이고, 인터랙션 레인의 콘솔/os_log 캡처도 xcresult도 없다.
  앱 코드에 경고를 가로채는 것도 없다(`dup2`/`freopen`/`OSLogStore` 0건).
  660 근거는 xcresult 콘솔 타임스탬프였는데 664엔 그 대응물이 아예 없다.
- **fail-open 2**: `in_view_update`가 관측된 writer들에 대해 거의 항진명제다.
  663이 seed를 다음 런루프로 미뤄서 seed 유래 쓰기는 구조상 빈 스택만 본다.
  게다가 가장 in-update일 확률이 높은 `scroll_offset_preference` writer는 664에서 **0건**이다.
  `ResolverView.didMoveToSuperview()/didMoveToWindow()`는 `withPhase` 없이 호출돼 `none`으로 보고된다.
- **fail-open 3**: 프로브가 자막 에디터 스크롤 브리지 4 writer만 알고, 핸드오프당 writer당
  **첫 쓰기 1건만** 남긴다. 첫 쓰기가 밖·두 번째가 안이면 안쪽이 사라진다.

- [ ] **덱스 선행 필요**: 스크럽 커밋을 포함한 기기 세션의 **콘솔/os_log 캡처**
      (`devicectl device process launch --console` 또는 그 레인을 XCUI로 돌려 xcresult 콘솔 첨부).
      이게 없으면 어떤 수치도 D-2를 닫지 못한다
- [ ] `scroll_offset_preference` writer가 실제로 발화하는 레인 1회(손가락 스크롤 섞인 스크럽 커밋)
- [ ] **계측 fail-closed화** (`SubtitleEditorScrollNotificationPhasePolicy.swift` — 소유 트랙이 적용):
      `withPhase` 진입 횟수를 세고 창 동안 0회면 `status`를 `ok`가 아니라
      `unproven_no_phase_coverage`로 찍을 것 · writer당 억제된 쓰기 수 동봉 ·
      `ResolverView`의 두 진입점을 `withPhase`로 감쌀 것

### D-3. 트림·리타임 핸들 stale resident page — 판별 수단 확보(`9304348cf`), 가설 미확정

한 번의 AX 읽기 안에서 상주 페이지 identity·그 페이지가 만들어진 오프셋·라이브 오프셋·
AX가 보고할 화면 좌표·조상 translation을 동시에 측정하고 `verdict`(`aligned` /
`stale_resident_page` / `unresolved`)를 낸다. 디버그 전용·AX 클라이언트 부착 시에만·값 변화 시에만.

유닛 테스트가 **`-5481.5`를 정확히 재현**했다(상주 페이지가 라이브보다 5,499pt **앞선** 경우).
참고로 그 지오메트리의 resident window 폭이 5,464pt로 거의 한 장 분량이다.

- [ ] 실기기에서 `verdict` 판독. **가설은 아직 미확정** — 프로브는 판별 수단일 뿐이다
- [ ] `resolved=0`이면 조상 매칭 규칙(`ancestor=resident_width`)을 실기기에 맞게 수정

### D-5. 릴리스 시크 단독 177~203ms (게이트 100ms)

**KPD 가설 폐기 기록**: "스크럽 프리뷰까지 전부 exact seek라 매 샘플이 long-GOP 재디코드를
친다"는 내 진단은 **틀렸다.** 같은 664 기록이 반증한다.

- 프리뷰 시크는 exact인데도 `maximum_input_decoder_completion_latency_ms`가 **2.6~14.9ms**,
  느린 완료는 81~119회 중 0~2회. 프리뷰에서 재디코드 비용이 발생하고 있지 않다.
- 100ms를 깬 값은 전부 `release_decoder_settle_ms`. 이 값을 기록하는 호출점은
  `finishScrubSeek` 완료 핸들러 **한 곳뿐**(`ContentViewModel+Playback.swift:1288`)이라,
  프리뷰 tolerance를 되살려도 이 숫자는 **0ms도 안 줄어든다.**
- 따라서 200ms는 물리적 하한이 **아니다**. 같은 매체·같은 exact tolerance의 랜덤액세스
  디코드가 2.6~14.9ms다.
- `video_preview` 레인이 요청 프레임을 기록한다는 사실은 "관대한 프리뷰가 안전하다"는
  근거가 아니라 **그 회귀가 계측에 안 잡힌다**는 뜻이다(fail-open). 계약을 계측 사각지대에서
  깨는 변경이라 반려됐다.

남은 질문은 하나로 좁혀졌다:

**665 대 666 대조로 강한 단서 확보** — 릴리스 경로는 두 갈래이고 그 갈래가 전부를 가른다:

| `release_terminal_route` | `release_seek_completion_ms` | `release_main_actor_busy_total_ms` |
|---|---|---|
| `reused_completed_seek` (인라인) | **3.4** | 0 |
| `awaited_active_seek` | **168.3** | 165.25 (귀속 `unattributed`) |

665는 `AISS_RELEASE_SEEK_PRIMING`이 전달돼 `effective=true`였고 5레인 중 4레인이 reuse 경로였다.
666은 그 플래그가 **전달되지 않아**(12→11개) `effective=false`였고, 느려진 레인이 그대로
`awaited_active_seek`로 바뀌었다. 즉 **느린 릴리스 = reuse 경로를 못 타는 경우**다.

- [ ] `terminalScrubCanReuseCompletedSeek`가 **언제 reuse를 거부하는지** 확정. 거부 조건을 좁힐 수
      있으면 168ms가 3.4ms가 된다. ⚠️ reuse는 stale 프레임 위험을 지므로 **조건을 넓히려면
      왜 안전한지 근거 필요**
- [ ] **덱스에게**: 인터랙션 레인의 프라이밍 플래그를 사이클마다 바꾸지 말 것. A/B로 돌리려면
      두 암을 같은 사이클에 명시적으로 돌리고, 아니면 항상 같은 값으로 고정할 것.
      665↔666 비교가 이것 때문에 교란됐다
- 참고: 등속 벤치라 primer 자체(`priming_issued`)는 여전히 0이다. 위 효과는 primer 발화가 아니라
      **플래그가 게이트하는 reuse 경로** 때문이다 — 둘을 섞지 말 것
- 키프레임 간격 스캐너 신설은 **하지 않았다** — 위 반증으로 근거가 사라졌고
  코덱 sync-sample 메타가 코드베이스에 없어 AVAssetReader 스캔 신설이 필요했다

### D-6. 드래그 동기화 실패의 절반은 translation 단독 (664 근거)

664 `timeline_drag_surface_frame_sync` 19건 중 15건 fail. 분류:

| 유형 | 건수 | 상태 |
|---|---|---|
| video_preview 단독 이상치 (47983 고착 / +68 / −128 / +47594) | 4 | **원인 확정·수정 커밋** `16acb50c5` |
| 열기 복원 시 타임라인 내부 불일치 (자막 레인만 0) | 2 | 같은 수정이 겨냥 |
| **프레임 전원 일치인데 translation만 어긋남** | 5 | 계측 추가(`a66f4ad06`), 665 로그로 판정 |
| 재생 시작·정지 경계 mixed state (3·6·11프레임) | 3 | **미해결** |

확정된 근본 원인: 정지 상태에서 리테인드 렌더 클록의 **유일한** 시간 소스가 라이브 위치
버스인데, `seek(toFrame:)`의 비-스크럽 분기가 AVPlayer와 프리뷰 레인에만 프레임을 주고
그 버스에는 아무것도 발행하지 않았다. 그래서 `<<`/`>>` 트랜스포트 탭·룰러 탭·프로젝트
열기에서만 레인이 이전 프레임에 머물렀고, 무관한 재레이아웃이 우연히 재앵커할 때 따라왔다.
독립 계측(`timeline_seek_settle_frame_sync`)이 같은 결론: 4회 시크 중 1회만 settle,
260~1033ms 동안 레인은 계속 389.

**46636pt 항목 = 원인 확정·수정 커밋(`63f45631c`).** 좌표계 의미 불일치가 아니었다.
자막 레인의 렌더 클록이 **직전 줌 단계의 contentWidth**를 들고 틱했다. 투영 캐시는
5~9ms 안에 원자적으로 새 폭을 채택하는데, 파형 캔버스는 업데이트마다 폭을 클록에
다시 쓰는 라이터가 있고 자막 캔버스에는 없었다. 역산한 폭이 전부 실제 줌 단계에
정확히 떨어졌고(쓰레기 값 0건) **항상 자막 레인만 "나가는 단계"**였다.

- [ ] 화면에 그 상태가 **얼마나 오래 남았는지는 미확정.** 비-라이브 분기의 `settle()`이
      덮을 수 있는데 그 settle은 원장에 기록되지 않는다(계측 공백 실재).
      `screenshots/burst/pinch-zoom/`이 **비어 있어** 줌 전환 순간 스틸이 0장이다
- [ ] mixed-state 3건(재생 시작·정지 경계 3~11프레임)은 아직 범인 없음
- [ ] **시간 위젯·에디터 선택은 레인 비교에 들어 있지 않다** → 그 표면에 대해 fail-open.
      `playhead_time_widget_placement_sample`에 프레임·시각 필드가 **없어** 조인도 불가.
      참고: 조인 가능한 값으로 본 결과 모델 표시가 레인보다 42~143ms **앞선다**(뒤지지 않는다).
      하네스가 "모델 발행 → 스크럽" 2단계로 도는 구조 탓일 수 있어 실기기 물리 입력과 다를 수 있다

### D-7. 미디어 없는 프로젝트를 열면 직전 영상이 선택된 채로 남는다

665 Apple 레인 조사 중 인접 위험으로 발견(미수정, 근거만 확보).

미디어가 없는 프로젝트를 열면 `ContentViewModel+FCPXMLProjectApply.swift:69-71`이
`mediaExists`일 때만 `replaceSelectedVideoURL`을 호출한다. 따라서 미디어가 없으면
**직전 세션의 `selectedVideoURL`이 그대로 남는다.** 그 상태로 자동 자막을 누르면
**직전 프로젝트의 영상**을 인식할 수 있다.

**인식 오염만 차단 완료 (`f9a38f3ea`). "즉시 비우기"는 반증됐다.**

`mediaExists`는 갓 파싱한 URL에 대한 맨 `FileManager.fileExists`인데,
`reconcileNLERuntimeAssets` → `resolvedFileBackedRuntimeURL`은 **북마크/보안스코프로 같은 소스를
해석해낸다**. 즉 `mediaExists == false`가 "이 선택은 남의 것"의 증거가 못 되고, 그 조건으로 비우면
**실제로 재생 가능한 프로젝트의 선택·웨이브폼 아이덴티티·오토세이브 videoPath·Recent 게이트까지
함께 잃는다.** Photos 프로젝트는 여는 중 동기적으로 이미 `selectedVideoURL = nil`을 한다.
실제 구멍은 `!mediaExists` + 사이드카 Photos 식별자 없음(파일 미디어 분실·자막 전용 프로젝트)뿐이다.

거절 조건은 셋이 **전부** 참일 때만(파일시스템 접근 없음): 타임라인이 소스 1개 이상 선언 ·
어떤 클립에도 런타임 미디어 미부착 · 인식 URL이 선언된 파일 소스에 없음.

- [ ] **잔여(설계상 남김)**: 스테일 `selectedVideoURL` 자체는 그대로다. 따라서
      **오토세이브 `videoPath`·Recent 기록·웨이브폼 아이덴티티는 여전히 직전 프로젝트 URL을 볼 수 있다.**
      이번 작업은 인식 오염만 막았다 — 나머지는 별도 판단 필요

### D-4. 계측 신뢰성

- [ ] `background_build_elapsed_ms` 시간 기준 검증 (자막 0개 인덱스가 270.9ms로 기록)
- [ ] 전 계측 시간 기준 단일 `CACurrentMediaTime()` 델타 통일 + 시작 시각 동봉

---

## 6-B. 외부 NLE 조사 결과 (참조 — 근거는 `9d2ac76cd` 이전 판)

| # | 결론 | 적용 |
|---|---|---|
| R-1 ✅ | OTIO 소유권 분리 (Apache-2.0, **코드 채택 가능**): MediaReference가 available_range 소유, 트림=source_range 쓰기 1회 | peaks 소스 도메인 소유 구조 |
| R-2 ✅ | BBC `.dat`: 고정 헤더+평탄 배열, 뷰포트 pread 가능. **파일당 1줌레벨** | peaks 디스크 캐시 포맷 |
| R-3 ✅ | Ardour: 모델=full double, **래스터라이저 직전 뷰포트 변환**. 32767px 임계는 Cairo 잔재 | `content_width` 문제 (C-5) |
| R-4 ✅ | Chromium cc/RenderingNG 스냅샷 발행 (BSD-3). **lock-free 아님 — 블로킹 복사** | 계약 8 설계 (A-5) |
| R-5 ✅ | cc PictureLayerTiling + Ardour bbox 컬링. 멀티스케일 타일링=출하된 LOD | D-1. 풀링 선례는 없음 |
| R-6 ⚠️ | OTIO RationalTime은 double 쌍 — 정수 유리수 아님 | 현행 `FrameTimeQuantizer.rate` 정수 유리수 방식 **유지가 정답** |
| R-7 ❌ | UI 경계 비용: 전 주장 기각 — **우리 실측이 유일한 증거.** 안 1 vs 2는 A/B로만 | C-5 |
| R-8 ❌ | GPU 텍스트+AX 공존: 검증 통과 0건 — **선례 없음 = 안 2 위험 상향** | C-5 |
| R-9 ❌ | 장문 STT: 검증 통과 0건 — 우리 프로브 데이터가 유일한 근거 | 5절 |

---

## 7. 합격 기준 (계약 1~16의 계측 환산 — 전부 0)

`desync_rate` · `max_surface_frame_delta` · `playhead_center_violation_count` ·
`over_240hz_budget_count` · `ui_deform_count` · `post_release_align_delta_frames` ·
`waveform_length_delta_frames` · `global_playhead_delta` / `global_viewport_box_delta` ·
`editor_center_violation` · `static_rebuild_count_by_role`(geometry 사유) ·
1,000자막 벡터 예산 전건 통과.

**하나라도 0이 아니면 성능 수치와 무관하게 실패.**

---

## 8. 🔴 오너 결정 대기 (전부 여기 모음)

2026-07-29 오전 객관식 확정: Whisper=품질 비교 후 결정 / 저줌=밀도 띠 전환 /
B-3=재대조 진행(완료) / AGENTS.md=완화 수정(반영 완료) /
**강조 행 = 재생되는 자막 우선 1행**.
**🔒 자막에디터 UI 동결 (2026-07-29 오전 오너 확정)** — "자막에디터 UI는 OK, 이걸로
fix, 더 이상 수정 금지." 663 상태가 최종. 이 확정이 이전 "B-3 배송 목록 기준 통일"
결정을 **대체**한다(통일 4건 취소·원복). 이후 에디터 UI 변경은 오너 신규 지시로만.
(시각과 무관한 결함 수정 — AX·재진입 발행·성능 — 은 동결 대상 아님)
**자막 세그먼트 지오메트리 = 매번 전량 재계산 확정** — 평탄 배열 일괄 산술(전량)로
계산하고 반영만 차분(662 방식 유지). 창 제한식 부분 계산은 채택하지 않음.
드래그/줌 중 컨테이너 변환 1회 + 정착 시 전량 재배치 정책은 유지.
B-3 재대조 결과: 잔여 5건 중 4건(gap 선택 크롬·마커 배지 모양·gap 액션 버튼·스크롤바 썸)은
배송 목록 기준 통일 진행, 구분선 2pt는 기계 정렬. 오너 스크린샷은 handoff/에 넣으면 KPD가
자동 감지·판독하기로 함.

| # | 항목 | 배경 |
|---|---|---|
| ✅ 확정 | **편집 중 다른 행 탭 = 커서가 그 행으로 옮겨간다** (2026-07-29 오너) | 키보드도 남고 커서도 탭한 행으로 이동. 현재 구현은 키보드만 남기고 커서·크롬이 사라짐 — 구현 필요 |
| ✅ 확정 | **화이트 모드에서 플로팅 팝업도 밝게** (2026-07-29 오너) | 지금은 `EditorChromePalette.darkPopupSurface`로 설계상 어둡게 유지 중. 밝게 바꾸고 대비 4.5:1 재확보 필요 |
| ✅ 확정 | **자막 타일 캐시 여유 = 현행 유지(0)** (2026-07-29 오너) | 실사용 팬 1회당 타일 0.52건·페이지 0.48건으로 이득이 작다. 합성 스윕의 72회는 실사용의 9배 과대평가 |
| ✅ 확정 | **기존 `.aissproj` 파일은 그대로 둔다** (2026-07-29 오너) | 그 저장 경로가 DEBUG 전용이라 출하 사용자에겐 생성 불가. 마이그레이션 만들지 않음 |
| ✅ 확정 | **편집모드 종료 = 연필 버튼 또는 키보드 숨기기 버튼** (2026-07-29 오너) | 그 둘일 때만 키보드가 내려간다. 텍스트 커밋·다른 자막으로 이동 등 나머지는 **편집모드 안**이므로 키보드 유지. 현재 `exitKeepsSoftwareKeyboard`가 무조건 `false`라 모든 종료에서 내려간다 — 구현 필요 |
| ✅ 확정 | **외장 키보드 연결 시 소프트 키보드 사라지고 일반모드에서 편집** (2026-07-29 오너) | 소프트 키보드가 올라온 상태에서 외장 키보드가 연결되면, 소프트 키보드는 사라지고 **일반모드에서 편집이 계속 가능**해야 한다 |
| ✅ 확정 | **새 프로젝트는 `fcpxml`로 저장** (2026-07-29 오너) | 지금은 `.aissproj`로 쓰는데 스토어가 `fcpxml`만 관리해 저장한 프로젝트를 목록·열기에서 못 찾는다. 저장 쪽을 스토어에 맞춘다. ⚠️ 이미 `.aissproj`로 저장된 파일은 여전히 안 열리므로 그 처리는 별도 판단 |
| ✅ 확정 | **화자 상한 4 유지** (2026-07-29 오너) | 현재 값 그대로. UI 변경 0, 과분할 0건. 6 상향은 채택 안 함 |
| ✅ 확정 | **파형 캐시 스키마 올림** (2026-07-29 오너) | fps 불명 소스의 옛 30fps 격자를 무효화한다. 대가: 전 사용자가 긴 소스마다 최초 1회 재디코드(약 40초) |
| 1 | Whisper 재승격 최종 판단 | **665에 Apple 쪽 실측 재료 처음 확보**: 28분 실음성 프록시에서 633큐, confidence 544샘플·`mean_confidence_max 0.939`. ⚠️ **SRT 모양으로 엔진을 평가하지 말 것** — 633큐 중 229개가 정확히 3200ms이고 경계 580/632가 gap 0인데, 이는 Apple 특성이 아니라 **우리 패키징 정책**(`hardMaxDurationSec 3.2` / `minDurationSec 0.3` / `maximumGapP95Sec 0.12` / `minimumCoverageRatio 0.985`)이 두 엔진에 똑같이 적용된 결과다. 유효한 비교는 **같은 프록시·같은 정책**으로 Whisper를 한 번 더 돌려 텍스트 정확도를 대조하는 것뿐이다 |
| 2 | ~~B-3 잔여~~ | **종결** — 에디터 UI 동결 확정으로 통일 작업 취소(2026-07-29) |
| 3 | 실기기 육안 잔여 | 화이트모드 색상 / 빨간 점선 글로우 (에디터 UI는 오너 OK 확정으로 종결) |
| 4 | 출시 클로즈아웃 | 라이선스 패킷 승인 · 지원/개인정보 페이지 게시(원고 준비됨) · 스크린샷 12장 · Connect 입력 |
| 5 | 외부 앱 호환 확인 | LumaFusion 열기 · Final Cut 왕복 |
| 6 | **iPad 재부팅 (30초, 대표님 편하실 때)** | ⚠️ **설정 문제가 아니었다. 오너가 토글을 켰는데도 실패했고, 진단이 그 이유를 밝혔다.** 664·665·666 세 사이클이 **정확히 60.13초**(60.135/60.131/60.122)에서 동일 실패 — 하드코드 타임아웃이 매번 정상 만료된 것이지 우연이 아니다. Runner는 매번 **새 PID**(3216→3415→3549)로 떴는데도 동일 실패 → 원인은 Runner가 아니라 **기기에 상주하는 automation 세션 데몬**이다. 결정적 대조군: **같은 기기·같은 OS 빌드(23F84)로 663 사이클(07:35·08:44 KST)이 automation mode를 0.5초 내에 확립하고 테스트를 32~2293초 정상 실행했다.** 즉 08:44 이후 무언가 wedged 됐다. DDI(`isUsable/contentIsCompatible: true`)·페어링(`paired`/`tunnel connected`)·버전(Xcode 26.6 / iOS 26.5.2)은 전부 정상, 타임아웃 연장 옵션은 xcodebuild·Xcode 설정 어디에도 없음. **재부팅 후 XCUI 1회가 판정을 끝낸다** — 즉시 확립되면 원인 확정, 또 60초면 후보 배제 후 Console.app 라이브 로그가 유일한 수단 |
| 7 | 올가미 기본 레일 노출 | `defaultPlacements`는 6슬롯 고정(skipBoundaries·playPause·cutSubtitle·cutClip·undo·redo). 올가미를 기본 노출하려면 **하나를 빼야** 한다(추가 불가) |
| 8 | 올가미 범위 버튼 문구 | 현재 `Range Left / Range Right`(범위 왼쪽/오른쪽). "확장/축소"는 방향에 따라 의미가 뒤집혀 피했다. 다른 표현 원하면 JSON 한 줄 |
| 9 | 화자 상한 5명 이상? | **(A) 4 유지**(현재 적용, UI 변경 0, 과분할 0건) / **(B) 6으로 상향**: 6인 픽스처에서 4명까지 회수하지만 신규 슬롯 색 2개+화이트모드 변형 신설, 행 배지 피커 5줄→7줄(**에디터 UI 동결과 충돌**), 클러스터링 3배. cap 8은 과분할 실측돼 비추천 |
| 10 | 배지 탭 순환이 3개 고정 | 인식은 이제 S4를 만들지만 **배지 탭 순환은 S1→S2→S3만** 돈다(S4 행에서 탭하면 S2). 피커로는 S4 선택 가능. 순환을 4개로 넓힐지 |
| 11 | 자막 스타일 커스터마이즈가 S1~S3만 | S4는 기본 보라(`#D682FF`)로만 나온다. 확장 여부. (부수 위험: 사용자가 S1~S3 커스텀 색을 `#D682FF`로 지정하면 SRT 재열기 시 S4가 그 화자로 흡수됨) |

## 9. 실행 순서

```
[진행 중] C-1 잔여 이관+D-4 시계 · D-2 종결판정+D-3 로깅 · A-1 감사 · 줌 배율 어긋남
[다음]   5-A 하트비트 실측 1회 → D-1 밀도 띠 존폐 판정 · C-4 인덱스 증분
[이후]   A-5 단일 변수 승격 · C-2 확대 · C-3 매트릭스
[대기]   5-C 프로브 판독 (레인 확보됨, 값 판독만) · 릴리스 시크 203ms 원인
[마지막] C-5 구조 재검토 (결함 0 + 계측 신뢰 확보 후)
```

**665 실기기에서 종결된 것**: A-2(재생·시크 4/4 정착) · 저줌 빈 레인 복구 · 플래그 전달 증명.

## 부록 — 잔여 위생

- [x] ~~`ENV_JSON`에 플래그 키 추가~~ → **종결**: 이름 목록이 아니라 접두사 규칙으로 교체.
      호출자 환경의 모든 `AISS_*`가 그대로 전달되고, 레인 시작 시 요청값 대 실제값을 기록해
      불일치면 분석기가 하드 FAIL (47328fd6a)
- [ ] 하네스 게이트 `missing_whisper_vad_shared_clip_audio_cache_record`가 cold-cache
      전제라 구조적 실패 — 덱스 쪽 기대값 갱신 필요 (앱 발화는 정상 확인됨)
