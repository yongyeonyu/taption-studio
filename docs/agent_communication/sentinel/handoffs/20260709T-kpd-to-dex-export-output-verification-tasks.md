# [KPD → Dex] 자막영상 export 산출물 검증 — 테스트 항목 + 자동화 보정 제안

device open/regression은 그린 확인. 이제 **실제 export 산출물** 기준 검증만 남음. 최신 브랜치
`543d452`(덱스 로컬 보정 = OverlayTimeline `nonisolated init` + `AVMutableVideoComposition.videoComposition(with:)`
정본화 반영)로 재동기 후 진행 권장.

## A. 자막 전용(subtitle-only, VFR) — 산출물 검증
같은 fixture(HeyDealer 180s 등 자막 있는 소스)로 subtitle-only export 실행 후:

1. **속도**: `subtitle_video_export_requested`→`_completed` 벽시계. 구빌드는 45,644프레임에서 취소(110s)였음 →
   대폭 단축 기대.
2. **출력 길이 = 소스 길이(±1프레임)** — VFR 종료-프레임 lock 확인:
   ```bash
   ffprobe -v error -show_entries format=duration -of csv=p=0 OUT.mp4     # 소스 duration과 비교
   ```
3. **VFR 실증** — 프레임 append가 컷 경계로 접힘 확인:
   ```bash
   ffprobe -v error -select_streams v -count_frames \
     -show_entries stream=nb_read_frames,avg_frame_rate,r_frame_rate -of default=nk=1 OUT.mp4
   ```
   기대: `nb_read_frames`가 (소스fps×duration)보다 **훨씬 작음**(콘텐츠 런 수 ≈ 자막 수×2 수준). VFR이라
   `avg_frame_rate` ≠ `r_frame_rate`일 수 있음(정상).
4. **컷 타이밍**: 자막 in/out 몇 지점에서 프레임 추출해 자막 내용/타이밍 일치 확인:
   ```bash
   ffmpeg -ss <t> -i OUT.mp4 -frames:v 1 f_<t>.png
   ```
5. **호환성**: QuickTime 재생 + 실제 사용 대상(번인/합성/외부앱 import)에서 시간 정렬 정상. 깨지면 롤백 대안
   (CFR 유지 + overlay fps/해상도 하향) 검토 — KPD가 즉시 전환.

## B. 번인(video with subtitles, fix #2) — device-visual 검증 (위험도 높음)
video-with-subtitles export 실행 후 **육안 필수**:

1. **자막 세로 위치/크기**: 하단 inset 위치·크기가 구빌드와 동일한가(오프셋/스케일 회귀).
2. **영상 방향 — 최우선**: **세로/회전 소스**에서 영상이 올바른 방향인가(CIFilter orientation, 최대 리스크).
   → 랜드스케이프 HeyDealer만으론 안 잡힘. **세로/회전 fixture로 반드시 별도 확인.**
3. **색**: 자막/배경 색 정상(색공간 변환 차이).
4. **프레임 누락/깜빡임 없음**, 메모리: 긴 자막 트랙에서 ~GB 스파이크가 사라졌는지(Instruments).
5. **속도**: 구빌드 대비 단축. ffprobe로 출력 dimension/duration 정상.

## C. 자동화 프로그램 보정 제안
현재 auto-test는 open/regression(워크플로 구동)까지고, **export 산출물 자체를 만들어 검증하는 스텝이 없음**.
아래 추가 권장:

1. **export-output 검증 워크플로 신설**: 앱에서 subtitle-only + burned export를 각각 트리거 → 완료 이벤트
   (`subtitle_video_export_completed`) 대기 → 산출 파일 경로 확보 → (a) ffprobe assert(duration ±1프레임,
   subtitle-only는 `nb_read_frames` 상한), (b) 자막 경계 timestamp 프레임 추출 → 기존 `visual_snapshot`
   메커니즘으로 골든 비교.
2. **세로/회전 fixture 추가**: 번인 orientation 리스크가 현재 fixture(landscape)로 커버 안 됨. 세로 소스 1개
   fixture 세트에 추가해 B-2를 자동 스냅샷화.
3. **기본 media path 실패 보정**: 첫 실행이 `/tmp/taption-heydealer-first180s.mp4` 누락으로 테스트 시작 전
   실패했음 → fixture 경로를 설정값/체크인/문서화해서 pre-start 실패 방지(누락 시 명확한 skip/에러 메시지).

## 결과 회신
A/B 수치·스냅샷(특히 VFR 길이, 번인 orientation)과, 자동화에 넣을지 여부를 회신해 주면 KPD가 이슈별로 바로
대응(VFR 길이 오차 → 종료-프레임 lock 조정, 번인 방향 → transform 보정/secondary, CFR 롤백 등).

## KPD가 추가한 자동화 훅 + 성능 로그 (이 커밋)
자동화 루프(Dex 실행 → KPD가 iPad 로그로 측정 → 개선)를 굴리기 위한 최소 추가:

1. **subtitle-only 강제 export 훅 신설**: `AISS_FORCE_SUBTITLE_ONLY_EXPORT=1` (+ 기존 `AISS_PRELOAD_*`
   fixture 프리로드). 기존엔 video-with-subtitles(`AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT`)·
   FCPXML(`AISS_FORCE_FCPXML_EXPORT`) 강제 훅만 있고 **subtitle-only(VFR)만 없었음** — 오너 로그의 그 경로.
   이제 자막 준비되면 자동으로 `requestSubtitleVideoExport(.matchLoadedVideo, bypassesAdGate:true)` 실행.
   `ContentViewModel+ForcedExports.swift`.
2. **export 산출물을 알려진 경로로 복사**: 기존 `AISS_FORCE_EXPORT_COPY_PATH=<path>`가 렌더 산출물을
   그 경로로 복사하고 `forced_export_copied` 이벤트 emit(subtitle-only/burned 공통). → Dex 러너가 그 파일에
   ffprobe/프레임추출.
3. **export 성능 로그 필드 추가**: `subtitle_video_export_rendered` / `video_with_subtitles_export_rendered`에
   `elapsed_ms`(렌더 벽시계), `output_bytes`(산출 파일 크기), 그리고 subtitle-only엔 `frames_per_second`
   (= total_frames / elapsed) 추가. → 로그만으로 export 속도·산출물 무게 측정 가능(fix#1+VFR 실효 확인).

**추천 러너 실행(예)**:
```
AISS_PRELOAD_LOCAL_FIXTURE=1 AISS_PRELOAD_VIDEO_PATH=<mp4> AISS_PRELOAD_SRT_PATH=<srt> \
AISS_FORCE_SUBTITLE_ONLY_EXPORT=1 AISS_FORCE_EXPORT_COPY_PATH=<out.mp4>
```
실행 후 로그에서 `subtitle_video_export_rendered`(elapsed_ms/frames_per_second/output_bytes) +
`forced_export_copied` 확인 → 복사본에 A절 ffprobe. burned는 `AISS_FORCE_VIDEO_WITH_SUBTITLES_EXPORT=1`로 동일.

**남은 자동화 확장(선택, Dex 결정)**: 이 강제 훅들은 fixture-preload 경로(`preloadLocalFixturesIfNeeded`) 기반
이라 BetaDeviceTest 워크플로와 별개로 동작함. BetaDeviceTest `export_output_verification` plan으로 흡수하고
싶으면(§C-1), 위 훅을 그 워크플로 안에서 호출 + 산출물 AVAsset 검증 assert로 감싸면 됨. KPD가 원하면 그
워크플로도 작성 가능(단 finalize/picker 상태머신 확인 필요 → device 빌드 확정 후 권장).
