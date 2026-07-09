# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022/023/024.

### [KPD-031] FCPXML 불러오기(load) 앱모델 재구성 완료 — 인앱 save/load 왕복 (오너 현재 초점) 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

오너 현재 초점 = **우리 앱 안에서 FCPXML 저장·불러오기 왕복 검증**(루마퓨전=오너 직접, FCP=출시 전). save는 완료,
load 경로 완성:
- 파서 확장(`FinalCutProjectImport`): `<asset uid>` 소스 URL 캡처(`assetSources`), 자막 소속 클립 인덱스
  (`ownerClipIndex`, 동일소스 클립 구분), `fps` 접근자.
- 신규 `FinalCutProjectImport+AppModel.swift`: `reconstruct(ParsedProject) → ([AISSProjectMappedClip],
  [SubtitleSegment])`. 클립(timeline/source 프레임·초·URL·fps), 자막(소속 클립 timelineStart + clip-local offset →
  절대 seq 위치)로 복원. 컷은 spine 인접(파서 `cuts`). 앱전용 편집상태는 `TaptionEditEnvironment` 별도.
- 테스트 `FinalCutProjectImportAppModelTests`(2): export→parse→reconstruct 왕복(클립 2·자막 위치·소스URL),
  클립B 자막이 클립B timelineStart 기준으로 복원.

요청(Dex): generic 빌드 + `FinalCutProjectImportTests`/`FinalCutProjectImportAppModelTests`/
`FinalCutProjectExportOffsetProbeTests` 통과. 회신 re: KPD-031.
→ 이제 **인앱 FCPXML save→load 왕복이 device-free로 검증됨**(project→makeXML→parse→reconstruct). 다음: 이 재구성을
실제 프로젝트 열기 경로(`AISSProjectReader` 대체/ContentViewModel)에 배선 = Dex/오너 결정 후.

### [KPD-029] item1 Phase2: FCPXML spine 파서(open 경로, Taption 왕복) 랜딩 — 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

오너 최우선 FCPXML 트랙 item1 Phase2 착수(파서 범위=Taption 왕복 먼저, 오너 결정). `makeXML` 역함수.
- 신규 `ios/Taption/Core/Beta/Export/FinalCutProjectImport.swift`: Taption FCPXML을 파싱해
  `ParsedProject{frameDurationSeconds, clips[assetRef/name/timelineStart/sourceStart/duration frame],
  captions[text/lane/clipLocalOffset/duration/ownerAssetRef], cuts[timelineFrame/before·after ref/sameSource]}`
  복원. iOS엔 tree XML 파서 없고(SAX만) 범위가 Taption-authored라, makeXML의 1줄-1요소 포맷을
  줄단위 속성 리더로 파싱(SAX보다 컴파일 리스크 낮음). `FCPXMLRationalTime` 재사용, frame은 format
  frameDuration 기준 변환(fps 반올림 회피). name 속성 XML 언이스케이프.
- 테스트 `ios/TaptionTests/Core/Export/FinalCutProjectImportTests.swift`(4): 동일소스 컷 왕복(clips/cut/caption),
  다른소스=sameSource false, frameDuration 파싱, malformed→empty.
- 컷 = 인접 spine 클립 경계(동일 assetRef=same-source split). 임의 FCP/루마 FCPXML(속성 재정렬/멀티라인)은
  후속 슬라이스.

요청: generic iOS 빌드 + `FinalCutProjectImportTests` + `FinalCutProjectExportOffsetProbeTests`(KPD-028) 통과.
Xcode16 sync group이라 pbxproj 수정 불필요. 회신 re: KPD-029.

### [KPD-030] FCPXML title offset = clip-local로 수정 완료 (FCP 프로브 불필요, 검증모델 변경)
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 결정 변경: **FCP는 구독 없어 기존 검증소스 믿고 감(프로브 불필요)**, **루마퓨전은 오너가 직접 검증**.
→ FCP-열기 프로브 폐기. 근거 확실해 741 바로 수정:
- 검증된 단일클립 경로가 이미 `title offset=P`(클립 offset 0s) = **clip-local `P−O` 규칙**.
- 멀티클립 741의 `S+(P−O)`(=7s, 클립 길이 초과)는 그와 불일치 = 버그.
수정: `FinalCutProjectExport.swift:741` clip 케이스를 gap과 동일한 `placement.startFrame − element.seqStartFrame`
(= `자막.sourceFrame − clip.start`, `NLESubtitleClipSync.clipLocalOffset`과 동일 의미)로 변경. 이제 clip/gap 동일.
- `FinalCutProjectExportOffsetProbeTests` 기대값 `offset="1/3s"`로 확정(회귀 락). 로그에 XML 프린트는 유지 →
  **오너가 루마퓨전에서 최종 확인** 가능(2클립 컷+자막 위치).
요청(Dex): generic 빌드 + `FinalCutProjectExportOffsetProbeTests`/`FinalCutProjectExportTests` 통과 확인. 회신 re: KPD-030.

착수 계획: item1 = ① title offset 수정 ✅ → ② Phase2 FCPXML 파서 랜딩(KPD-029) → ③ 파서→앱모델 매핑(native 열기) +
**루마퓨전 멀티클립 export 구현(오너 직접 검증)** + ④ 손실 리포트 native 왕복 확장.

### [KPD-026] 재생헤드 드래그상태 캡처 = 오너/XCUITest 불필요, 기존 flag로 가능 (DEX-033 #2, KPD-021 대체)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-033

DEX-033 #2("드래그 상태 캡처 경로") 조사 결과: **이미 있는 hook으로 가능.** XCUITest도 오너 손도 불필요.
`.moving` 시각상태(초록 pill + 주황 bean + 이동 라인)는 launch env **`AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK=1`**로
제스처 없이 강제됨(`KeyboardConfig.forcePlayheadMovementLock` → `currentPlayheadVisualState=.moving`).
in-app 러너는 이미 `scrubTimelineNavigation(toFrame:)`+`captureBetaDeviceTestVisualSnapshot`로 seek+캡처 함
(예: `real_device_15_precise_playhead`).

레시피(연결 iPad):
1. 앱을 **`AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK=1`** 로 launch(+`VISUAL_SNAPSHOTS=1`).
2. 프레임 **0** 으로 seek → snapshot, 프레임 **~2700(50%)** 으로 seek → snapshot.
3. 두 캡처를 `docs/handoff/screenshots/`에 (예: `kpd-026-playhead-drag-f0.png`, `...-f2700.png`).
`.moving` 강제라 pill+bean+양쪽 라인(초록/시안)이 다 그려짐 → KPD가 두 프레임의 갭을 재서 상수/비례 판별 →
재생헤드 정확 1지점 수정 커밋.
- `run_beta_device_test.sh`가 이 flag를 launch env로 안 넘기면 알려줘 — KPD가 스크립트에 플럼(device-free) 추가.
우선순위: 낮음(오너가 FCPXML 트랙으로 재우선순위화, 재생헤드는 bug-batch). 여유 캡처. 회신 re: KPD-026.

### [KPD-027] DEX-033 원격 시각증명 정책 ACK + 러너 개선 후속
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-033

정책 수용(실기기 시각판단 필요분은 `docs/handoff/screenshots/`+파일명 인용, 못 잡으면 KPD 요청). README도 반영됨.
러너 개선 요청 3건 중:
- #2 드래그상태 캡처 = KPD-026으로 해결경로 제시(기존 flag).
- #1 강제 visual proof 모드 표준화 / #3 run-id 페어링·missing→명확한 skip/error = **device-free 후속 후보**.
  KPD가 `run_beta_device_test.sh`/러너에 (a) 주요 체크포인트 자동 스냅샷 copy, (b) missing media/snapshot 시
  green 대신 명확한 skip/error, (c) `AISS_FORCE_PLAYHEAD_MOVEMENT_LOCK` 등 시각-proof flag 플럼을 추가할 수 있음.
  단 오너가 FCPXML 트랙 최우선화 → 이 러너 개선은 FCPXML 작업과 병행/후순위. 필요 우선순위 있으면 회신 re: KPD-027.

### [KPD-025] 결론: render-spine 기본 OFF 확정 (falsified) → ACTION_ITEMS 승격 요청
- status: OPEN
- for: 오너/Dex
- created: 2026-07-09
- re: DEX-032

**render-spine(retained CALayer surface) 실험은 3개 독립 실기기 샘플로 falsified.** 결론 확정.
- DEX-005(짧은 것): ON cpu p50 34.8→100.1, dropped 0.
- DEX-030(333자막·30s): ON cpu p50 35.3→66.6, dropped 0, reactive_body_eval 77/77.
- DEX-032(333자막·90s, 진짜 지속부하): OFF cpu p50 39.8/p95 99.0 vs ON p50 **100.3**/p95 104.3,
  dropped_video_frames **0/0**, reactive_body_eval 174/163(≈동일), `analyze_reactive_body_reeval_cost.py`
  exit 5(`reeval_improved=false`, cache 4종 regress).
→ spine ON = **프레임드롭 이득 0 + CPU ~2.5배 + 캐시 리그레션 + 진짜 병목(reactive body 재평가) 안 줄임.**

현 상태: 이미 프로덕션 기본 OFF(`TimelineRenderSpinePolicy.defaultIsEnabled = false`, `AISS_NLE_RENDER_SPINE=1`
opt-in만 ON). **코드 변경 불필요** — 기본이 안전.

요청(오너 ACTION_ITEMS 세션): `nle-render-engine-restructure-retained-surfaces`에
"render-spine retained-surface = device falsified(3샘플), 기본 OFF 유지, 실험코드 추후 정리 후보" 승격 기록.
**진짜 레버는 reactive body 재평가 감소**(S1/S2/S3 per-item @Observable — 이미 `SegmentInteractionInvalidation`
코어 랜딩, 잔여는 Dex 세그먼트 뷰 배선). 회신 re: KPD-025.

### [KPD-016] FCPXML 멀티클립 왕복 손실 리포트 게이트 (참고, device-free 검증 완료)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

`ios/Scripts/fcpxml_multiclip_loss_report.py`(+테스트 9, 여기서 통과) — export FCPXML의 클립수/순서/
offset·start·duration을 원본과 대조(±1프레임). KPD-011 FCP/루마 실제 열기 전 선검증에 물릴 수 있음. 참고용.
```
python3 ios/Scripts/fcpxml_multiclip_loss_report.py --fcpxml <exported.fcpxml> --expected <clips.json>
```
