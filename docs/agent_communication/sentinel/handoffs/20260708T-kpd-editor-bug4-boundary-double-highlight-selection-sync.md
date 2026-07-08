# [KPD → Dex] 편집모드 6버그 배치 #4 — 경계 이중 하이라이트 → 오른쪽 선택 (device-free)

- branch: `claude/editor-bugs-timeline-perf-ifkqbf` (base `origin/main` = `07b527f2` / 01.00.69 build 126).
- 운영 모델: KPD 구현 + 순수 로직 테스트, build/focused-test/device proof + main land는 Dex/오너.
- 큐 근거: `editor-mode-bug-batch-20260708` #4 (kpd/editor-bug-batch-and-perf-queue 브랜치의 ACTION_ITEMS 항목).
  이 워크트리에는 해당 미랜딩 큐가 없어 대표님 프롬프트의 #4 스펙을 근거로 구현함.

## 증상 / 근본 원인

편집모드에서 `<<` / `>>` (경계 점프) 후, **active(오른쪽 세그먼트) + selected(왼쪽 세그먼트)가
동시에 하이라이트**되는 이중 하이라이트. 경계 규칙 자체는 이미 half-open `[start, end)`이고
(`FrameClockSegmentProjection.contains` = `frame >= lowerBound && frame < upperBound`),
경계 프레임 `f == right.lowerBound`의 active는 오른쪽이 맞음.

문제는 `<<` / `>>` 점프가 **editor selection을 active와 동일 세그먼트로 확정하지 않는다**는 것:
`activeSubtitleID`(렌더)와 `selectedSubtitleID`(렌더)가 서로 다른 index를 독립적으로 물어
인접 두 블록이 동시에 칠해짐. `jumpTo*Boundary` → `seek(...)`의 선택 sync는 재생 중
`shouldDeferPlaybackSelectionSync`로 **deferred**되거나 reuse-guard로 skip될 수 있어,
왼쪽 stale selection이 남는 경로가 존재.

## 수정 (3 파일, +175 / -0)

1. `ios/Taption/UX/Common/PlaybackSync/PlaybackSubtitleSync.swift`
   - 순수 결정 코어 `boundaryJumpSelectionID(in:currentFrame:)` 추가.
   - half-open 규칙으로 경계 프레임의 active(오른쪽) 세그먼트 id 반환, gap이면 `nil`
     (재생 선택 sync의 gap→nil 관례와 일치).
2. `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
   - `syncEditorSelectionAfterBoundaryJump()` 추가: seek 착지 프레임 기준으로
     **`displayedSubtitleFrameIndex`(gap 없는 렌더 index)** 의 active로 selection을
     **즉시**(deferred 아님) 확정. pending override/deferred sync를 clear해 왼쪽 잔상 제거.
   - `jumpToPreviousBoundary()` / `jumpToNextBoundary()`가 `seek` 직후 이 sync를 호출.
   - `displayedSubtitleFrameIndex`를 쓴 이유: 렌더 active(`activeSubtitleID(using:)`)가
     이 index로 해석되므로, past-end 클램프/gap 프레임에서 selection이 렌더 active와
     정확히 일치 → 이중 하이라이트 재발 방지. (gap 포함 index를 쓰면 past-last에서
     selection=nil vs 렌더 active=마지막 자막으로 어긋남.)

- 프레임 계산 로직( `<<`/`>>` targetFrame ), 재생 중 일반 boundary 크로싱의
  `playbackActiveSubtitleWinsOverSelectedRow` 동작은 **건드리지 않음**. 점프라는 discrete
  intent에만 selection을 확정.

## 검증 (KPD: 순수 로직 / Dex: build + focused test + device)

Linux 컨테이너라 Xcode toolchain 없음 → KPD는 정적 리뷰까지. Dex에서 아래 focused test:

- `PlaybackSubtitleSyncTests` (신규 4): 공유 경계 프레임에서 오른쪽 선택 회귀,
  선택 == paused 렌더 active 동치, gap/before-first deselect, gap-row deselect.
- `ContentViewModelTests+PlaybackSelection` (신규 3): `jumpToNextBoundary`/`jumpToPreviousBoundary`
  paused 선택 오른쪽 확정 + `selected == active`(단일 하이라이트), 그리고
  `syncEditorSelectionAfterBoundaryJump`가 왼쪽 stale selection + pending deferral clear.

```bash
cd ios && xcodebuild -project taption.xcodeproj -scheme Taption -destination 'generic/platform=iOS' build -quiet
cd ios && xcodebuild test -project taption.xcodeproj -scheme Taption \
  -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4)' \
  -only-testing:TaptionTests/PlaybackSubtitleSyncTests \
  -only-testing:TaptionTests/ContentViewModelTests -quiet
```

- device proof: 편집모드에서 자막 선택 후 `<<`/`>>` 눌러 이중 하이라이트 사라지고
  점프한 세그먼트만 단일 하이라이트되는지 오너 iPad로 확인.

## 인계

- 리뷰 → focused test green 확인 → device proof → main land는 Dex.
- 배치의 다음 device-free 항목은 #6(일반모드 0% 줌 perf profile), S1/A4(TimelinePresentationContext Equatable).
