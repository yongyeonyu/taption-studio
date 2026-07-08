# [KPD → Dex/오너] 자막영상 export 성능 — device 검증 런북 (PR #7)

- 기준: 브랜치 `claude/editor-bugs-timeline-perf-ifkqbf`, PR #7.
- 배경 로그: `TaptionLogs20260709074238`(01.00.71 = **fix 미포함 구빌드**, 빌드가 CIFilter 라벨
  컴파일 에러로 깨져 있었음). 로그의 자막 전용 export = 3840×368, **45,644 프레임**, 2회 모두 취소.
- KPD 환경(Linux, Xcode/iPad 없음)에서 코드 구현은 끝났고 **남은 단계 = device 검증뿐**. 아래 절차로 확정.

## 이번 브랜치의 export 변경 (검증 대상)

1. `dd9aac7` **fix #1** 자막전용 `SubtitleVideoExportRenderer` CVPixelBuffer 재사용
   (per-frame memset+full-frame blit → 콘텐츠 런당 1회). 출력 비트 동일 성격.
2. `dd9aac7` **fix #2** 번인 `BurnedSubtitleVideoExportRenderer` — CoreAnimationTool + per-cue
   CALayer 폭탄 제거 → `AVVideoComposition.videoComposition(with:applyingCIFiltersWithHandler:)`로
   프레임별 활성 cue 1개만 CISourceOver 합성.
3. `2fcbd57` **빌드 수정** — CIFilter factory 라벨 `withAsset:`→`with:` (이게 구빌드를 막고 있었음).
4. `c43510a` **VFR sparse-append** (자막전용) — 컷 경계에서만 append, 루프 후 마지막 프레임 1회
   강제 append로 총 길이 고정. 출력이 **가변 프레임레이트(VFR)** (오너 승인).

## 0. 빌드 게이트

```bash
cd ios && xcodebuild build -project taption.xcodeproj -scheme Taption \
  -destination 'generic/platform=iOS' -quiet
```
- 기대: 컴파일 성공(`with:` 라벨 수정 반영). 실패 시 그 에러 라인/메시지를 KPD로 회신 → 즉시 수정
  (컴파일러가 첫 에러에서 멈추므로 후속 에러 가능).

## 1. 자막 전용(subtitle-only) — VFR + fix #1

로그와 동일 프로젝트(긴 영상, 자막 다수)로 자막 전용 export 실행.

- **(a) 완료/속도**: 취소 없이 완료되는가. `subtitle_video_export_requested`→`_completed` 벽시계
  시간 측정. 구빌드(취소 전 110s 진행) 대비 대폭 단축 기대(수십 배).
- **(b) 총 길이 = 소스 길이(±1프레임)**: VFR 종료-프레임 고정이 맞는지 확정.
  ```bash
  ffprobe -v error -show_entries format=duration -of csv=p=0 OUTPUT.mp4   # 소스 duration과 비교
  ffprobe -v error -select_streams v -show_entries stream=nb_frames,avg_frame_rate,r_frame_rate -of default=nk=1 OUTPUT.mp4
  ```
  기대: duration ≈ 소스 duration(±1/fps). `r_frame_rate`가 CFR과 다를 수 있음(VFR 정상).
- **(c) 컷 타이밍**: 자막이 바뀌는 여러 시점(예: 첫 자막 in, 중간 전환 3~4곳, 마지막 자막 out)에서
  프레임을 뽑아 자막 내용/타이밍이 편집기와 일치하는지.
  ```bash
  ffmpeg -ss <t> -i OUTPUT.mp4 -frames:v 1 frame_<t>.png
  ```
- **(d) VFR 호환성**: QuickTime 재생 정상 + 이 자막영상을 실제 사용 대상(합성/번인/외부앱 import)에
  넣어 시간 정렬이 맞는지. **깨지면** → 롤백 대안(아래) 적용 검토.

## 2. 번인(video with subtitles) — fix #2 (device-visual, 위험도 높음)

video-with-subtitles export 실행. 특히 아래 육안 확인 필수(합성 파이프라인이 바뀌었음):

- **자막 세로 위치/크기**: 화면 하단 inset 위치·크기가 구빌드와 동일한가(오프셋/스케일 회귀 여부).
- **영상 방향**: **세로/회전 소스 클립**에서 영상이 올바른 방향으로 나오는가(CIFilter 파이프라인
  orientation 처리 확인 — 가장 큰 리스크).
- **색**: 자막/배경 색이 정상인가(색공간 변환 차이).
- **프레임 누락/깜빡임 없음**, 메모리: 긴 자막 트랙에서 구조상 ~GB 스파이크가 사라졌는지(Instruments).
- **속도**: 구빌드 대비 단축.

## 3. 판정 / 롤백

- 1·2 모두 통과 → PR #7 export 항목 device-proof 완료로 표기 가능(그 전엔 '구현 완료, 검증 대기' 유지).
- **자막전용 VFR 문제 시 롤백 대안**(ACTION_ITEMS 기록): CFR 유지 + overlay fps/해상도 하향.
  이 경우 KPD가 `renderSync`의 append 게이트를 CFR로 되돌리고 fps/해상도 파라미터 하향안 구현.
- **fix #2 방향/위치/색 회귀 시**: 리서치 확정 secondary 안(discrete-contents keyframe) 또는
  transform 보정 재작업 — KPD 대기.

## 참고

- 계획/근거: `docs/planning_queue/ACTION_ITEMS.md`의 `nle-project-compatibility-and-multiclip-editing`
  (NLE FCPXML 계획) 및 Owner Decision 섹션의 '자막영상 export 성능' 항목.
- ledger 가드레일: 시뮬레이터 무효(특히 fix #2 육안·orientation), connected-iPad 필수, device proof 전
  '완전 완료' 미표기.
