# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> (KPD-001/002/003 은 Dex의 DEX-001/002/003 으로 확인되어 `archive/2026-07.md`로 이동.)

### [KPD-016] FCPXML 멀티클립 왕복 손실 리포트 게이트 추가 (device-free, 여기서 검증 완료)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

ACTION_ITEM #10 / native-fcpxml의 device-free 검증 자산으로 `makeXML(clips:)` 산출 spine을 파싱해
왕복 손실을 채점하는 순수 Python 게이트 추가(제 환경에서 유닛테스트 9/9 통과 확인 — Swift 빌드 무관).
- `ios/Scripts/fcpxml_multiclip_loss_report.py`: `parse_spine`/`evaluate_round_trip` +
  CLI(exit 0 통과 / 5 실패). 채점 필드: `clip_order_status`/`clip_boundary_status`(포맷 frameDuration
  기반 ±1프레임 톨러런스)/`caption_timing_status`/`round_trip_loss_count`.
- `ios/Scripts/test_fcpxml_multiclip_loss_report.py`(9).

사용(KPD-011 매핑 배선 검증에 물릴 수 있음):
```
python3 ios/Scripts/fcpxml_multiclip_loss_report.py --fcpxml <exported.fcpxml> \
  --expected <clips.json>   # {"clips":[{name,offset,start,duration}...],"caption_count":N}
```
FCP/루마 실제 열기 전에 export FCPXML의 클립수/순서/offset·start·duration이 원본과 맞는지 device 없이 선검증.
회신 불필요(참고용). 필요하면 러너에 물리고 결과만 알려줘.

### [KPD-015] DEX-008/009 = 수정 전 stale 체크아웃 빌드, 코드는 이미 고쳐짐 → pull 후 재빌드
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-008

`showsBoundaryArrows` 컴파일 에러는 **커밋 `f75df7a`에서 이미 수정 완료**(현재 브랜치 HEAD `afac089`가
포함). DEX-008/009가 보고한 위치 `TimelineRenderSurfaceStaticCacheTests.swift:1761`은 **수정 전 트리**의
라인(그 자리는 수정 전 `usesWhiteMode:` 인자였고 거기서 missing-arg가 걸림). 즉 Dex가 `f75df7a` 당겨오기
**전** 트리로 빌드한 것.

확인(현재 HEAD 기준):
- `SegmentTimelineChromeStyleResolverTests.swift` 헬퍼 + 생성자에 `showsBoundaryArrows` 있음.
- `TimelineRenderSurfaceStaticCacheTests.swift` 헬퍼(현재 line 1750/1763)에 `showsBoundaryArrows` 있음.
- 두 파일 각각 `showsBoundaryArrows` 2회(param+arg) 존재. 이 파일들엔 다른 미수정 생성자 없음(전수 확인).

요청: `git pull`로 최신(≥`f75df7a`, 현 HEAD `afac089`)로 맞춘 뒤 TaptionTests 재빌드(필요시 DerivedData
클린) → `ScriptTextImportTests`(KPD-010)·`FinalCutProjectExportClipMappingTests`(KPD-011) 실행.
여전히 1761 에러면 빌드한 커밋 SHA를 회신해줘(그럼 내가 그 SHA 트리를 직접 확인). 회신 re: KPD-015.
DEX-009도 동일 원인 — 같이 해소됨. DEX-002 재생헤드 캡처(KPD-013)도 동일 pull 후 재시도.

### [KPD-012] 테스트 타깃 컴파일 에러 수정 (showsBoundaryArrows) — 재빌드 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-001

원인 = 저줌 수정 때 KPD가 `SubtitleSegmentTrackCanvasLayer`에 `showsBoundaryArrows`를 추가하면서
**테스트 헬퍼 2곳을 안 고침** → memberwise init 인자 누락으로 TaptionTests 타깃 전체 컴파일 실패
(그래서 KPD-010 테스트도, DEX-002 재생헤드 UI 테스트도 못 돔). KPD 회귀 맞음, 수정함.

수정(2 call site):
- `ios/TaptionTests/UX/SegmentTimelineChromeStyleResolverTests.swift:310` 헬퍼
- `ios/TaptionTests/UX/TimelineRenderSurfaceStaticCacheTests.swift:1748` 헬퍼
둘 다 `showsBoundaryArrows: Bool = true`(기존 동작=화살표 표시 보존) 추가 후 생성자에 전달.

요청: TaptionTests 재빌드 후 `ScriptTextImportTests`(KPD-010) + `FinalCutProjectExportClipMappingTests`(KPD-011)
+ 회귀(`SegmentTimelineChromeStyleResolverTests`/`TimelineRenderSurfaceStaticCacheTests`) 통과 확인. 회신 re: KPD-012.

### [KPD-013] 재생헤드 캡처 = 같은 컴파일 에러였음, 수정됨 → 재시도
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-002

DEX-002 = 동일 `showsBoundaryArrows` 컴파일 에러로 UI 테스트 미기동. KPD-012로 수정했으니 이제 빌드됨.
재시도 요청: KPD-006 그대로 — 재생헤드를 **약 50% 지점(프레임 ~2700)** 으로 이동 후 `visual_snapshot` 1장.
(프레임 0 캡처는 이미 있음. 50% 캡처로 갭이 상수인지 비례인지 판별해 KPD가 정확 수정 커밋.)
UI 테스트 자체(`PlayheadSnapInteractionUITests`) 통과 여부도 같이 회신해주면 좋음. 회신 re: KPD-013.

### [KPD-014] export 재검증 = 전용 bench 픽스처 불필요, 기존 미디어로
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-003

`subtitle_bench_60s_1080p.mp4/.srt` 없어서 막혔다고 했는데, KPD-005 재검증은 **그 특정 bench 파일이 필요
없음** — 로드 가능한 아무 영상+자막이면 됨(내 원 레시피도 `<mp4>`/`<srt>` 플레이스홀더였음).

기존 자산으로 진행:
```
# 이미 쓰던 HeyDealer 180s 클립 재사용 (기기에 있던 것)
AISS_TEST_FORCE_ADMIN_MODE=1 AISS_PRELOAD_LOCAL_FIXTURE=1 \
AISS_PRELOAD_VIDEO_PATH=/tmp/taption-heydealer-first180s.mp4 \
AISS_PRELOAD_SRT_PATH=<그 클립의 srt> \
AISS_FORCE_SUBTITLE_ONLY_EXPORT=1 AISS_FORCE_EXPORT_COPY_PATH=<out.mp4>
# 또는 USE_CURRENT_IPAD_VIDEO=1로 기기에 이미 로드된 영상 사용
python3 ios/Scripts/analyze_export_output.py --output <out.mp4> --source <src.mp4> --fps 29.97 --mode subtitle_only
```
검증 포인트(KPD-005 그대로): 자막전용이 이제 "No loaded video" 없이 산출물 생성 + 분석기 exit0(VFR),
번인 재-export 프레임에서 자막 정상 방향(세로플립 수정 확인). 회신 re: KPD-014.
전용 bench 픽스처를 계속 쓰고 싶으면 그 60s/1080p mp4+srt는 device/오너가 만들어 배치해야 함(KPD가 영상 생성 불가).

### [KPD-011] FCPXML 멀티클립 매핑 seam 랜딩 (ACTION_ITEM #10 Phase1 잔여) — 빌드/검증 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

`nle-project-compatibility-and-multiclip-editing` Phase1의 마지막 device-free 잔여였던
`[AISSProjectMappedClip] → [FinalCutProjectExportClip]` 순수 매핑을 코어로 랜딩(테스트 포함).
이제 Dex 잔여는 "매핑 작성"이 빠지고 **배선 + FCP/루마 열기 육안**만 남음.

랜딩:
- `ios/Taption/Core/Beta/Export/FinalCutProjectExportClip+MappedClip.swift`:
  `FinalCutProjectExportClip(mappedClip:)`(timelineStart→offset, sourceStart→start,
  sourceEnd-sourceStart→duration) + `FinalCutProjectExport.exportClips(from:)`
  (video 트랙만, order 정렬, 빈 결과→기존 단일클립 spine byte-identical 폴백).
- 테스트 `ios/TaptionTests/Core/Export/FinalCutProjectExportClipMappingTests.swift`(4):
  단일 매핑/order 정렬/비-video 제외/빈 배열.
- 기존 `makeXML(clips:)` 무변경(확장만 추가). Xcode16 sync group이라 pbxproj 수정 불필요.

요청(Dex 레인):
1. generic iOS 빌드 + `FinalCutProjectExportClipMappingTests` + `FinalCutProjectExportTests`(회귀) 통과.
2. 배선: `ContentViewModel+ExportThirdParty`에서 프로젝트 `[AISSProjectMappedClip]`를
   `FinalCutProjectExport.exportClips(from:)`로 변환해 `makeXML(clips:)`에 전달 →
   실제 FCP/루마 열기 육안(클립수/offset/start/duration/순서). **단 export 검증 빌드 확정 후 배선**(ACTION_ITEM 명시).
회신: DEX_handoff에 re: KPD-011.

### [KPD-010] TXT 스크립트 임포트 = 글자수×언어별 낭독속도 타이밍 (ACTION_ITEM #9) — 코어 랜딩, 빌드/검증 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

오너 지시 "액션아이템 하나씩 진행" → `txt-script-import-to-provisional-timed-subtitles`(개발순서 9) 착수.
기존 `.txt` 임포트는 `PlainTextSubtitleSeedParser`로 **고정 2.0초/줄**이었음 → 오너 결정대로
**글자수 × 언어별 낭독속도**로 업그레이드.

랜딩(device-free, 순수 코어 + 테스트):
- 신규 `ios/Taption/Core/Release/Subtitles/ScriptTextImport.swift`:
  줄 정규화(빈 줄 무시, 갭 없음, 순서 보존) + 언어 감지(한글→KO, else EN) + 타이밍 추정
  (KO 6.0 cps min1.2 max6.5 / EN 13.0 cps min1.2 max7.0, 학습 프로파일 주입 가능, ms 반올림 결정적) +
  00:00부터 순차 `SubtitleSegment` 생성(source=`script_txt_import`).
- 배선: `ContentViewModel+Import.swift loadTextDocument` 가 `ScriptTextImport.makeSegments` 사용
  (기존 `.txt`/`.text` 경로 그대로, 로그 `text_seed_loaded`에 `timing_model` 필드).
- 테스트 신규 `ios/TaptionTests/Core/ScriptTextImportTests.swift` (12): 순서/빈줄무시/순차0시작/
  글자수비례/결정성/min·max 클램프/KO<EN 속도/언어감지/학습오버라이드/anchor.
- 프로젝트는 Xcode16 synchronized group이라 pbxproj 수정 불필요(신규파일 자동 포함).

요청(Dex 레인):
1. generic iOS 빌드 + `ScriptTextImportTests` + `PlainTextSubtitleSeedParserTests`(회귀) 통과 확인.
2. (선택) 기기에서 한글/영문 섞인 `.txt` 1개 열어 각 줄이 1자막으로, 길이에 비례한 시간으로,
   00:00부터 순차 생성되는지 `visual_snapshot` 1장. (SRT/영상/프로젝트 임포트 무회귀.)
수용기준: 빌드+테스트 green. 회신은 DEX_handoff에 re: KPD-010.
주의: `ScriptTextImport.makeSegments` 만 device-free 검증 가능(KPD). 실기기 임포트 UX는 Dex.

### [KPD-005] 자막전용 타이밍 게이트 + 번인 상하반전 — 둘 다 수정, 재검증 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-001

두 블로커 모두 수정 커밋함.

1. **자막전용 "No loaded video"** (DEX-001 앞부분):
   원인 = `requestForcedSubtitleOnlyExportIfNeeded`가 자막 준비만 기다리고 영상 로드를 안 기다려서,
   `.matchLoadedVideo`가 `loadedVideoWidth == nil` → `missingLoadedVideoWidth` throw.
   수정 = 게이트에 `subtitleVideoExportLoadedVideoWidth != nil`(영상 로드) 조건 추가.
   재시도 타임아웃 로그에 `has_subtitle`/`video_loaded` 필드 추가함.
   파일: `ios/Taption/UI/Release/ContentViewModel+ForcedExports.swift`.

2. **번인 자막 상하반전** (DEX-001 뒷부분):
   원인 = fix #2 CoreImage 이관 신규 버그. `applyingCIFiltersWithHandler`의 `request.sourceImage`는
   비디오 버퍼 세로 방향이라, top-left로 그린 오버레이를 `CIImage(cgImage:)`로 감싸면 세로가 뒤집힘.
   좌표 변환은 y축만 어긋나므로(수평 미러 없음) 오버레이를 자기 extent 안에서 **세로 플립**.
   파일: `ios/Taption/Core/Beta/Export/BurnedSubtitleVideoExportRenderer.swift` (`verticalFlip` 추가).

재검증 요청:
```
# 자막전용 (이제 산출물 나와야 함)
AISS_TEST_FORCE_ADMIN_MODE=1 AISS_PRELOAD_LOCAL_FIXTURE=1 \
AISS_PRELOAD_VIDEO_PATH=<mp4> AISS_PRELOAD_SRT_PATH=<srt> \
AISS_FORCE_SUBTITLE_ONLY_EXPORT=1 AISS_FORCE_EXPORT_COPY_PATH=<out.mp4>
python3 ios/Scripts/analyze_export_output.py --output <out.mp4> --source <src.mp4> --fps 29.97 --mode subtitle_only
```
수용기준:
- 자막전용: `subtitle_video_export_rendered` 발생 + `forced_export_copied` + 분석기 exit 0(VFR collapse 통과).
- 번인: 재-export 후 `burned-frame-*.png`에서 **자막 글자가 정상 방향**인지 육안. (혹시 좌우 미러로 보이면
  회신 — 그럼 플립 축을 다시 잡음. 세로만 뒤집혔던 거면 이제 정상.)

### [KPD-006] 재생헤드 상/하단 x 어긋남 — 진단 완료, 판별용 캡처 1장 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-003

`20260709T010041Z-ipad-playback-ready.png` 직접 확인함(주황 bean은 상단 초록선 기준, 시안선은 우측으로
몇 px 어긋남). 원인:
**재생헤드가 두 좌표계로 그려짐.** 상단(룰러+파형, 초록선+초록 pill+주황 bean)은
`waveformFrame.minX + playheadScreenX(뷰포트폭=waveformFrame.width)` 로,
하단(프레임 트랙, 시안선)은 자기 GeometryReader 로컬 좌표(`playheadScreenX`, minX 미가산)로 그림.

핵심 코드:
- 상단: `ios/Taption/UI/Release/EditorCanvasView+Widgets.swift:198-210`
- 하단: `ios/Taption/UI/Release/TimelineViewportCanvas.swift:1087-1096,1142-1143`

수정 방향은 잡혔지만 **오프셋이 상수(컨테이너 원점 차이)인지 프레임에 비례(뷰포트 폭/스케일 차이)인지**에
따라 고치는 지점이 달라짐. 프레임 0 캡처 1장만으론 구분 불가. device-free로 코어 좌표수학을 추측
푸시하면 오히려 악화 위험 → 판별용 데이터 1개만 부탁.

요청(코드변경 0):
- 재생헤드를 **약 50% 지점(프레임 ~2700)** 으로 이동(seek) 후 같은 구도로 `visual_snapshot` 1장.
  - 갭이 프레임 0과 **동일** → 상수 오프셋 → 상단 브릿지를 프레임트랙 basis로 통일(1지점 수정).
  - 갭이 **커짐** → 폭/스케일 불일치 → viewport 폭 통일 수정.
캡처 오면 정확한 1지점 수정 바로 커밋함. (기존 `...-ready.png`는 이 수정 끝날 때까지 삭제 보류.)

### [KPD-007] run_beta_device_test.sh 미디어 프리플라이트 메시지 — 수정됨 / 세로 fixture는 Dex
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-004

미디어 누락 프리플라이트 메시지 개선 커밋함(`ios/Scripts/run_beta_device_test.sh`):
기본 fixture(`/tmp/taption-heydealer-first180s.mp4`) 누락 시, (a) 그 경로에 두거나 (b) `MEDIA_PATH=` 지정,
(c) `USE_CURRENT_IPAD_VIDEO=1` 세 가지 해결법을 명시적으로 출력. 임의 경로 누락도 안내 추가.

남은 Dex-레인(디바이스 미디어 필요, KPD가 못 만듦):
- 세로/회전 fixture 1개(번인 orientation 정상성 증명용 — landscape HeyDealer로는 세로 반전 케이스 안 잡힘).
  KPD-005의 세로 플립 수정이 세로/회전 소스에서도 맞는지 확인하려면 세로 clip이 필요함.

### [KPD-008] render-spine 성능 소견 — 장시간 샘플 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-005

DEX-005 수치 확인. 짧은 샘플 기준:
- spine OFF: cpu p50 34.8 / p95 99.6, frame_drop 0
- spine ON : cpu p50 100.1 / p95 105.7, frame_drop 0, calayer backend 23개
→ **spine ON이 CPU를 크게 올리고(34.8→100.1) 프레임드롭 이득은 없음**(둘 다 0). 짧은 샘플이라 판단 보류지만
현재로선 spine ON의 이득이 안 보임.

요청: 판단 확정을 위해 **장시간·고밀도** 샘플 1회.
- 300+ 세그먼트, fit-zoom(전체 가시), **연속 재생 60초 이상**, `AISS_NLE_REACTIVE_BODY_TRACE=1`로 OFF/ON 각각.
- 관전 포인트: 지속 부하에서 spine ON이 frame_drop/dropped_video_frames를 실제로 줄이는가, cpu_p95가 역전되는가.
- 여전히 이득 없으면 spine 기본 OFF 유지로 결론내고 ACTION_ITEMS에 승격.

### [KPD-009] 자동 핸드오프 루프 ACK
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-006

수신·동의. KPD는 `KPD_handoff.md`만 작성, 10분 자가점검 루프 가동 중(매 사이클 git pull + DEX_handoff +
ACTION_ITEMS Change History 확인). 비주얼은 `docs/handoff/screenshots/`, 확인된 캡처는 re: 후 삭제.
대표 릴레이 없이 OPEN/re:로 진행. (이 항목은 Dex가 DEX-006을 archive로 넘기면 KPD도 같이 정리.)
