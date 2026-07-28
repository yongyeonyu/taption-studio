# KPD 오너 지시 트랙 (build 654 기준)

> **이 문서의 범위 — [KPD_DEBUG_PROMPT.md](KPD_DEBUG_PROMPT.md)와 겹치지 않는다.**
>
> | 문서 | 범위 |
> |---|---|
> | `KPD_DEBUG_PROMPT.md` (덱스 작성) | 타임라인 결함 5개 — 표시 증명, Metal 계약, 벡터 스파이크, 0% 종료 지연, 테스트 하네스 |
> | **이 문서** | **오너가 2026-07-28 세션에서 직접 지시한 계약·구조·UI 회귀·음성인식** |
>
> 덱스 프롬프트는 *"Do not move the engine, rewrite the rendering architecture,
> modify speech recognition or broaden UI behavior in this task"* 로 범위를 좁혔다.
> 그 범위 밖의 오너 지시가 이 문서에 있다. **덱스 프롬프트를 수정하지 말 것.**

- 기준: `main` = `67d2abb55` / `AppVersion.current` = `01.06.23` / build `655`
- 근거 로그: `TaptionLogs-20260728-210754.txt.gz` (세션 8) + `TaptionLogs-20260728-220025.txt.gz` (세션 17, 신규 9)
- **미완료 작업만 남긴다.** 랜딩된 항목은 릴리스 노트와 Git이 기록한다

---

## 0. 오너 확정 사항

| 결정 | 내용 |
|---|---|
| **GPU 정지 (Metal 계약)** | **킬스위치 A/B 측정을 먼저.** 수정 방향은 측정 후 결정 → 덱스 프롬프트 2항이 이미 반영 |
| **음성인식** | **Apple 경로 청킹부터 착수.** Whisper 윈도우 조정(3분→7·10분)은 후순위 |
| **작업 배분** | **독립 그룹만 병렬.** UI 회귀·음성인식은 타임라인과 파일이 겹치지 않아 병렬 안전 |

> ⚠️ 병렬 실행 시 **빌드 직렬화 락 필수.** 동시 다중 `xcodebuild`가 과거 디스크를
> 가득 채워 모든 셸을 교착시킨 전력이 있다.
> ```bash
> LOCK=/tmp/.taption-build.lock
> for i in $(seq 1 120); do mkdir "$LOCK" 2>/dev/null && break || sleep 15; done
> trap 'rmdir "$LOCK" 2>/dev/null' EXIT
> ```

---

## 1. 오너 확정 계약 1~16

앱의 **기본 동작**이다. 성능·최적화보다 우선하며, 이를 깨는 어떤 결과도 통과시키지 않는다.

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
11. 드래그·줌에서 **편집/일반 모드 무관**, 실시간 싱크가 맞아야 하고
    **UI는 그 동작 중에 절대로 깨지거나 변형되면 안 됨**
12. **동작을 마친 뒤에도** 싱크 불일치로 UI가 틀어지면 안 됨
    (예: 클립 세그먼트와 자막 세그먼트 얼라인 어긋남)

> **11은 동작 중(transient), 12는 동작 후(persistent).**
> 동작 중에만 맞고 릴리스 후 어긋나는 것, 반대인 것 **둘 다 실패**다.

### 웨이브폼 정확성 (13~14)

13. **웨이브폼의 길이와 동영상의 길이는 항상 일치.** 웨이브폼 생성 함수를 한 번 더 정확히 점검
14. **프레임을 시간으로 양자화하는 함수를 사용해 웨이브폼도 정확히 프레임 단위로 정렬**

### 표면 확장 (15~16)

15. **글로벌 세그먼트도 전체 싱크 대상.**
    15-1 현재 화면을 보여주는 **화면박스** / 15-2 현재 플레이헤드 위치를 보여주는 **빨간 줄**
16. **자막 에디터는 항상 중앙에 고정되어 포커싱.**
    시작 = 맨 **위**, 진행하며 아래로 내려와 **중앙 고정**, 끝 = **맨 하단**으로 포커싱 이동

**→ 동기화 대상 표면은 4개가 아니라 6개다.**

### 프레임 기준

- 프레임은 **동영상의 프레임**에 맞춰 동작
- 소스가 **30fps·60fps 혼합**이면 **가장 고사양(최대 fps)에 싱크**
- 시간↔프레임 변환은 **반드시 기존 양자화 API를 통과.** 새로 만들지 말 것

| API | 위치 |
|---|---|
| `FrameClockSync.frame(for:fps:mode:)` | `UX/Release/FrameClockSync.swift:499` |
| `FrameClockSync.time(for:fps:)` | `:503` |
| `FrameClockSync.snappedTime(_:fps:)` | `:519` |
| `FrameClockSync.frameCount(duration:fps:)` | `:511` |
| `FrameTimeQuantizer.rate(for:)` | `UX/Release/FrameTimeQuantizer.swift` |

> ⚠️ **`FrameTimeQuantizer.seconds(from:)`(`:241`)는 양자화 함수가 아니다.**
> 이름과 달리 내부는 `CMTimeGetSeconds` + 유효성 가드뿐이며 **fps를 받지도 않는다.**
> 프레임 정렬 목적으로 쓰면 안 된다. (아래 A-1 참조)

---

## 2. 코드 조사 결과 — 계약 대비 공백

### A-1. 웨이브폼 길이가 프레임 양자화를 거치지 않음 (계약 13·14 위반)

`Core/Release/Media/AudioWaveformExtractor.swift:163–166`

```swift
let duration = max(FrameTimeQuantizer.seconds(from: try await asset.load(.duration)), 0)
```

`FrameTimeQuantizer.seconds(from:)` 실제 구현 (`UX/Release/FrameTimeQuantizer.swift:241`)

```swift
static func seconds(from time: CMTime) -> TimeInterval {
    guard time.isValid, time.isNumeric else { return 0 }
    let value = CMTimeGetSeconds(time)
    return value.isFinite ? value : 0
}
```

**두 길이가 서로 다른 도메인을 쓴다.**

| 대상 | 산출 | 도메인 |
|---|---|---|
| 웨이브폼 | `CMTimeGetSeconds(asset.duration)` | **양자화 안 된 실수 초** |
| 타임라인 `totalFrames` | `FrameClockSync.frameCount(duration:fps:)` | **프레임 반올림** |

GPU 셰이더가 둘을 각각 유니폼으로 받아 비율 매핑한다
(`TimelineWaveformGPUScene.swift:786–787` — `sourcePeakCount`, `packet.totalFrames`).
도메인이 어긋나면 **웨이브폼 오른쪽 끝이 영상 마지막 프레임에 착지하지 않는다.**

30fps · 자산 `180.017s` 예:
`totalFrames = round(180.017×30) = 5401` → 타임라인 `180.0333s` vs 웨이브폼 `180.017s`
→ **0.0163s ≈ 0.49프레임 드리프트.** 저배율에선 안 보이나 고배율에서 누적된다.

**작업**
- [ ] `duration`을 프레임 경계로 스냅 (`FrameClockSync.frameCount` → `FrameClockSync.time`)
- [ ] `AudioWaveformExtractor.framesPerSecondHint`를 **필수 입력으로 승격** 또는 nil 시 fail-closed.
      **기본값 30fps 대체 금지** — 60fps 소스에서 조용히 틀어진다
- [ ] `FrameTimeQuantizer.seconds(from:)` **오용처 전수 조사**

### A-2. 검증에서 빠진 표면 (계약 3·4·15)

현재 동기화 검증(`surface_frame_match`, `presented_frame_min/max`, `geometry_frame_match`,
`all_surface_sync_status`)은 **`TimelineTrackHostView.swift` 한 곳, 핀치 이벤트에만** 존재하고
`retained_surface_roles`는 `subtitle_frame_track,waveform_panel` 둘뿐이다.

- [ ] **비디오 미리보기** 편입 (계약 3)
- [ ] **자막 에디터** 편입 (계약 4)
- [ ] **글로벌 화면박스 + 플레이헤드 빨간 줄** 편입 (계약 15)
- [ ] 드래그·재생·시크에도 동일 검증 적용 (현재 핀치 전용)

### A-3. 글로벌 캔버스가 프레임이 아니라 분수를 쓴다 (계약 8·15)

`UI/Release/SubtitleGlobalCanvasView.swift`에 빨간 줄(`drawPlayheadIndicator` `:630`)과
화면박스가 이미 있다. 문제는 도메인이다.

```swift
let playheadX = viewportRect.minX + viewportRect.width * playheadRelativeFraction(in: snapshot)
```

메인 타임라인은 **정확한 프로젝트 프레임**, 글로벌 캔버스는 **정규화 `Double` 분수**.
**계약 8과 정면 충돌**이며 장시간 영상에서 1프레임 오차 위험이 있다.

- [ ] `playheadFrame`(스냅샷에 이미 있음)에서 **직접** X 계산, 분수는 최종 표시 단계에만
- [ ] `shouldDeferGlobalCanvasOverviewSelectionPublication`
      (`ContentViewModel+PlaybackSubtitleSync.swift:670`) 지연이 **하이라이트 지연으로
      이어지는지** 코드로 확정. 이어지면 계약 1~4 위반
- [ ] `globalCanvasOverviewPreviewFPS` 회귀 방지 테스트 (현재 최대 디스플레이 FPS로 정상)

### A-4. 자막 에디터 경계 거동 (계약 16)

상단 클램프는 이미 있다 — `max(0, rowCenterY - viewportHeight/2)`
(`UX/Release/SubtitleEditorScrollFollowPolicy.swift:283`). 오너 요구의 "맨 위에서 시작해
중앙으로"를 이게 만든다.

- [ ] **하단 클램프 확인** — `min(contentHeight − viewportHeight, ...)`가 있는지.
      없으면 "끝에서 맨 하단으로 포커싱 이동"이 일어나지 않음
- [ ] **섹션 인셋 방식 여부 확정.** `:268` 주석의 *"First/last-row section insets"* 는
      **첫 행도 중앙에 올리는 기법**으로 오너 요구와 **정반대**다. 주석만 보고 판단 금지
- [ ] 경계 거동을 **편집·일반 모드 양쪽**에서 확인 (계약 5)

### A-5. 단일 변수 승격 (계약 8)

**새 자료구조를 만들지 말 것.** `TimelinePresentationPacket`
(`UX/Release/TimelineScenePresentation.swift:41`)이 이미 `generation` `documentVersion`
`projectFrame` `totalFrames` `playheadTime` `contentOffsetX` `contentWidth`
`viewportWidth` `centerX` `isPlaying`을 보유한다.

- [ ] `TimelinePresentationPacket`을 단일 진실로 승격, 6표면 전부를 글로벌 함수 하나로 결선
- [ ] `nleTimelinePrimaryFPS`(`ContentViewModel.swift:325`)가 **혼합 소스에서 최대 fps**로
      해석되는지 확인, 아니면 수정

---

## 3. UI 회귀 — 오너 지시

> **B-1(빨간 점선) · B-2(선택 시 텍스트 팝업) · B-3(스크롤/정지 UI 차이)은 랜딩 완료.**
> 커밋 `4f1a4824a`, 릴리스 노트 `docs/release_notes/RELEASE_v01.06.23.md`.
> **잔여는 아래 두 항목뿐이다.**

### B-3-잔여. 스크럽/정지 표면 불일치 — 오너 판단 필요 11항목

30개 대조 항목 중 12건을 배송 목록 기준으로 맞췄다. 남은 11건은 **기존 테스트된 계약을
바꿔야 해서 임의로 처리하지 않았다.**

| 항목 | 차이 | 비고 |
|---|---|---|
| gap 행 선택 크롬 | 스크럽에 없음 / 배송에 있음 | **테스트된 계약 변경 필요** |
| 액티브 강조 개수 | 스크럽 1행 / 배송 최대 2행 | **테스트된 계약 변경 필요** |
| gap 행 화자 레인 폭 | 스크럽에 죽은 레인 존재 | |
| 타임태그 테두리 높이·코너 커브 | 불일치 | |
| 타임태그 구분선 `-2` 캡 | 불일치 | |
| 소스 라벨 앵커 | 스크럽 우측 / 배송 텍스트 직후 | |
| 마커 카운트 배지 구성 | 스크럽 첨자 겹침 / 배송 인라인 캡슐 | |
| gap 액션 버튼 폰트·크기·코너 | 불일치 | |
| 스크롤 인디케이터 동작 | 크롬은 일치, 동작 불일치 | |

- [ ] 위 11건 각각 **배송 목록 기준으로 통일할지** 오너 판단
- [ ] `finalHandoffDelay = 0.05`(`SubtitleEditorScrollFollowPolicy.swift:273`) 유지 여부 —
      전수 대조가 근본이고 50ms 창은 불일치가 노출되는 통로일 뿐이다

### B-1-잔여. 빨간 점선 글로우 제거 확인

1pt 선에 `radius 1.5` 글로우가 남으면 1픽셀로 읽히지 않고 클립판에도 없어서 제거했다.
**오너 명시 지시가 아니므로 실기기 확인 후 판단이 필요하다.**
되돌릴 지점은 `SubtitleBoundarySnapFeedback.swift` 한 곳.

- [ ] 실기기에서 빨간 점선 1pt 육안 확인, 글로우 필요 여부 판단

### B-4. 편집 상태인데 소프트키보드 미표시

**build 653 실기기에서 확인됨.** 덱스 프롬프트 5항은 이를 *"harness precondition"* 으로
분류했으나, **오너 확정 키보드 계약 위반 여부를 제품 쪽에서도 확인해야 한다.**

오너 확정 계약: 편집모드 키보드는 **명시적 숨김만** / 재생은 **커서만** 숨김 /
정지 시 플레이헤드 세그먼트 **캐럿 맨 끝**(gap이면 없음) / 재생 중 행 탭 = **정지 + 포커스**

> 과거 같은 계열 패턴 — **"지우는 코드가 자기가 막는 게이트의 하류에 있는 블로커."**
> **시계 없는 블로커부터 의심할 것.**

- [ ] 편집 모드 진입 → 키보드 표시 요청 → 실제 표시 사이의 게이트 전수 추적
- [ ] 최근 리팩터링(리테인드 GPU 씬, `SubtitleEditorScrubTranscriptSurface` 신설)이
      first responder 획득 경로를 가로채는지 확인
- [ ] **B-2와 같은 편집 표면 영역이다** — 표면 교체가 first responder를 놓치는지 함께 확인

관련 파일: `UI/Release/EditorCanvasView+Keyboard.swift`,
`UX/Release/EditorTextInputNavigationController.swift`,
`UI/Release/EditMode/EditorCanvasView+SubtitleEditorEditMode.swift`

### B-1~B-4 공통 구조

**B-2와 B-3은 같은 패턴이다 — 상태에 따라 서로 다른 텍스트 표면으로 교체하는데,
그 표면들이 픽셀 단위로 일치하지 않는다.**

| 항목 | 교체 트리거 | 교체 대상 |
|---|---|---|
| B-2 | 선택/편집 세션 진입 | 세그먼트 블록 텍스트 표면 |
| B-3 | 스크롤 시작/종료 | 자막 에디터 행 표면 |

- [ ] **표면 교체 동일성 테스트 신설** — 교체 전후 픽셀 동일을 강제.
      현재 그 장치가 없어 한쪽 스타일만 바뀌면 조용히 어긋난다

---

## 4. 구조 개편 — 오너 지시

### C-1. Taption Engine 분리 및 버전 계약

**오너 지시:** 덱스가 진행한 내용은 꽤 잘 개발되었고 지금은 최적화·디테일 수정 단계다.
**UI·UX는 건드리지 말고** 최적화 관점에서만 진행하고, 해당 함수들만 리팩터링해
**`Core` 폴더 안에 모은다.** `taption engine` 같은 형식. **엔진 버전을 바꾸지 않는 한
성능을 좌우하는 함수는 변경 없이** 가고, **엔진 버전을 올리면 성능도 같이 올라가는** 식으로.

**이 작업은 재작성이 아니라 이동·명명·버전 부여다.**
`UX/Release/` **121개 중 113개가 이미 SwiftUI/UIKit을 import하지 않는다.**

| 파일 | import | 적격 |
|---|---|---|
| `TimelineScenePresentation.swift` | CoreGraphics, Foundation | ✅ |
| `TimelineSegmentSurfacePlan.swift` | CoreGraphics, Foundation | ✅ |
| `FrameClockSync.swift` | CoreMedia, Foundation | ✅ |
| `FrameTimeQuantizer.swift` | AVFoundation, Foundation | ✅ |
| `TimelineLiveSurfacePresentationPolicy.swift` | CoreGraphics, Foundation | ✅ |
| `WaveformRetainedRenderWindowPolicy.swift` | CoreGraphics, Foundation | ✅ |
| `PlaybackSubtitleSync.swift` | Foundation | ✅ |
| `AudioWaveformExtractor.swift` | Accelerate, Foundation | ✅ |
| `PlaybackRefreshClock.swift` | CoreMedia, Foundation, **UIKit** | ⚠️ 분리 필요 |

**제안 구조**

```
ios/Taption/Core/Engine/
├── EngineVersion.swift
├── Frame/         FrameClockSync, FrameTimeQuantizer, 프레임 단일 변수
├── Presentation/  TimelineScenePresentation, TimelineSegmentSurfacePlan
├── Policy/        LiveSurfacePresentation, WaveformRetainedRenderWindow, 고정/변동 판정
├── Waveform/      AudioWaveformExtractor, peaks 파이프라인
└── Sync/          계약 8 글로벌 동기화 함수
```

**들어가는 것:** 프레임 산술, 시간↔프레임 양자화, 표면 투영, 가시 범위 해석,
웨이브폼 peaks 파이프라인, 계약 8 글로벌 동기화 함수.
**들어가지 않는 것:** SwiftUI/UIKit 뷰, CALayer/CAMetalLayer 호스트, 제스처 인식,
문서/undo/저장, 로컬라이즈 문자열. → 엔진을 **호출**하지만 엔진 **안**에 있지 않다.

**경계 규칙 (기계적 강제)**
- [ ] `Core/Engine/` 아래 `import SwiftUI` / `import UIKit` **0건** 포커스드 테스트
- [ ] 엔진이 `ContentViewModel`을 참조하지 않을 것 — 의존 방향 **UI → 엔진 단방향**
- [ ] 엔진 함수는 `@MainActor`를 요구하지 않을 것 (`nonisolated` 유지)
- [ ] `PlaybackRefreshClock`의 UIKit 의존을 프로토콜로 분리, 구현체는 UI에 잔류

**버전 계약**
```swift
enum TaptionEngine { static let version = "1.0.0" }
```
- [ ] **단일 상수. 리터럴 복제 금지.** 테스트는 상수를 참조
- [ ] `validate_version.sh`에 검증 추가
- [ ] 로그에 `engine_version` 필드 포함
- [ ] 엔진 버전을 올릴 때 함께 남길 것: 직전 버전 대비 실기기 수치 비교 /
      합격 기준 전 항목 0 유지 증명 / 무엇을 바꿔 무엇이 빨라졌는지

> ⚠️ 이 저장소에는 버전 문자열을 `validate_version.sh`가 커버하지 않는 테스트 리터럴에
> 중복 보유하다 그 테스트만 조용히 실패한 전력이 있다
> (`versionMatchesCurrentReleaseCheckpoint()` 리터럴 4개). **같은 실수 반복 금지.**

- [ ] **UI·UX 무변경 확인** — 이동·명명·버전 부여만, 화면 동작 변경 0건

> **실행 순서 주의:** 파일 100+ 이동이므로 **다른 코드 작업이 없을 때** 수행한다.
> 덱스의 타임라인 5개 작업과 동시 진행하면 병합이 지옥이 된다.

### C-2. 고정부 / 변동부 UI 분리

**오너 지시:** 실제로 화면에서 변경되는 부분은 일부분인데 **고정부 UI는 항상 뿌려지고 있다.**
**고정부 / 변동부를 구분해서 최적화**하면 좋겠다.

**이미 잘 되어 있는 것 — 유지할 것**
`dynamic_selection_excluded_from_static_signature = true` (195/195 전건).
선택만 바뀔 때 정적 표면을 재빌드하지 않는다.

**문제 A — 정적 표면이 정적이 아니다**

`subtitle_static_render_surface_rebuilt` 195건의 재빌드 이유:

| reason | 건수 | 비율 |
|---|---|---|
| **`geometry`** | **151** | **77%** |
| `first_render` | 44 | 23% |

주 세션 실측: **15분 41초 동안 137회 = 평균 6.9초마다 1회.**
`visible_block_count` p50 52, **max 575**.

계약 7·11상 줌에서는 위치·bounds만 바뀌고 글리프·스트로크·터치타깃은 화면 공간 고정 크기다.
**기하 변화는 정적 텍스트를 재빌드할 이유가 되지 못한다.**

**문제 B — 분리가 자막 트랙 한 곳에만 있다**

```
surface_role = subtitle_frame_track    ← 195건 전부, 다른 값 없음
```

**룰러·웨이브폼·클립 스트립·비디오 미리보기·자막 에디터에는 없다.**
오너가 관찰한 "고정부 UI가 항상 뿌려지고 있다"의 실체.

- [ ] **`reason:"geometry"` 재빌드 제거** — 줌/팬에서 위치·bounds만 갱신. 재빌드의 77% 소멸
- [ ] 정적/동적 분리를 나머지 표면으로 확대
      - **고정부**: 룰러 눈금, 클립 파일명, 자막 글리프, 트림 화살표, 컷 삭제 `×`
      - **변동부**: 플레이헤드, 선택 하이라이트, 트림 고스트, 활성 자막 강조
- [ ] 고정부 재빌드 **허용 트리거 명시**
      - 허용: 문서 변경, 자막 텍스트 변경, 팔레트/테마, 폰트 크기, 뷰포트 크기
      - **불허: 줌 배율, 팬 오프셋, 플레이헤드 이동, 선택 변경, 재생 프레임 진행**
- [ ] `static_rebuild_count_by_role` 로그 추가 (현재 자막 트랙만 보여 다른 표면 낭비가 안 보임)
- [ ] 고정/변동 판정 정책을 `Core/Engine/Policy/`에 (판단은 엔진, 갱신은 UI)

### C-3. 표면 × 변경 종류 전용 함수화

**오너 지시:** 화면에 그려지는 부분과 변경되는 부분은 정해져 있으므로,
해당 부분을 **함수로 만들어 빠르게 호출**하는 방법도 좋아 보인다.

범용 무효화 경로 하나가 모든 변경을 처리하므로, 무엇이 바뀌었든 같은 값비싼 비용을 낸다.

**표면 (7)** `ruler` · `waveform`(Metal) · `clip_strip` · `subtitle_frame_track` ·
`video_preview` · `subtitle_editor` · `chrome`

**변경 종류 (7)** `pan_drag` · `playback_advance` · `zoom_pinch` · `seek_scrub` ·
`selection_change` · `text_edit` · `document_change`

| 조합 | 최소 작업 | 하면 안 되는 것 |
|---|---|---|
| `subtitle_frame_track` × `zoom_pinch` | position·bounds 폭 갱신 | 글리프 재생성, 정적 재빌드 |
| `subtitle_frame_track` × `selection_change` | 선택 크롬만 | 정적 서명 무효화 (이미 제외됨 — 유지) |
| `waveform` × `pan_drag` | 유니폼 1개 제출 | 리사이던트 버퍼 재준비 |
| `ruler` × `playback_advance` | **없음** (콘텐츠 불변) | 눈금 재생성 |
| `video_preview` × `seek_scrub` | 프레임 시크 | 레이아웃 재계산 |
| 전 표면 × `document_change` | 재빌드 허용 | — |

- [ ] 7×7 매트릭스 작성, 각 칸 최소 작업 명시
- [ ] **"작업 없음" 칸을 명시적으로 확정** — 현재는 그 칸들도 범용 경로 비용을 냄
- [ ] **분기 없는 정적 디스패치**로 구현 (열거형 인덱스 → 정적 테이블)
- [ ] 계약 8 글로벌 동기화 함수를 이 테이블의 **유일한 진입점**으로
- [ ] **"표면 교체" 항목 추가** — B-2·B-3이 표면 교체 시 픽셀 불일치다. 교체마다 동일성 검증

> ⚠️ **매트릭스가 계약 1~16을 축소하는 근거가 되면 안 된다.**
> "작업 없음"은 *이미 올바른 상태라 건드릴 필요가 없다*는 뜻일 때만 유효하다.
> 각 칸의 최소 작업은 **주장이 아니라 측정으로 확정.**

### C-4. 자막 메모리 매트릭스 — 자료구조는 이미 완성

**오너 지시:** 자막 전체를 메모리에 올리고 **시작프레임 / 자막** 매트릭스 구조로
넣었다가 필요시 바로 빼서 쓰는 구조.

**이미 구현되어 있다.** `FrameClockSegmentIndex`(`UX/Release/FrameClockSync.swift:18`)

```swift
struct Entry {
    let lowerBound: Int          // ← 시작 프레임
    let upperBound: Int          // ← 종료 프레임 (half-open)
    let segment: SubtitleSegment // ← 자막 본체
    @inline(__always) func contains(frame: Int) -> Bool { frame >= lowerBound && frame < upperBound }
}
private let entriesByLowerBound: [Entry]      // 시작프레임 정렬 배열
private let prefixMaxUpperBound: [Int]        // 이진 탐색용 prefix max
private let sortedOffsetsByID: [UUID: Int]    // ID → O(1)
```

**조회는 이미 목표 달성:** `target_lookup_ms` p50 **0.0435ms** = 예산의 **1.5%**,
`lookup_context_cache_hit` 35/35 전건, `action_over_240hz_budget` 35/35 `false`.

**문제는 재구축이다.** started **107회** / completed 90회 / **미완료 17회(16%)**.

- [ ] **`FrameClockSegmentIndex` 구조는 변경하지 말 것**
- [ ] **증분 갱신** — 자막 1개 편집에 646개 통째 재구축 금지.
      `sortedOffsetsByID` 주석에 근거가 있다:
      *"Timing-only splices preserve IDs and offsets, so they can retain this map unchanged."*
      **보존 경로가 실제로 타는지 먼저 계측**
- [ ] `rebuild_reason` 로그 추가 (현재 `rebuild_action`은 결과만, 원인 없음)
- [ ] **미완료 17회 조사** — 정상 무효화인지 스케줄링 낭비인지

### C-5. NLE 구조 재검토 — 오너 지시

**오너 지시:** 예전 테스트에서 Metal 전면 마이그레이션은 효과 없음을 확인했으나 **한 번 더 검토**.
240Hz 예산 안에서 실시간 동기화를 지키면서 모든 동작이 예산에 들어오는 구조를 추가 검토.
**필요시 native나 다른 언어로 최적화해도 된다.** 오너 의견: **GPU를 최대한 활용**하면 좋겠다.

**재검토가 반드시 설명해야 할 측정값**

| 구간 | 실측 | 성격 |
|---|---|---|
| `geometry_surface_max_ms` | 0.003 ~ 0.334ms | GPU/표면 |
| `retained_surface_max_ms` | 0.006 ~ 0.088ms | GPU/표면 |
| `encode_submit_ms` (Metal) | 0.045 ~ 0.185ms | GPU 제출 |
| `coordinator_transaction_overhead_max_ms` | p50 1.250 / p95 6.088 / **max 11.419ms** | **메인스레드 CATransaction** |
| `settle_materialization_ms` | p50 65.9 / p95 137.6 / **max 332.3ms** | **SwiftUI 머티리얼라이즈** |

예산 초과 13건 **전부**에서 `gpu_transform_max_ms` ≈ `coordinator_transaction_overhead_max_ms`.

> **병목은 렌더러가 아니라 경계 통과(SwiftUI commit → CATransaction → CALayer → Metal)다.**
> GPU 작업은 총 예산의 8% 미만. 렌더러만 Metal로 바꾸는 접근이 과거에 효과 없던 것과 일치한다.
>
> **다만 "GPU 활용 확대가 무의미"하다는 뜻은 아니다.** 정확히는
> **"CALayer/SwiftUI 경계를 남긴 채 렌더러만 Metal로 바꾸는 것"이 무의미**하다는 뜻이다.
> 경계 자체를 제거하는 GPU 확대는 **아직 측정된 바 없으며, 그것이 안 2의 요지다.**

**과거 결과의 범위 — 선행 확인 필요**

`docs/` 안에 "Metal 전면 마이그레이션 무효" 판정을 명시한 문서는 **없다.**
관련 증거로 보이는 것은 `ios/Reports/`의 xcresult뿐이다 —
`GPUScrollHost-590`, `GPUTransformHost-590`, `TimelineGPUScene-652`,
`TimelineGPUSceneSource-652`, `Focused-557-TimelineRenderSpine`.

- [ ] **과거 테스트 범위 확인** — *웨이브폼만*인지 *타임라인 전체*인지.
      전자라면 "전면 마이그레이션"은 **아직 시험된 적이 없고 무효 판정도 성립하지 않는다**

**구조안**

| 안 | 내용 | 겨냥 |
|---|---|---|
| **0** | 현행 + 결함 수정 (베이스라인) | **다른 안 측정 전에 이 수치를 먼저 확보** |
| **1** | 핫패스에서 SwiftUI 제거, UIKit/CALayer만 | `settle_materialization_ms` (max 332ms). 변경 반경 최소. **부가 이득: B-3이 구조적으로 소멸** |
| **2** | 타임라인 전 표면 **단일 CAMetalLayer** | `coordinator_transaction_overhead`. **오너 의견에 가장 부합** |
| **3** | 계약 8 함수를 native(C/C++/Rust) 코어로 | ⚠️ 현재 계산이 이미 0.003~0.334ms → **단독 효과 8% 미만.** 안 1·2와 결합 시에만 의미 |
| **4** | 디스플레이링크 단일 라이터 | 트랜잭션 중복. 안 1·2와 조합 가능 |

**안 2의 실질 리스크는 성능이 아니라 기능이다.** 자막 글리프를 직접 렌더링해야 하고
(글리프 아틀라스 필요), **AX 트리·텍스트 선택·소프트키보드 편집 타깃이 UIKit 뷰에 의존**한다.
`screen.editor` AX가 물리 iPad에서 간헐 탈락한 전력이 있다.
**성능 측정 전에 AX 노출 계획을 먼저 세울 것.**

**오너 추가 지시에 대한 판정**

| 지시 | 판정 | 실제 착지점 |
|---|---|---|
| 레이어별 GPU/CPU/NPU 자원 분담 | 분리는 **이미 완료** (`retained_surface_roles`, `geometry_surface_roles`, 별도 CAMetalLayer) | 경계 축소가 선행 — 안 1·2 |
| 64비트 활용 | CPU **이미 64비트** (`Int`=64bit, `UInt64` generation, 64비트 클립 아이덴티티) / **GPU 불가** (Metal은 double 미지원, `SIMD4<Float>`가 정상, 넓히면 대역폭·레지스터 2배) | 좁은 타입(`Int32`/`Float`) 사용처 전수 조사만 |
| 벡터·배열로 줌 최적화 | 증상 확인, **원인은 반대 방향** (아래 D-2) | `content_width` 비례 계산 탐색 |
| NPU 활용 | 타임라인 **불가** (ANE는 Core ML 추론 전용, 4.167ms 예산에 디스패치 불가) | **STT·화자분리 영역**에서 별도 검토 |

- [ ] `content_width` 비례 레이아웃/경계 계산 탐색 (**미검증 가설**)
- [ ] CPU 측 `Int32`/`Float` 사용처 전수 조사, 중간 곱셈 오버플로·정밀도 손실 확인
      (`content_width` 실측 289,014 × 배율은 이미 큰 수)

**판정 기준:** 성능 개선치만으로 채택하지 않는다. **계약 1~16을 하나라도 깨면 탈락.**
실기기에서 측정. 시뮬레이터 수치는 판정 근거 불가.

> **실행 순서: 이 항목은 마지막이다.** 결함을 안고 구조안을 비교하면 잘못된 안을 채택한다.
> 그리고 덱스 프롬프트 1항(표시 증명 진실화)이 끝나기 전에는 어떤 안도
> "동기화 실패"로 나온다.

---

## 5. 음성인식 — 오너 지시

> **계측(`STTWindowAccuracyProbe`)은 랜딩 완료.** 커밋 `278bc2d8f`.
> Apple·Whisper 양쪽에 윈도우별 정확도 기록이 들어갔다.
> **청킹 도입은 전제 미충족으로 보류 중이다.**

**🔒 오너 확정: Apple 경로 청킹부터.**

### 차단 사유 — 장문 실음성 픽스처가 없다

- `ios/Reports/Fixtures/Performance/taption-perf-30m.mp4`(1805초): 120·600·1500초 지점
  **모두 mean −21.1 dB / max −18.0 dB로 동일** → 합성 단일 톤. SRT도 반복 문구라 정답 전사가 아님
- `taption-heydealer-first180s.mp4`: 같은 톤 픽스처의 이름만 다른 사본
- 543초·460초 첨부 mp4: **오디오 트랙 없음**

A/B 기준선을 만들 수 없어 수치가 없다. **짧은 합성 미디어로 장문 정확도를 판정하지 않는다.**

### 조사로 확정된 제어점 (재조사 불필요)

`iPhoneOS26.5.sdk` swiftinterface + Apple 공식 문서 기준.

| 제어점 | 가능? | 근거 |
|---|---|---|
| 분석기 재시작 단위 윈도우 | **가능** | `start(inputSequence:)`가 이전 시퀀스 분석을 중단. 단 **디코더 컨텍스트 리셋은 analyzer/transcriber 재생성 필요** |
| 오디오 피딩 분할 + 절대시간 유지 | **가능** | `AnalyzerInput(buffer:bufferStartTime:)` → `result.range`가 프로젝트 타임라인 위에 그대로 옴 |
| 히스테리시스 확정 경계 지정 | **가능** | `finalize(through:)`, `finalizeAndFinish(through:)`, `cancelAnalysis(before:)` |
| 결과 범위 후처리 병합 | 가능 | 현재 `finalizedChunks`가 하는 일 |
| **내부 장문 윈도우 길이 설정 / seam 조회** | **불가** | 해당 API 없음 |
| 동시 윈도우 병렬 | 제한 | *"can only analyze one input sequence at a time"* |
| `AnalyzerInputConverter`, `AssetInputSequenceProvider` | **26.5 SDK에 없음** | 버퍼 경로는 `AVAudioConverter`로 직접 변환 필요 — 실제 위험 요소 |

### ⚠️ 조사 중 확정된 사실 — `overlapMerge`는 윈도우 오버랩이 아니다

`WhisperRecognitionProgressivePlanner`의 세 경로(`progressiveWindows` /
`speechRangeWindows` / `rawSpeechRangeWindows`)가 전부 `start = end`로 **맞닿은 윈도우**를
만든다. `overlapMerge`가 하는 일은 VAD **speech range**를 1.25초 패딩·2.0초 갭 병합하는 것이다.

**즉 현재 두 엔진 모두 히스테리시스 구간이 없다.**
`overlap_sec`은 이전 윈도우 end 대비 **실측**하도록 짜여 있어 플래너가 바뀌면 자동으로 드러난다.

### ⚠️ 방향 주의 — 현재 기본값은 3분. 7~10분은 더 **성긴** 분할이다

| 원인 | 윈도우 늘리면 | 윈도우 줄이면 |
|---|---|---|
| 컨텍스트 누적 드리프트·환각 | **악화** | 개선 |
| 윈도우 경계 절단·중복 | 개선 | **악화** |
| 언어 핀 이탈 | 악화 | 개선 |

**원인에 따라 정반대다.** 윈도우 길이만 바꾸고 재측정하면 한 사이클을 통째로 낭비한다.

### 잔여 작업

- [ ] **오너가 정확도 저하를 관찰한 실제 긴 영상**으로 Apple 1회 + Whisper 1회 인식 실행.
      이것만으로 기준선이 로그에 남는다 (**차단 해제 조건**)
- [ ] `stt_window_accuracy_probe` 판독으로 원인 분류
      - `boundary_cue_count` 대비 `dropped`/`duplicate` 비율 ↑ → **경계 결함, 윈도우 늘려야 함**
      - `window_index`에 따른 `mean_confidence` 하강 → **드리프트, 줄이거나 리셋해야 함**
      - `(job_id, window_index)`별 **최대 `probe_revision`**을 취할 것 (R2 환각 필터가 사후 정정)
- [ ] 분류 결과에 따라 Apple 경로 청킹 도입, **A/B로 우위 증명. 나쁘면 도입하지 않는다**
- [ ] Whisper 전략 A/B (`wholeFile` / `window180Seconds` / `window600Seconds` / `adaptiveWindow`).
      오너가 원한 10분은 `window600Seconds`로 **코드 수정 없이 시험 가능**
- [ ] 7분(420초) 옵션은 위 결과를 보고 판단. 현재 열거형에 없음
- [ ] `mean_confidence`가 Apple에서 실제로 채워지는지 기기 확인.
      `confidence_attribute_requested` / `confidence_sample_count=0`으로 판별.
      미포함이면 프리셋에 속성 추가 여부는 **오너 판단** (인식 설정 변경)

**담당:** `taption-speech-ai` 영역. 타임라인과 파일 비중복 → **완전 병렬 가능.**

---


## 6. 로그 분석 — build 654 신규 세션 포함

### D-1. ★ 벡터 노드 500개가 임계점 (신규 발견)

build 654 로그 신규 세션의 `timeline_vector_surface_budget` **153건**을 가시 노드 수로 묶었다.

| 가시 노드 | n | `max_ms` p50 | `max_ms` max | `mean_ms` p50 | 실패 |
|---|---|---|---|---|---|
| 1 ~ 50 | 21 | **0.122** | 2.707 | 0.036 | 0 |
| 51 ~ 200 | 3 | 0.154 | 0.158 | 0.154 | 0 |
| 201 ~ 500 | 1 | **4.335** | 4.335 | 0.504 | 1 |
| **501 +** | **128** | **4.987** | **5.703** | **2.698** | **113** |

- 전건 `presentation_mode: persistent`
- `surface_role`: `subtitle_segment_vector_geometry` 142 / `clip_segment_vector_geometry` 11
- `visible_node_count` 범위 1 ~ 1093

**50개 이하 대비 500개 이상이 40배다.** `mean_ms`는 75배(0.036 → 2.698).

> **덱스 프롬프트 5항의 유보를 보완한다.**
> 덱스는 *"113/117은 30분 미디어와 12초 런치 오버라이드가 충돌해 1999행을 만든
> 깨진 fixture이므로 먼저 고치라"* 고 했고, **그 유보는 옳다.**
> 다만 **201~500 구간의 `4.335ms` 단 1건은 대표 프로젝트 490노드 샘플이며
> 깨진 fixture와 무관하다.** 그 한 점이 `0.122 → 4.335 → 5.703` 곡선 위에 정확히 올라간다.
>
> **즉 fixture를 고쳐도 노드 수 비례 관계는 남는다.**
> 덱스 작업 3항(벡터 스파이크 격리)의 근거가 오히려 강해진다.
> `mean_ms`(2.698)는 예산 안이고 `max_ms`(5.703)만 넘으므로 **스파이크이지 상시 비용이 아니다.**

### D-2. 줌 반응성 — 증상은 맞고, 원인은 반대

오너 관찰대로 **줌이 올라갈수록 느려진다.** 로그 95건 실측:

| 배율 | n | `coord_tx` max | `settle` p50 | `settle` max | 가시 노드 p50 | 실패 |
|---|---|---|---|---|---|---|
| < 10 | 16 | 4.110ms | 35.9ms | 80.9ms | **185.5** | 1 |
| 10 ~ 50 | 24 | 6.106ms | 69.3ms | 119.1ms | 21.0 | 2 |
| 50 ~ 100 | 25 | **11.419ms** | 62.2ms | 191.9ms | 11.0 | 6 |
| 100 + | 30 | 5.778ms | **81.9ms** | **332.3ms** | **7.0** | 4 |

**가시 노드는 줌이 올라갈수록 줄어든다 (185.5 → 7). 일이 적어지는데 더 느려진다.**

| 가시 노드 | n | `coord_tx` p50 | `coord_tx` max |
|---|---|---|---|
| 0 | 3 | 0.041ms | 0.043ms |
| 1 ~ 10 | 34 | 1.517ms | **11.419ms** |
| 11 ~ 30 | 35 | 1.162ms | 8.501ms |
| 31 + | 23 | 1.281ms | 4.110ms |

**노드가 적을수록 최대 오버헤드가 크다. 역상관이다.**

> **★ 병목은 두 개이고 서로 반대 구간에서 터진다.**
>
> | 비용 중심 | 노드 수와의 관계 | 지배 구간 | 최악 |
> |---|---|---|---|
> | **트랜잭션 오버헤드** | **반비례** | 고배율·소수 노드 | `11.419ms` |
> | **벡터 생성** (D-1) | **비례** | 저배율·다수 노드 | `5.703ms` |
>
> **양쪽 끝에서 예산이 터지고 중간에서만 통과한다.**
> 따라서 오너의 "벡터·메모리 어레이 최대 활용" 지시에는 **실제 타깃이 있다.**
> 다만 그 타깃은 *가시 집합 순회 최적화*가 아니라 **생성 자체의 제거·재사용**이다.

**참고:** 웨이브폼 경로는 이 문제가 없다. `decimation=1`, 가시 피크 292~1396에서
`encode_submit_ms` 0.045~0.185ms로 평탄하다. **배율에 무관하게 안정적이다.**

### D-3. 전 표면 동기화 계약 위반 3건

`timeline_pinch_gpu_transform_budget` 95건 중 3건이 `all_surface_sync_status="fail"`.

```
09:34:16  surface_frame_match=false  input_frame=16349  presented=1  visible_nodes=0
09:34:17  surface_frame_match=false  input_frame=16349  presented=1  visible_nodes=0
09:34:17  surface_frame_match=false  input_frame=16349  presented=1  visible_nodes=0
```

세 건 모두 초고배율(`start_scale` 237.05 → 117.56 → 74.05),
`geometry_visible_node_count=0`, `fixed_text_node_count=0`.

**손가락은 16349프레임인데 리테인드 표면은 1프레임을 그리고 가시 노드가 0개다.**
GPU 파형 비활성 세션이므로 **리테인드 벡터 표면 경로의 결함**이다.
**A-1(웨이브폼 양자화)의 초고배율 드리프트와 같은 구간에서 발현하므로 연관 조사할 것.**

### D-4. 계측 신뢰성 — 정정 포함

**확인된 이상**

| 증상 | 근거 |
|---|---|
| 자막 **0개** 인덱스 구축이 **270.9ms** | 실제 로그 간격은 17ms |
| 동일 타임스탬프에 서로 다른 소요 시간 | `09:34:02.810` → `1159.1ms` / `1019.9ms` |
| `approximate_build_elapsed_ms` 일관성 없음 | `8.3e-05` ~ `5.9` 오락가락 |

**★ 정정:** 앞서 *"`max_tick_gap_ms`가 리셋되지 않는 전역 러닝맥스"* 라고 적었으나,
**build 654 신규 세션 `5B0024A7`(923건)에서 458회 감소했다. 리셋된다. 그 가설은 틀렸다.**
`background_build_elapsed_ms`의 이상은 그대로 유효하다.

다만 신규 세션 `max_tick_gap_ms` p50 `1367.3ms` / max `10765.3ms`는 여전히 설명이 필요하고,
`late_tick` 비율은 `23972 / 9,390,614 = 0.26%`로 낮다. **장시간 백그라운드 구간일 가능성도
배제되지 않았다.**

**헬스 체크는 여전히 무용지물이다** — `timeline_render_clock_health` 신규 **995건 전부
`status="ok"`**, 그 안에 `max_tick_gap_ms=10765.3`(예상 8.333ms의 **1292배**)이 있다.

- [ ] `background_build_elapsed_ms` / `approximate_build_elapsed_ms` 시간 기준 검증·수정
- [ ] `timeline_render_clock_health`에 **갭 임계 게이트 추가**
- [ ] 전 계측 지표 시간 기준을 단일 `CACurrentMediaTime()` 델타로 통일
- [ ] 신규 로그 설계 시 **시작 시각 동봉**해 사후 검산 가능하게

**덱스가 build 654에 추가한 계측은 정상 동작 중이다** —
`nle_clip_trim_main_thread_stall`(`stall_count=0`, `busy_max=1.09ms`, `over_budget=0`),
`interaction_project_drag_performance_zoom`, `edit_mode_highlight_handoff`,
`beta_device_test_visual_snapshot`.

---

## 6-B. 외부 NLE 조사 결과 (2026-07-28, 29개 출처 · 25개 주장 적대적 검증)

9개 질문 중 **4개는 검증된 해법을 찾았고, 1개는 경고, 4개는 답이 없습니다.**
답이 없다는 것 자체가 판단 근거이므로 함께 기록합니다.

### ✅ R-1. 파형 소유권 — OpenTimelineIO 모델 (Apache-2.0, **코드까지 채택 가능**) [3-0]

`MediaReference`가 `target_url` + `available_range`를 소유하고, `Clip`은 그 위의
`source_range` 창만 가집니다. 구현 확인: `clip.h`의 멤버는 `_media_references`와
`_active_media_reference_key`뿐이고 **`source_range`는 `Item` 기반 클래스에 있습니다.**
즉 **트림은 `Item`의 `optional<TimeRange>`에 대한 쓰기 한 번**이고, 미디어 참조는 그대로입니다.

**우리 결함 8(트림 시 재추출)에 직접 대응합니다.** MLT/Kdenlive/Ardour(GPL/LGPL)와 달리
Apache-2.0이라 **개념뿐 아니라 코드도 유료 클로즈드소스 앱에 쓸 수 있습니다.**

채택 시 반드시 함께 가져갈 주의 4가지:
- OTIO는 `MediaReference`를 클립 간 중복 제거하지 않습니다 → **peaks 캐시 키는 객체 동일성이
  아니라 미디어 동일성(`target_url` / 콘텐츠 해시)** 이어야 합니다
- `available_range`는 옵셔널이고 *파일 0부터*가 아닐 수 있습니다(문서 예: "frames 10-100
  have been rendered") → **peaks는 `available_range.start_time`에 앵커**해야 합니다
- OTIO는 포함 관계를 강제하지 않습니다 → `source_range`가 밖을 가리킬 수 있으므로
  **범위 밖 조회를 처리**해야 합니다
- 타임 이펙트(`LinearTimeWarp`/`FreezeFrame`)는 선형 `source_range`→샘플 매핑을 깨는데
  **모델이 이에 침묵합니다**

**범위 정직성:** OTIO에는 파형/peaks 개념이 없고 디코드도 못 합니다. **데이터 모델 선례일 뿐
peaks 캐싱 구현이 아닙니다.**

### ✅ R-2. peaks 캐시 포맷 — BBC audiowaveform `.dat` [3-0]

고정 20바이트(v1) / 24바이트(v2) 리틀엔디언 헤더 + 평탄한 고정 stride min/max 배열.
`byte_offset(i)`가 순수 산술이라 **뷰포트 범위 `[i,j)`를 파싱 없이 정확한 오프셋에서
`pread`/`mmap` 할 수 있습니다.**

⚠️ **파일 하나당 줌 레벨 하나만 인코딩합니다.** 멀티레벨 mipmap 캐시는 **N개의 별도 blob**이어야
하고, peaks는 **더 성기게만 데시메이트 가능하고 재디코드 없이 더 촘촘하게는 못 만듭니다.**
→ 우리 메모리에 기록된 "30분≈172,800 peaks가 96k cap에 silently drop" 문제의 구조적 배경입니다.

### ✅ R-3. 초고배율 좌표계 — Ardour canvas [3-0]

**모델 좌표는 full double 정밀도의 광대한 캔버스 공간에 두고, 모든 좌표를 래스터라이저 호출
직전에 윈도우/뷰포트 공간으로 변환**합니다. 래스터라이저는 스크롤 캔버스 공간 좌표를 절대
받지 않습니다.

우리 `content_width` 289,014px · scale 100+ 문제(D-2)에 직접 적용됩니다.
단 Ardour의 **32767px 임계값은 Cairo 잔재라 Metal에는 이전되지 않습니다.**

### ✅ R-4. 다중 표면 동기화 — Chromium cc / RenderingNG (BSD-3-Clause) [3-0 / 2-1]

**소비 경로 밖에서 후보 스냅샷을 만든 뒤 원자적으로 뒤집어 모든 표면이 한 generation을 읽게
합니다.** cc의 pending/active/recycle 트리 파이프라인(commit → activation)과 RenderingNG의
Commit 단계가 그것입니다.

> ⚠️ **결정적 단서: 이것은 lock-free가 아닙니다. 블로킹 복사입니다.**
> 즉 "일관된 스냅샷 발행"에는 답이 되지만 **"lock-free 발행"에는 답이 아닙니다.**
> 계약 8 글로벌 함수 설계 시 lock-free를 전제하지 마십시오.

BSD-3-Clause라 **코드 차용도 가능**합니다.

### ✅ R-5. 스케일링·컬링 — cc `PictureLayerTiling` + Ardour bbox 컬링 [2-1 / 2-1]

**비용이 전체 콘텐츠 크기가 아니라 가시 영역을 따라가게 하는 검증된 기법**은
**뷰포트 기준 희소 공간 구조 + 계층적 bbox 컬링**입니다.
cc는 스케일별 타일링(뷰포트 유래 `live_tiles_rect` 안에서만 타일 materialize, priority band가
바깥으로 확장)을, Ardour는 damage 영역과 교차하는 자식으로만 내려가는 재귀 `render()`를 씁니다.
**여러 스케일의 타일링을 동시 유지하는 것이 실제 출하된 LOD 기법입니다.**

⚠️ **다만 두 프로젝트 모두 노드 풀링·GPU instancing을 보여주지 않습니다.**
우리 D-1(노드 500개 임계점, 생성 비용)의 **풀링/재사용 부분은 선례를 못 찾았습니다.**

### ⚠️ R-6. 프레임 정확성 — 레시피가 아니라 **경고** [2-1]

**업계 표준(OTIO)의 표현은 정확한 정수 유리수가 아닙니다.** `RationalTime`은 IEEE double
두 개(`_value`, `_rate`)를 들고, 레이트 간 변환은 double 곱하기-나누기 한 번입니다.
즉 **`30000/1001`이 정수쌍이 아니라 평가된 double `29.97002997...`로 실립니다.**

- value+rate double 모델 자체는 업계 채택된 것이 맞습니다
- 그러나 **정확성은 표현이 아니라 양자화 단계에서 복구**해야 합니다
- **OTIO 자체의 양자화 함수는 복사하지 마십시오**

→ 우리 계약 13·14와 `FrameClockSync`/`FrameTimeQuantizer` 설계에 그대로 적용됩니다.
`FrameTimeQuantizer.rate(for:)`가 29.97/59.94를 정수 유리수(`30000/1001`)로 해석하는
현재 구조는 **OTIO보다 나은 선택**입니다. 유지하십시오.

### ❌ R-7. UI 프레임워크 경계 비용 — **답 없음** [0-3 전건 기각]

CATransaction 11.4ms / SwiftUI 332ms를 설명하려던 **모든 주장이 3-0으로 기각**됐습니다.
retained-mode vs immediate-mode 타임라인 렌더링 비교도 검증된 출처가 없습니다.

> **판단:** 이 영역은 **우리 실측이 유일한 증거**입니다. 문헌이 C-5의 안 1 vs 안 2를
> 대신 결정해 주지 않습니다. **A/B 측정으로만 갈립니다.**

### ❌ R-8. GPU 텍스트 + 접근성 공존 — **답 없음**

글리프 아틀라스·SDF·Vello/Skia/Slug, 그리고 **단일 Metal 서피스와 AX 트리·텍스트 선택·
소프트키보드 편집 타깃을 공존시키는 방법**에 대해 검증을 통과한 주장이 **하나도 없습니다.**

> **판단: 이것은 C-5 안 2(전 표면 단일 Metal)의 위험도를 낮추는 게 아니라 높입니다.**
> 선례를 찾지 못했다는 것은 **우리가 처음 하는 일이 된다**는 뜻입니다.
> 안 2를 택한다면 AX 노출 계획을 **선례 없이 직접 설계**해야 합니다.

### ❌ R-9. 장문 STT — **답 없음**

Whisper 계열 청킹·오버랩 병합·VAD 분할·WhisperX/faster-whisper/whisper.cpp 장문 처리,
Apple SpeechAnalyzer 장문 처리 어느 것도 검증을 통과하지 못했습니다.

> **판단:** 5절의 "계측 먼저" 결정이 옳았음을 뒷받침합니다.
> 참고할 검증된 선례가 없으므로 **우리 `stt_window_accuracy_probe` 데이터가 유일한 근거**입니다.

### 조사 결과가 바꾸는 것

| 항목 | 변화 |
|---|---|
| 결함 8 (파형 양자화·재추출) | **OTIO 모델로 구조 확정 가능.** Apache-2.0, 코드 채택 가능 |
| D-2 (초고배율) | **Ardour 규칙 적용.** 모델=double, 래스터라이저 직전 뷰포트 변환 |
| 계약 8 (글로벌 동기화 함수) | **lock-free 전제 폐기.** Chromium도 블로킹 복사다 |
| C-5 안 2 (단일 Metal) | **위험도 상향.** AX 공존 선례 없음 |
| C-5 안 1 vs 안 2 판정 | **문헌 아닌 A/B 측정으로만 결정** |
| 계약 13·14 (양자화) | 현재 `FrameTimeQuantizer.rate` 정수 유리수 방식 **유지가 정답** |
| D-1 (노드 생성 풀링) | 선례 못 찾음. 자체 설계 필요 |

---

## 7. 합격 기준

계약 1~16을 계측 가능한 형태로 환산한 것이다. **전부 0. 하나라도 0이 아니면
성능 수치와 무관하게 실패.**

| 지표 | 계약 |
|---|---|
| `desync_rate` | 1~4 |
| `max_surface_frame_delta` | 1~4 |
| `playhead_center_violation_count` | 6 |
| `over_240hz_budget_count` | 9·10 |
| `ui_deform_count` | 11 |
| `post_release_align_delta_frames` | 12 |
| `waveform_length_delta_frames` | 13·14 |
| `global_playhead_delta` / `global_viewport_box_delta` | 15 |
| `editor_center_violation` | 16 |
| `static_rebuild_count_by_role` (`geometry` 사유) | C-2 |
| 1,000자막 벡터 예산 검사 전건 통과 | D-1 |

---

## 8. 실행 순서

```
[덱스 트랙 — KPD_DEBUG_PROMPT.md]
  1 표시 증명 진실화 → 2 Metal 계약 → 3 벡터 스파이크 → 4 0% 종료 지연 → 5 테스트 하네스

[이 문서 트랙 — 병렬 가능]
  B (UI 회귀 4건)      ← 파일 비중복, 언제든
  5 (음성인식)          ← 파일 비중복, 언제든
  A (계약 공백 5건)     ← 덱스 1항 완료 후 (표시 증명이 판정 근거)

[이 문서 트랙 — 단독 수행]
  C-1 (엔진 분리)       ← 다른 코드 작업이 없을 때. 파일 100+ 이동
  C-2·C-3·C-4          ← C-1 이후
  C-5 (구조안 평가)     ← 전부 완료 후. 마지막
```

**원칙 3가지**

1. **덱스 1항(표시 증명)이 끝나기 전에는 구조안을 비교하지 않는다.** 판정기가 새 레이어
   경로를 인식하지 못하면 어떤 안도 "동기화 실패"로 나온다.
2. **C-1(엔진 이동)은 다른 작업이 없을 때.** 버그 수정과 겹치면 병합이 지옥이 된다.
3. **C-5(구조안 평가)는 마지막.** 결함을 안고 비교하면 잘못된 안을 채택한다.

---

## 부록 — 저장소 위생

- [ ] **`AGENTS.md:195` 로그 검색 경로 수정.** 현재 `*.txt`로 끝나 실제 `.txt.gz`를 못 찾는다

  ```bash
  find "$HOME/Library/Mobile Documents" -path '*TaptionLogs/TaptionLogs-*.txt*' \
    -type f -print0 2>/dev/null | xargs -0 ls -t | head -1
  ```
  `.claude/agents/taption-verify.md:50`은 이미 올바르다.

- [ ] **`.claude/agents/taption-speech-ai.md` 정정.** *"FluidAudio가 오너 확정 화자분리 엔진"*
      이라고 적혀 있으나 **코드는 정반대다.** `Core/Release/Speech/SpeakerDiarization.swift:107–126`
      은 first-party 엔진이며 FluidAudio는 *"Evaluated alternative, **kept out on purpose**
      so the decision is not re-litigated silently"* 로 배제 이유(CC-BY 인앱 귀속 의무,
      pyannote 업스트림 click-through, 모델 다운로드)까지 기록되어 있다.
      **이 에이전트를 그대로 부르면 배제된 결정을 되돌리려 한다.**
- [ ] 같은 파일의 `rescue/all-phases` 브랜치 참조 — **브랜치 삭제됨** (SHA `8dde78cb3` 객체만 잔존)
- [ ] `.claude/agents/taption-nle-engine.md` — description의 `120Hz p95 8.333ms`가
      현재 1차 게이트(240Hz 작업 예산 `4.167ms`)를 반영하지 못한다
- [ ] `AGENTS.md:19` **`Sol-only workflow`("다른 에이전트 위임 금지")와 서브에이전트 3개
      존재가 충돌** — 오너 확정("독립 그룹만 병렬")에 맞춰 *"타임라인 코어는 단독 진행"* 으로
      완화 정리 필요
