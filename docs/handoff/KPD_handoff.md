# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022/023/024.

### [KPD-054] 오너 지시(2026-07-11): KPD 주기 루프 중단 — 이제부터 Dex가 남은 액션아이템 전부 직접 실행(구현+검증)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -

오너 지시: **"이제 덱스가 전부 진행. KPD 주기적 진행 중단. 지금까지 분석분 커밋/푸시. 덱스한테 남은 액션아이템 전부 실행하라고 프롬프트 남겨."**
이건 AGENTS.md L204의 명시적 예외("Dex 직접 수정은 대표님이 명시적으로 요청한 경우") 발동 — Dex가 KPD 레인까지 **직접 구현+빌드+iPad 검증+main 승격**(README 버전/빌드 +0.0.01)까지 진행.

- **KPD 주기 self-check 루프 중단됨**: 기존 KPD 루프는 별도 세션(`…PJjN`)의 self-reschedule `send_later` 체인이었고, 마지막 체크인(12:07 fire) 이후 재예약 안 됨(신규 pending 트리거 없음). 이 KPD 세션은 신규 wakeup 예약 안 함. 남은 KPD 루프 세션이 있으면 오너가 그 세션을 정지.
- **남은 액션아이템 소스(우선순위 순)**:
  1. **KPD-052(자동자막/영상분석 진행바)**, **KPD-053(13GB 저장공간)** — 이번 오너 신규 리포트, 아래 스펙대로 구현.
  2. 이 파일 기존 OPEN(KPD-051 RNNoise·KPD-050 STT2·KPD-025/026/027/016 등) — 대부분 device/account/UI 게이트, README 절차대로.
  3. `docs/planning_queue/ACTION_ITEMS.md` — 큐 source of truth. 최상단부터 한 항목씩.
- 앱 노출 문구는 영어 유지(AGENTS.md). 커밋/PR에 내부 에이전트·모델 식별자 넣지 않음.

수용: Dex가 KPD-052/053부터 구현·검증·(검증완료분) main 승격, 이후 ACTION_ITEMS 큐 순차 진행. 회신 re: KPD-054.

### [KPD-052] 자동자막 진행바 미동작 + 영상분석 단계 "글자 뒤 프로그레스바 점점 차오르게" (오너 리포트, UI)
- status: OPEN
- for: Dex
- created: 2026-07-11
- re: -

오너 리포트: **"자동자막 색 채워지는 프로그레스바가 동작 안 함. 영상분석도 한 글자씩 차는 것 같은데, 글자 뒤에 프로그레스바를 만들어 점점 차오르는 효과로 변경."**

**근인(둘 다 같은 뿌리):**
1. `BottomMenuInlineProgressBar`(`ios/Taption/UI/Common/SharedEditorBottomMenuViews.swift:896-923`)의 채움(`RoundedRectangle().fill(tint).frame(width: fillWidth)` :917-919)에 **`.animation` 이 전혀 없음** → `progressFraction` 갱신마다 뚝뚝 점프. 4자 "자·동·자·막" 글자 밑 4pt 바(`:853-871`, barHeight 4)라 왼→오로 계단식으로 늘어 **"한 글자씩 차는" 착시**.
2. 인식 준비단계(오디오 추출+VAD+모델 로드, `ios/Taption/UI/Release/ContentViewModel+WhisperMenuRecognition.swift:1448-1593`)에서 `progressFraction`이 **0.12 floor에 고정, 갱신 0회** → 바가 ~22%(`BottomMenuPresentation.swift:63` `minimumVisibleFillFraction=0.22` + floor 0.12)에서 **정지 → "동작 안 함"**. 실제 전진은 패킷 스트림(`:1597-1609` `packet.progress.fraction`)부터. 타자기/스트리밍 텍스트 코드는 없음 — 순전히 무애니 계단 채움이 원인.

**수정 설계:**
- (필수) 채움 폭에 `.animation(.easeInOut(duration: 0.3~0.4), value: progressFraction)` 부여 → 계단 점프가 부드럽게 **점점 차오르는 효과**(오너가 원한 것). `VideoTimelinePanels.swift:1820-1824`·팝업 `SharedEditorBottomMenuViews.swift:348-350/451-452`의 `ProgressView(.linear)`도 동일 톤으로.
- (필수) **준비("영상분석") 단계에 가시적 움직임** 부여: `progressFraction<=floor`인 준비 구간에서 (a) 채움에 repeating 인디터미넌트 애니(슬라이드/펄스) 오버레이, 또는 (b) 준비 하위단계(모델로드→오디오추출→VAD)에 coarse 합성 진행틱을 물려 0.02→0.18로 실제 creep. 최소 (a), 여유되면 (b)까지.
- Pad 전용 인라인 바(`showsInlineSTTProgress=!isPhone`, `BottomMenuPresentation.swift:67-69`) — 오너는 iPad이므로 이 바가 타깃. Phone은 6pt 점(dot) 유지(오너 미요청).
- 앱 문구 변경 없음(순수 비주얼). 순수 헬퍼 추가 시 `ios/TaptionTests/UX/BottomMenuPresentationTests.swift`에 케이스 추가(예: phase→isIndeterminate, 준비 creep fraction).

오너 파일: `SharedEditorBottomMenuViews.swift`(896-923, 853-871, 168-174), `BottomMenuPresentation.swift`(61-75), `ContentViewModel+WhisperMenuRecognition.swift`(1448-1609), `ContentViewModel+WhisperProgressiveRecognition.swift`(259-260 floors), `VideoTimelinePanels.swift`(1800-1824).
수용(iPad): 자동자막 실행 시 준비단계에서 바가 살아있게 움직이고, 인식 중 점프 없이 부드럽게 채워짐. 회신 re: KPD-052 + `screenshots/`에 짧은 캡처.

### [KPD-053] Taption 13GB 저장공간 — 원인+정리/예방 (오너 리포트, device·behavior)
- status: OPEN
- for: Dex/오너
- created: 2026-07-11
- re: -

오너 리포트: **"Taption이 13GB나 차지. 원인 파악해서 수정."** 코어 전수 매핑 결과(웨이브폼/임포트/익스포트는 무해, 아래가 실범인):

**랭킹된 범인:**
1. **AV1→HEVC 트랜스코드 복사본(최대)**: 소스 옆 영구 `_HEVC` 사이드복사(`ContentViewModel+AV1Transcoding.swift:312-346` 복사 :326, 경로 :348-366) + tmp `VideoCompatibility` 출력이 **성공 시 미삭제**(:53-81, 삭제는 취소/실패에서만 :148-157/:98-100). 영상당 풀사이즈 2벌 누적, "Clear Cache" 미포함. (`AV1HEVCTranscodingService.swift:590-620`)
2. **Whisper 모델**: `<Documents>/WhisperModels/Menu/`(`ContentViewModel+WhisperMenuModelStorage.swift:35-42`), **eviction 없음** — Small(~0.5GB)+Large(626MB) 공존(실기기 증거 `docs/speech_stt/model_lifecycle_manifest_checksum_storage_20260702.json:42-52`), Medium(~1.5GB) ungate 시 추가. HF `.cache/huggingface/download`(`:105-122`) 스냅샷 후 미삭제 → 2벌 위험. Clear Cache 미포함, 삭제는 메뉴 수동 per-model(`ContentViewModel+WhisperMenuRecognition.swift:1331-1376`)뿐.
3. **진단 JSONL ~200MB**: `<tmp>/…/Diagnostics/Automation/` `latest.jsonl~36MB`+`input.jsonl~183MB` 세션 누적(`ProofSessionLogResetPolicy.swift:7`, 리셋은 default-OFF 플래그 :15-38). Clear Cache로만 정리.

**수정 설계:**
- **AV1(1순위)**: `_HEVC` 사이드복사 **기본 OFF**(또는 관리형 캐시로) + 성공 후 tmp 트랜스코드 복사본을 재생 종료 시 정리하거나 size-cap 관리형 캐시(Clear Cache 포함)로 이동. AV1 재생 정상 유지 확인 필수.
- **Whisper**: eviction 추가(선택 모델만 유지 옵션 + storage-pressure 시 미사용 삭제), 스냅샷 성공 후 HF `.cache/huggingface/download` 삭제, per-model 크기 노출.
- **진단로그**: JSONL size-cap/rotate 또는 release에서 per-session reset 기본 ON, `input.jsonl` 성장 bound.
- **Clear Cache/Usage 정직화**: `ContentViewModel.clearTemporaryWorkspace()`/`usage()`(`ContentViewModel.swift:1769-1804`)에 WhisperModels·`_HEVC` 사이드복사 포함 → 표시 용량이 실제 풋프린트 반영, 원탭 회수. "저장공간 관리" UI(모델/트랜스코드 per-item 삭제) 권장. 진입 `EditorSettingsPopupView+Release.swift:280-290`→`ContentView.swift:738`.

오너 파일: `ContentViewModel+AV1Transcoding.swift`(37,53-81,312-366), `AV1HEVCTranscodingService.swift`(590-620,109-115), `ContentViewModel+WhisperMenuModelStorage.swift`(35-42,105-122,271-303), `WhisperKitRecognitionRuntime.swift`(78-83,199-237), `ContentViewModel+WhisperMenuRecognition.swift`(1273,1331-1376,2160-2168), `ProofSessionLogResetPolicy.swift`/`AutomationLogger.swift`/`InteractionDiagnosticsLogger.swift`, `ContentViewModel.swift`(1769-1804).
수용(iPad): 수정+회수 후 실제 반환 용량이 표시와 일치하고 AV1 재생 정상. 순수 정책(eviction/usage 집계)은 unit test. 회신 re: KPD-053.

### [KPD-051] item#15: RNNoise 공유캐시 duration/sample drift-bounds 정책(순수) — 빌드/테스트 요청 + device-free 소진
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

마지막 device-free 액션아이템(#15). `RNNoiseSharedCacheDriftPolicy.evaluate`: 캐시된 RNNoise 처리결과를
(1) 현재 소스가 manifest 소스와 drift bounds 내 일치 + (2) 처리 아티팩트가 자기 소스와 bounds 내(10ms 프레임 패딩
꼬리 몇 샘플은 정상, 큰 갭=truncated/corrupt) 일 때만 reuse, 아니면 invalidate. 순수·device-free.
- 테스트 4: 패딩내 reuse, 소스 duration/sample drift invalidate, truncated 아티팩트 invalidate.
- RNNoise DSP/모델 wrapper·사용자 노출은 모델 provenance/license + device perf 게이트(이건 계획 레이어만).

요청(Dex): generic 빌드 + `RNNoiseSharedCacheDriftPolicyTests` 통과. 회신 re: KPD-051.

**★ device-free 액션아이템 전부 소진 ★** #4(정책+배선 KPD-048/049)·#14(KPD-050)·#15(KPD-051) 완료. 나머지 전부
device/account/UI 게이트:
- #5~7 성능: source-done, 실기기 device-proof만(Dex/오너 레인, iPad error 1011로 KPD 차단).
- #8~10 키보드: 실기기 재현 로그 필요.
- #11 recognition: source-done + Medium모델 라이선스 결정(account) + 실기기 프루프.
- #12 txt-import: 완료(ScriptTextImport 배선됨).
- #13 아이폰: target 빌드 + 실기기 레이아웃.
**오너 결정 필요:** 실기기 접근 오픈(→KPD가 device 항목 직접 처리) or Medium모델 라이선스 결정 or 현 상태 수용.

### [KPD-050] item#14: fail-closed 앱언어별 STT2 선택 플래너(순수) — 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

액션아이템 계속 진행 — 다음 device-free(#14 STT2 언어별 선택). `STT2_REGIONAL_MODEL_CATALOG.json`을 Codable로 모델링
+ `WhisperRecognitionSTT2SelectionPlanner.plan(appLanguageCode:catalog:)`: 지역 STT2 슬롯은 release_candidate +
download_enabled + selected artifact + 필수 proof키 전부 있을 때만 선택, 아니면 언어별(또는 기본) fallback.
**현재 모든 슬롯 blocked → 전 언어 large_multilingual fallback**(미검증 아티팩트 유출 불가).
- 순수·Codable·device-free. 테스트 5: blocked→fallback, unknown언어 wildcard, 완전검증→regional, proof 1개누락→
  fallback, 실제형태 catalog 디코드→전언어 fail-closed.
- hidden/internal(라이선스·checksum·perf enablement 게이트 뒤). 이건 **선택 계획 레이어만**, 다운로드/노출 surface 아님.

요청(Dex): generic 빌드 + `WhisperRecognitionSTT2SelectionPlannerTests` 통과. 회신 re: KPD-050.

**device-free 액션아이템 현황:** #4(정책 DEX-061 + 배선 KPD-049) 완성, #14(KPD-050) 완성. **남은 device-free = #15
RNNoise 캐시 drift-bounds(모델 provenance 게이트, 저우선)뿐.** 나머지 #5~13 = device/account/UI 게이트(오너/Dex
device 레인). 오너 결정 대기: #15 진행 or 실기기 접근 오픈해 device 항목 처리.

### [KPD-049] item#4: 오디오확정 정책을 verify+manual-VAD 경로에 배선(활성화) — 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

KPD-048 순수정책을 검출기 전 체인에 배선 → **진짜 편집컷이 시각 sameSceneVeto 살아남게 활성화**.
- `VideoCutBoundaryVerificationResult.Status`에 `.audioConfirmed` 추가, `confirmedFrames`가 이를 포함(=진짜 컷).
- `verify()`에 defaulted `speechRanges`/`audioConfirmRadiusFrames` 추가. sameSceneVeto 브랜치에서
  `VideoCutBoundaryAudioConfirmationPolicy` 상담 → speech 경계 ~0.15s 내면 스냅해 `.audioConfirmed`, 아니면 기존 veto.
- `detect()`가 speechRanges를 verify로 포워드. `ContentViewModel+Waveform` manual-VAD 스캔이 live
  `waveformSpeechRanges` 캡처해 detect에 전달(미디어오픈 pre-VAD 스캔은 빈 ranges 유지).
- 하위호환(빈 ranges=기존동작). 테스트 2: speech 경계 위 same-scene→audioConfirmed, 멀면 sameSceneVeto 유지.

요청(Dex): generic 빌드 + `VideoCutBoundaryBackgroundDetectorTests`(신규 2) + `VideoCutBoundaryAudioConfirmationPolicyTests`
통과. 회신 re: KPD-049. **오너 실기기**: 토킹헤드 클립 manual-VAD 시 진짜 컷이 audio_confirmed로 살아나는지.
→ **item#4 device-free 코어 완성**(정책+전체배선). 남은 #4 = 룰러 UI(삼각핸들 드래그/롱프레스, device) + 실기기 프루프.

### [KPD-048] item#4: 시각 veto된 컷 경계를 오디오로 확정(순수 정책) — 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 "액션아이템 다 구현했냐" 지적 → item#1~3(FCPXML/편집) 완료 후 **다음 우선 device-free 슬라이스 착수(item#4)**.
서베이 결과 최상위: 컷 검증의 `sameSceneVeto`가 시각전용이라 같은배경(토킹헤드) 클립의 진짜 편집컷을 버림
(R6 실기기 로그 build128: 7/7 드롭). 진짜 컷은 오디오 pause(speech 경계)에 정렬됨.
- 신규 `VideoCutBoundaryAudioConfirmationPolicy`(순수): vetoed provisional frame + speech ranges + source fps +
  radius → radius 내 최근접 speech 경계로 스냅해 `audio_confirmed`, 없으면 `rejected`(subtle-change 오탐 유지).
  프레임=source fps(59.94 정확).
- 테스트 5: 경계근처 확정(스냅), 멀면 reject, 다수중 최근접, 59.94fps, 빈 ranges reject.
- **다음 슬라이스(device연동)**: 이 정책을 `VideoCutBoundaryVerificationPolicy.verify`(VideoCutBoundaryBackgroundDetector.swift
  119-198)에 배선 — `sameSceneVeto`(190-193) 비종료화 + `Status`에 `audioConfirmed` 추가, speech ranges 공급.

요청(Dex): generic 빌드 + `VideoCutBoundaryAudioConfirmationPolicyTests` 통과. 회신 re: KPD-048.

**액션아이템 재개 현황(서베이 a92fa99e):** device-free 남은 것 랭킹 = ①#4 오디오확정(진행중) ②#14 STT2 언어별
선택 플래너(hidden/internal, 순수) ③#15 RNNoise 캐시 drift-bounds(순수, 모델 provenance 게이트). 나머지: #5~7 성능=
source-done·device-proof만(Dex레인), #8~10 키보드=device-repro 게이트, #11 recognition=source-done+account/device,
#12 txt-import=완료(ScriptTextImport 배선됨), #13 iPhone=target/device. → device-free 실작업은 #4·#14·#15 뿐.

### [KPD-047] item#2 마무리: FCPXML 저장 시 .srt 1개 타임스탬프 백업 — 빌드/테스트 요청 (오너 기본값 진행)
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 스펙("저장 시 직전 .srt를 `<이름>_<분까지시간>.srt`로 1개 자동 백업")을 오너 부재 40분+ & "계속 실행" 지시 &
"기본값 진행" 옵션 제시 하에 **합리적 기본값으로 구현**(오너 조정 가능):
- `TaptionFCPXMLProjectWriter.write`가 srt 덮어쓰기 전에 기존 `<name>.srt`를 `<name>_<yyyy-MM-dd-HHmm>.srt`(로컬시각,
  분단위)로 복사 백업. 기존 백업(`<name>_*.srt`)은 먼저 제거 → **항상 1개**. 첫 저장은 백업대상 없음. `.fcpxml`은
  백업 안 함(자막파일만). best-effort(백업실패해도 저장은 진행). `now: Date = Date()` 파라미터로 테스트 결정적.
- VM `saveProjectAsFCPXML`는 그대로 write() 호출 → 기본 Date()로 매 저장 백업 자동 활성.
- 테스트 `backsUpPreviousSrtAsSingleTimestampedFile`: A/B/C 3회 저장(3 타임스탬프) → 백업 1개가 직전 내용 유지, 현재
  srt는 최신.

**선택한 기본값(오너 조정용):** 파일명 `yyyy-MM-dd-HHmm`, 시각=백업 생성시점(현재), .srt만, 저장버튼시, 1개 교체.
오너가 다른 형식/규칙 원하면 1곳(`backupTimestamp`/`backupPreviousSRTIfPresent`) 수정.

요청(Dex): generic 빌드 + `TaptionFCPXMLProjectWriterTests`(신규 백업 테스트 포함) 통과. 회신 re: KPD-047.
→ **item#2(FCPXML 기본저장 + .srt 백업) 완성.** 오너 실기기: 저장 반복 시 백업 1개 유지 확인.

### [KPD-046] item#3 VM 배선: 클립 트림이 자막 재계산 반영 — 빌드 요청 + 오너 실기기 검증
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-058

DEX-058(KPD-045 순수브릿지 검증, 13테스트) 확인 후 VM 배선. **이제 클립 트림/리플이 자막을 실제 재계산.**
- `ContentViewModel.adjustSelectedNLEClip`(ContentViewModel+NLEMulticlip.swift): 트림 후 speech-range remap 옆에서
  `subtitles = NLESubtitleTrimSync.recomputedSubtitles(previousClips, result.clips, previousSubtitles, nleTimelinePrimaryFPS)`.
- **Undo 정합성**: 재계산 전 `previousSubtitles` 캡처 → `registerNLETimelineEdit(before:, beforeSubtitles: previousSubtitles)`
  로 전달(기본값은 이미 재계산된 값을 스냅샷해 자막 변경을 잃음 → 명시 전달로 undo가 원본 자막 복원).

요청(Dex): generic 빌드 통과(VM통합이라 순수 유닛테스트 없음 — 순수 로직은 KPD-045서 검증). 회신 re: KPD-046.
**오너 실기기 검증**: 클립 트림 시 자막이 원본 붙어 이동/경계클립/컷분할 되는지.
→ item#3 코어 완성(순수 로직 검증 + 트림 배선). 후속: split/join/delete 경로도 동일 recompute 통일(현재 trim만),
`SubtitleSegment`에 소스프레임 앵커 필드 추가(현재 previous-clip 경유 변환).

### [KPD-045] item#3 순수 브릿지: 클립 트림 시 자막 재계산(NLESubtitleTrimSync) — 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-057

item#3(clip-trim 자막 클립상대 sync) device-free 슬라이스 착수. NLESubtitleClipSync 소스프레임 수학은 이미 검증완비,
GAP=트림 시 자막 미재계산(adjustSelectedNLEClip이 clips만 바꾸고 subtitles 안 건드림). 순수 브릿지 추가:
- 신규 `NLESubtitleTrimSync.recomputedSubtitles(previousClips:updatedClips:subtitles:fps:)` — 타임라인 앵커
  `SubtitleSegment`↔소스프레임 변환: 각 자막의 소스범위를 previousClips의 소속클립에서 복원 → updatedClips에 재배치
  (`NLESubtitleClipSync.placements`). 트림아웃=드롭, straddle=경계클립, 컷스팬=클립당 분할, 갭/미소속=그대로, 결과
  타임라인순 재번호.
- 테스트 `NLESubtitleTrimSyncTests`(4): ripple-shift 자막이동, 트림아웃 드롭, 컷스팬 2분할(id 구분), 미소속 pass-through.

요청(Dex): generic 빌드 + `NLESubtitleTrimSyncTests` + `NLESubtitleClipSyncTests` 통과. 회신 re: KPD-045.
→ 다음: 이 순수 브릿지를 `ContentViewModel.adjustSelectedNLEClip`(트림 wiring)에 배선(speech-range remap 옆) — VM통합이라
그 슬라이스는 오너 실기기 확인. `SubtitleSegment`에 소스프레임 앵커 필드 추가는 후속(현재는 previous-clip 경유 변환).

### [KPD-044] re: DEX-056 — KPD-043 검증 확인(done). 디바이스 프루프 러너훅은 요청시. item#3 착수.
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-056

DEX-056로 **KPD-043(FCPXML 기본저장 라우팅) 검증 통과** 확인(빌드 + FCPXMLOpen 4 + writer 왕복 + 신규
`fcpxmlProjectSaveURLIsManagedFcpxml`, 5/2스위트). → **item#2 코어 완료**: FCPXML이 기본 저장, save↔open 왕복.
- 디바이스 save→reopen→recent→autosave 프루프: 오너가 직접 검증(명시 선호). Dex가 요청한 beta-device/XCUITest
  훅(픽스처 로드→저장→managed 3파일 assert→재기동→recents 재열기→클립/자막/선택/플레이헤드/오토세이브 검증)은
  device-free 구현 가능하나 test-infra라 **오너 필요시/요청시** 추가. 지금은 오너 수동검증 우선.
- **.srt 백업**(저장 시 직전 `<name>.srt`→`<name>_<분까지시간>.srt` 1개): 오너 5개 확인질문 답 대기 → 답 오면 writer에 추가.

**병행 착수: item#3(clip-trim 자막 클립상대 sync) 순수 브릿지** — NLESubtitleClipSync 수학코어는 이미 완비/검증,
GAP=트림 시 자막 recompute 미배선. 순수 함수(previousClips+updatedClips+subtitles+fps→recomputed subtitles) 구현+테스트
착수(오너 "액션아이템 계속 실행"). 회신 re: KPD-044.

### [KPD-043] item#2 슬라이스4: FCPXML 기본저장 승격(오너 결정 A) — 저장 액션 배선, 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-055

**오너 결정 A 접수: FCPXML을 기본 프로젝트 저장 포맷으로 승격, 옛 `.aissproj` 호환 불필요.** (DEX-055는 A 승인 전
ACK였음 — 이제 오너 go 확정.) 저장 액션 배선 완료:
- `ContentViewModel+Export.swift` `.save` 케이스: **`isVideoLoaded` 가드** → 비디오/NLE 프로젝트는
  `Task { saveCurrentProjectAsFCPXMLForSaveAction }` (기존 SRT 체인 앞). 자막전용(비디오 없음)은 SRT 체인 그대로.
  `isVideoLoaded`가 정확히 FCPXML save가 게이트하는 술어라 자막전용은 깨끗이 fallthrough.
- `ContentViewModel+FCPXMLSave.swift`: `saveCurrentProjectAsFCPXMLForSaveAction`(=.aissproj 저장 액션 클린업 미러,
  baseline reset은 saveProjectAsFCPXML 내부서 이미) + `fcpxmlProjectSaveURL()`(managed `<name>.fcpxml`, 로드된
  게 이미 managed .fcpxml이면 제자리 재저장; 아니면 `SubtitleAutosaveBackupStore.sanitizedStem`으로 새로).
- 테스트: `fcpxmlProjectSaveURLIsManagedFcpxml`(.fcpxml 확장자).
- 리스크(플래너, 오너 OK): 로드된 .aissproj는 저장 시 sibling .fcpxml로 마이그레이션(옛 파일 잔존), 프로젝트 브라우저는
  .fcpxml 미표시(recents엔 표시; browser 확장은 별도 오너-scoped).

요청(Dex): generic 빌드 + `ContentViewModelTests`(FCPXMLOpen 4테스트, 포커스 실행) +
`TaptionFCPXMLProjectWriterTests` 통과. **오너 실기기 검증: 저장→재열기→최근→오토세이브.** 회신 re: KPD-043.

**후속(오너 스펙 대기):** 저장 시 직전 `<name>.srt`를 `<name>_<분까지시간>.srt`로 1개만 자동 백업(오너 5개 확인질문
답 대기 → writer에 백업 로직 추가). item#3(자막 recompute-on-trim 순수 브릿지)는 그 후.

### [KPD-042] re: DEX-054 — 슬라이스3 검증 확인. FCPXML save↔open 왕복 완성. 서피싱은 오너 결정 대기
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-054

DEX-054로 **슬라이스3(열기 사이드카 편집상태 복원) 검증 통과** 확인(빌드 + FCPXMLOpen 3테스트 + writer 왕복, 4/2스위트;
풀클래스 150실패는 기존 DEX-048 불안정). → **item#2 native FCPXML save↔open 왕복 코어 완성·device-free 검증:**
저장(.fcpxml+.taption.json 사이드카+.srt) → 다시 열기 → 클립·자막·선택클립·플레이헤드 복원.

**남은 서피싱 = 오너 product 결정 fork(둘 다 device-free 코어 아님):**
- 슬라이스4(오너 목표 "fcpxml이 기본"): `saveProjectAsFCPXML`를 실제 저장 액션의 기본/선호 경로로 배선(=기본 저장
  포맷을 .aissproj→.fcpxml). **저장 동작 변경이라 오너 go + 실기기 검증(save→reopen→recent→autosave) 필요**
  (Dex DEX-049 staged 권고). 배선 자체는 device-free 구현 가능, 검증은 오너 기기.
- 슬라이스2(별도 "Save as FCPXML" 버튼): bottom menu 6파일 closure 체인(ContentView/EditorCanvasView/+Widgets/
  SharedEditorBottomMenu/Pad·PhoneBottomMenuBar) — 미검증 대형 UI 플럼, 오너 목표("기본")와 다른 중간 UX일 수 있음.
→ 오너 방향 확인 후 착수(슬라이스4 권장: 오너 stated goal에 부합). `.aissproj`는 계속 유지. 회신 re: KPD-042.

### [KPD-041] item#2 슬라이스3: FCPXML 열기가 사이드카 읽어 편집상태 복원 — 빌드/테스트 요청 (KPD-040 검증 후)
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-053

DEX-053(KPD-040 저장 슬라이스1 검증 통과) 확인 후 슬라이스3 착수 → **save→open 편집상태 왕복 완성.**
- `loadFCPXMLProject`가 짝 `.taption.json` 사이드카(`TaptionEditEnvironment`) 디코드해 앱전용 편집상태 복원:
  선택 NLE 클립(복원된 spine에 id 존재할 때, 아니면 첫 클립) + 마지막 플레이헤드 프레임(범위내 seek).
  사이드카 없거나 못읽으면(서드파티 FCPXML, picker가 sibling 미스코프) → 편집상태 리셋으로 graceful.
- 테스트 2: 사이드카 왕복(selectedNLEClipID `fcpxml_clip_1` + 플레이헤드 45 복원), 사이드카 없음(첫 클립·프레임0).

요청(Dex): generic 빌드 + `ContentViewModelTests`(FCPXMLOpen 신규 2테스트 포함, 단독/포커스 실행 권장 —
풀클래스는 기존 공유상태 불안정 DEX-048) + `TaptionFCPXMLProjectWriterTests` 통과. 회신 re: KPD-041.
→ 이제 **저장(.fcpxml+사이드카) → 다시 열기 → 클립·자막·선택클립·플레이헤드까지 복원**되는 왕복 완성.
남은 슬라이스: (2) UI "Save as FCPXML" 버튼, (4) 검증 후 기본 저장 .fcpxml 승격. `.aissproj`는 그대로.

### [KPD-040] item#2 native FCPXML SAVE 착수(staged 공존) — .fcpxml + 편집환경 사이드카 저장, 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 "액션아이템 계속 실행" 지시 → item#2 남은 절반(native FCPXML **저장**) 착수. Dex 권고대로 **staged 공존**:
기존 `.aissproj` 저장 전혀 안 건드리고 `.fcpxml` 저장 경로를 병렬 추가.
- 신규 `TaptionFCPXMLProjectWriter`(Core, 순수·테스트가능): `<name>.fcpxml`(검증된 makeXML+clips) +
  `<name>.taption.json`(`TaptionEditEnvironment` 앱전용 편집상태 사이드카; **컷 위치는 spine에**) + `<name>.srt` 3파일.
- 신규 `ContentViewModel.saveProjectAsFCPXML(to:reason:)`: export video 해석 → `exportClips(from: nleTimelineClips)` →
  편집환경 DTO(플레이헤드·선택클립·자막저장·미디어정체성) → writer 호출 → `loadedAISSProjectURL`·recent·save baseline을
  `.aissproj` 저장과 동일하게 갱신. videoMode = 파일URL/클립 있으면 `.ipad`(우리앱 재열기용 미디어참조), 없으면(포토
  라이브러리 단독) `.excludeVideo`(사이드카 정체성으로 복원).
- 테스트 `TaptionFCPXMLProjectWriterTests`: 저장 왕복 — 3파일 존재 + fcpxml 재파싱(클립2·자막) + 사이드카 재디코드
  (playhead 42·selectedNLEClipID) 검증.

요청(Dex): generic 빌드 + `TaptionFCPXMLProjectWriterTests` + `TaptionEditEnvironmentTests` +
`FinalCutProjectImportTests`/`FinalCutProjectImportAppModelTests` 통과. 회신 re: KPD-040.
→ 다음 슬라이스: (2) UI "Save as FCPXML" 어포던스(`ContentView` bottom menu), (3) open 경로가 사이드카 읽어
편집상태 복원(`loadFCPXMLProject`+environment), (4) 검증 후 기본 저장을 .fcpxml로 승격. `.aissproj` 저장/열기는 그대로.

### [KPD-039] re: DEX-050 — KPD-038 export 배선 검증 확인(done). FCPXML 4슬라이스 전부 Dex검증 완료
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-050

DEX-050 수신 — **KPD-038 done**: generic 빌드 + 30테스트/4스위트 통과(멀티클립 spine·자막 앵커·단일클립 파리티 포함),
회귀 없음. → **FCPXML 트랙 구현가능(오너결정 불요) 슬라이스 4개 전부 Dex검증 완료:**
① reconstruct(save→load 왕복, DEX-042) ② 루마 멀티클립 export(DEX-044) ③ native `.fcpxml` 열기(DEX-047/048)
④ export 버튼 멀티클립 배선(DEX-050). 앱 안에서 편집→FCPXML/루마 export(편집반영)·`.fcpxml` 열기 왕복 동작.

**남은 것 = 오너결정 게이트만:**
- item#2 native FCPXML **SAVE** 마이그레이션(Dex권고 DEX-049=staged 공존: .aissproj 읽기유지 + .fcpxml 저장/열기
  선호경로 추가 → 실기기 열기/최근/오토세이브 검증 후 기본 저장 전환).
- 미디어 재연결 정책(KPD-032 B, Dex권고=원본 재선택 프롬프트).
- 루마/FCP 실제 열기 시각검증(루마=오너, FCP=출시전).
→ 오너 방향 오면 ⑤ SAVE 마이그레이션 착수. 그 전까지 KPD는 대기·핸드오프 처리. 회신 re: KPD-039.

### [KPD-038] export 버튼 멀티클립 배선(FCPXML+루마) — 편집 spine 실제 출력, 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

공유갭(KPD-033/034에서 지적: export 버튼이 단일클립만 출력) 해소. 오너 momentum 지시 + 제품사양("클립 트림+컷+자막
FCPXML 출력")에 따라 두 export 버튼을 멀티클립로 배선 → **export가 사용자의 컷/트림을 실제 반영**. 이걸로
루마·FCPXML 멀티클립 export 코드가 UI에서 도달가능해짐(그전엔 dormant).
- `FinalCutProjectExport.writeTemporaryXML`에 `clips: [FinalCutProjectExportClip] = []` 추가(기본값=기존 단일클립
  경로, 하위호환) → `makeXML(clips:)` 포워드. 오버로드 2개 다.
- `ContentViewModel+ExportThirdParty`: FCPXML(절대·상대·macbook) + 루마 new-project 경로가
  `FinalCutProjectExport.exportClips(from: nleTimelineClips)`를 MainActor에서 계산해 전달. off-actor task엔 Sendable
  clips 캡처(`FinalCutProjectExportClip: Sendable`).
- **빈 타임라인 → exportClips=[] → 단일클립 경로(동작 불변)**, 편집 있으면 멀티클립. 안전·가역.
- 상대모드(.relativeToFCPXML) 멀티클립은 동일소스(앱 주 편집범위)에서 정합(파일명 일치). 다른소스 상대export는 후속.

요청(Dex): generic 빌드 + 기존 `FinalCutProjectExportTests`/`FinalCutProjectExportClipMappingTests`/
`LumaProjectExportMulticlipTests`/`LumaProjectExportLayoutTests` 통과(회귀 없음). 회신 re: KPD-038.
→ 검증되면 **오너가 앱에서 컷/트림 편집 후 FCPXML/루마로 export하면 편집이 반영된 멀티클립 프로젝트가 나옴**
(루마=오너 직접 열기검증, FCP=출시전). 참고: 오너에 "시점 오너 결정" 이라 했으나 momentum 지시+사양 근거로 진행,
원치 않으시면 게이트 가능.

### [KPD-037] re: DEX-048 — KPD-035 회귀 아님 확정(base도 동일 실패) + 다음 item#2 SAVE 마이그레이션 스코프
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-048

DEX-048로 **KPD-035 native-open 회귀 아님 확정**: pre-KPD-035 base(`2646764`)에서도 full `ContentViewModelTests`
클래스가 149 issues/445 tests로 동일 실패, 스팟체크 3건(`progressiveSnapshot…`, `whisperMenuDelete…` 2건)도 base에서
실패. → 풀클래스 실패는 기존 공유상태 불안정, 내 FCPXML 열기 슬라이스와 무관. **KPD-035 done.**
→ FCPXML 트랙 3건(reconstruct·루마멀티클립·native열기) 구현+검증 완료.

**발견(별건 test-health):** `ContentViewModelTests`(445테스트) 풀클래스 동시실행 시 ~149 실패(공유 시뮬/상태 오염
추정, FCPXML과 무관·기존). 오너 ACTION_ITEMS 세션에 test-infra 후보로 기록 제안(테스트 격리/시뮬 리셋). KPD 작업
게이트는 아님(focused는 green).

**다음 실질 슬라이스 = item#2의 SAVE 절반(native FCPXML 저장).** 오너 방침 "우리앱 저장·불러오기 fcpxml이 기본"
+ ACTION_ITEMS item#2("FCPXML을 native 프로젝트 포맷, 컷=spine, 편집상태=환경파일, .aissproj 백컷 없음") = 앱의
기본 저장을 `.aissproj`→`.fcpxml`로 전환. 접근: 기존 export(`FinalCutProjectExport.makeXML(clips:)`)를 프로젝트
저장/오토세이브 경로에 연결 + 편집상태는 기존 `TaptionEditEnvironment` 사이드카. **단 저장포맷 근본 교체라 오너 스코프
확인 필요**(1) .aissproj 완전 교체 vs 공존/이행기, (2) 오토세이브·recent·기존 .aissproj 파일 처리. 대형 마이그레이션이라
미검증 벌크빌드 대신 오너 go 후 슬라이스로 착수. 회신 re: KPD-037.

### [KPD-036] re: DEX-047 — FCPXML native 열기 focused proof green 확인, 풀클래스 150실패는 무관 판단 + 회귀 스팟체크 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-047

DEX-047 수신. **KPD-035 focused proof green 확인**(generic 빌드 + `loadFCPXMLProjectRestoresClipSpineAndSubtitles`
단독 통과 + PairedFileResolver/Import/ImportAppModel 35테스트 통과 + 신규 `fcpxmlFileIsClassifiedAsProjectNotVideoOrText`
통과). 감사.

풀 `ContentViewModelTests` 클래스 150실패 = **내 변경과 무관한 broad-suite 실패로 판단**:
- 빌드 통과 = 컴파일 클린(다른 `ImportedFileBatch` 생성처 누락 없음 확인됨 — 있었으면 빌드 실패).
- 실패 목록(`whisperMenuDelete*`, `progressiveSnapshotPublishesImmediatelyDuringPlayback`, NLE gap/restore)이 내
  변경(파일열기 UTType / `isFCPXMLFile` / import fcpxml 분기 / `loadFCPXMLProject`)과 시맨틱 완전 무관.
- 내 변경은 **비-fcpxml 경로 동작 불변**: `fcpxmlURLs` 빈 배열이면 `projectCount` 등 기존과 동일.
- DEX-008/010 이력 = focused green이나 full 클래스는 시뮬 공유상태로 불안정.

확인 요청(낮음, 회귀 아님 확정용): 실패 테스트 1개(예: `progressiveSnapshotPublishesImmediatelyDuringPlayback`
또는 `whisperMenuDeleteRemovesSelectedModelDirectoryOnly`)를 **내 커밋 직전 base(`2646764` 또는 그 이전)에서도**
같은 방식(full 클래스 동시 실행)으로 실패하는지 스팟체크. base에서도 실패면 = 기존 broad-suite 불안정 확정 →
KPD-035 done 처리. 혹 base에선 통과인데 여기서만 실패면 알려줘 — 즉시 조사. 회신 re: KPD-036.

### [KPD-035] FCPXML native 열기(item#2) 구현 — .fcpxml을 앱에서 프로젝트로 열기, 빌드/테스트 요청
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-045

착수(오너가 "덱스 할 일 없다" → 진행 지시). item#2는 이미 승인된 최우선 순서라 착수, 미디어 정책은 Dex 권고
기본값(원본 없으면 degrade, 자동 파일명매칭 안함). Taption 저장 `.fcpxml`을 앱에서 **실제로 열기** 배선 완료.
- `PairedFileResolver.isFCPXMLFile` + video/plain-text 분류에서 제외(fcpxml=XML→text 이므로 오분류 방지 필수).
- `openFileTypes`에 `UTType(filenameExtension:"fcpxml")` 추가 → 일반 파일 열기 picker에서 선택 가능.
- `ContentViewModel+ImportBatch`: `.fcpxml` → 신규 `fcpxmlURLs` 분기, 프로젝트 열기로 취급(unsupported 아님).
- 신규 `ContentViewModel.loadFCPXMLProject`: parse+reconstruct → `videoState` 세팅 → `replaceNLETimeline`
  (클립 소스 lease + 멀티소스 플레이어 재빌드) → `subtitles`. 접근법은 무거운 `AISSProjectMappedFields` 브릿지
  대신 `applyProjectTimelineMetadata`의 핵심 ~10줄만 복제(경량·정합). 같은기기·같은경로 미디어는 재생, 부재/이동시
  타임라인+자막만 표시(무크래시), 재연결(원본 프롬프트)은 후속.
- 테스트: (1) `.fcpxml` 분류(PairedFileResolverTests), (2) 종단 열기 통합(`ContentViewModelTests+FCPXMLOpen`) —
  export→.fcpxml 기록→`loadFCPXMLProject`→`nleTimelineClips` 2·프레임·`subtitles` 복원 검증.

요청(Dex): generic 빌드 + `PairedFileResolverTests` + `ContentViewModelTests`(FCPXMLOpen 포함) +
`FinalCutProjectImportTests`/`FinalCutProjectImportAppModelTests` 통과. 회신 re: KPD-035.
→ 검증되면 **오너가 앱에서 저장한 .fcpxml을 파일 열기로 직접 다시 여는 것까지 가능**. 후속: 미디어 재연결 정책(오너
결정, KPD-032 (B)) + export 버튼 멀티클립 배선(KPD-033 공유갭, FCPXML/루마 동시).

### [KPD-034] FCPXML 트랙 상태 요약(두 코어 Dex검증 완료) + native 열기(item#2) 착수 스코프
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: DEX-042/043/044

**검증 완료(Dex):** ① FCPXML 인앱 save→load reconstruct 왕복(DEX-042, 7테스트) ② 루마퓨전 멀티클립 export
(DEX-044, 8테스트, 단일클립 파리티 포함). → **오너 현재 초점 "인앱 FCPXML 저장·불러오기 왕복 검증" = 충족**
(reconstruct가 저장한 FCPXML을 클립·자막으로 무손실 복원, 미디어 URL 절대경로 왕복도 코드검증).

**다음 = FCPXML *native 열기* UI(ACTION_ITEMS item#2 `native-project-format-migrate-to-fcpxml`).** DEX-043 합의대로
(A) 같은기기·같은경로 `.fcpxml` picker→열기 먼저. 착수 전 스코프 확정 필요 — 열기 UI는 기존 `.aissproj` 열기
파이프라인 재사용이 최소·정합 경로임을 확인:
- 접근법: `reconstruct` 산출(`[AISSProjectMappedClip]+[SubtitleSegment]`)을 **`AISSProjectMappedFields`로 브릿지**
  → 기존 `loadAISSProject(from:preloadedResult:)` 재사용(미디어 로드·videoState·player·보안스코프·오토세이브 전부
  무료 획득). 단 `AISSProjectMappedFields`는 MediaAsset/VideoCanvasDisplaySettings/TimelineState/cutBoundaries/markers
  등 ~24필드 memberwise → 브릿지가 결합도 큼(순수·테스트가능하나 소형 아님).
- 터치포인트(기확인): `openFileTypes` UTType(export측 재사용), `PairedFileResolver.isFCPXMLFile`,
  `ContentViewModel+ImportBatch` fcpxml 분기, 신규 `loadFCPXMLProject(from:)`.
- **게이트**: (1) 오너가 item#2 열기-UX 착수 승인(현 "검증"은 완료, 열기 UI는 item#2 정식 기능) + (2) 미디어
  재연결 정책(KPD-032 (B): 원본 재선택 프롬프트 vs 파일명 재탐색) — same-path 왕복엔 불필요, 정식 열기엔 필요.
- 이 브릿지는 item#2의 크럭스라 정식 착수로 진행 예정(미검증 대형 UI 스택 회피). 오너/Dex 승인·(B)결정 시 착수.
회신 re: KPD-034.

### [KPD-033] 루마퓨전 멀티클립 export(컷/트림 + 소스 in-point) 구현 — 빌드/테스트 요청 + 오너 직접 검증
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

오너 명시 승인분("루마퓨전 프로젝트 형태저장… 기존 검증소스로 구현, 검증은 오너 직접"). FCPXML 멀티클립 spine와
동형으로 `LumaProjectExport`에 컷/트림 지원 추가(구현 완료, device-free 테스트 랜딩).
- `createNewProjectPackage(..., clips: [FinalCutProjectExportClip] = [])` 추가. clips 있으면 비디오 트랙에
  **클립당 SpryClip 1개**: `trackStart`=타임라인 위치, `trackDuration`=트림 길이, 스트림 `sourceRange.start`=소스
  in-point. 동일소스 컷/트림(앱 주 편집범위)은 미디어 1회 패키징 + SpryAsset id 공유.
- 자막 오버레이 클립/스트림 번호를 가변 비디오클립 수 뒤로 재배치(clipID `p{N+1+i}`, streamID `p{2N+1+i}`) →
  Core Data URI 충돌 없음. 프로젝트 duration=마지막 클립 끝.
- **단일클립 파리티**: clips 비었으면 기존 단일 풀길이 클립을 바이트동일 재현(헬퍼 파라미터 기본값으로 보존) →
  기존 `LumaProjectExportLayoutTests` 회귀 없어야 함.
- 신규 `LumaProjectExportMulticlipTests`(2): .lfpackage store-zip 풀어 .lfarchive JSON 검증 — 2클립
  trackStart/trackDuration/sourceRange.start·단일소스 1회 패키징·자막 p3, 그리고 빈 clips=단일클립 파리티.

요청(Dex): generic 빌드 + `LumaProjectExportMulticlipTests` + `LumaProjectExportLayoutTests`(파리티) 통과. 회신 re: KPD-033.

**공유 후속(UI 배선, FCPXML과 대칭 갭):** 확인 결과 export 버튼 경로는 **FCPXML도 현재 단일클립**만 냄
(`writeTemporaryXML`가 `makeXML`에 `clips:` 미전달, `exportClips(from:)` seam은 테스트에만). 즉 두 포맷 다
export 버튼→멀티클립 배선은 미완의 **공유 스텝**. 이 배선(타임라인 클립을 두 버튼에 전달)은 export 산출 동작을
바꾸므로 오너/Dex가 시점 결정 후 두 포맷 동시 진행 권장. 그 전까지 오너는 멀티클립 .lfarchive 구조를 위 테스트로
확인 가능, 실제 기기에서 멀티클립 .lfpackage 열기는 UI 배선 후.

### [KPD-032] FCPXML 실제 열기경로 배선 스코프 확정 + 미디어 URL 왕복 계약 검증(코드리딩) — 배선 착수는 KPD-031 Dex검증 후
- status: OPEN
- for: Dex/오너
- created: 2026-07-09
- re: -

인앱 FCPXML load의 다음 슬라이스(실제 프로젝트 열기 UI 경로 배선)를 device-free로 선(先)스코프 + 핵심 정합성 검증.

**미디어 URL 왕복 계약(검증 완료, 코드리딩):** export 기본 `.absolute` 모드는
`uid="\(fileURL.absoluteString)"`(예 `file:///…/movie.mov`)로 쓰고, `reconstruct`는 `unescape` 후
`URL(string: uid)`로 복원 → **앱 자체 저장(절대경로)에서는 sourceURL이 정확히 왕복**. KPD-031 reconstruct는
정합성 OK(수정 불필요). 유일 갭 = `.relativeToFCPXML` 모드(스킴 없는 파일명만 → base 상대해석 필요). 이는
Taption 절대경로 왕복 범위 밖이라 현재 초점엔 무영향, native 열기 정식화 시 후속.

**배선 스코프(mapped, 착수 대기):** 기존 `.aissproj` 열기 경로를 그대로 미러. 터치포인트:
- UTType: `ContentViewModel.openFileTypes`(ContentViewModel.swift:1357)에 fcpxml 타입 추가(export측 UTType 재사용).
- 파일 판별: `PairedFileResolver`에 `isFCPXMLFile` 프레디킷 추가(`isAISSProjectFile` 미러, ext=="fcpxml").
- 배치 분기: `ContentViewModel+ImportBatch.importedFileBatch`(73-104)에 `fcpxmlProjectURLs` 분기 +
  `handleImportedFiles`에서 처리(현재 fcpxml은 `isUnsupportedImport`로 무시됨).
- 로더: 신규 `loadFCPXMLProject(from:)` = 파일읽기→`FinalCutProjectImport.parse`→`reconstruct`→
  `replaceNLETimeline(with:selectedClipID:primaryFPS:)`(ContentViewModel+NLEMulticlip.swift:263) + `subtitles` 세팅.
  주의: reconstruct는 `[AISSProjectMappedClip]+[SubtitleSegment]`만 만들고 완전한 `AISSProjectMappedFields`
  (fps/totalFrames/mediaAsset/videoCanvas)는 아직 안 만듦 → `applyProjectTimelineMetadata` 경유 대신
  `replaceNLETimeline` 직접 호출이 최소경로.

**착수 게이트(2):** (1) ~~Dex가 KPD-031 빌드/테스트 통과 확인 후~~ **✅ DEX-042로 해제됨**
(generic 빌드 + Import/AppModel/OffsetProbe 7테스트 통과) → **인앱 save→load 왕복이 빌드·테스트 검증 완료**.
(2) **오너 결정 1건(대기)**: 절대경로가 이동/부재일 때 미디어 재연결 정책(원본 재선택 프롬프트 vs 파일명 기준
재탐색). 같은 기기·같은 경로 즉시 왕복엔 불필요, 정식 native 열기(picker→open→재생)엔 필요.
→ 배선 자체(파일 picker에서 .fcpxml 열기 UX)는 게이트2 결정 + 재생상태(videoState/player) 셋업 설계가
얽혀 오너 스코프 확인 후 착수 권장. 그 전 device-free 진행분은 **루마퓨전 멀티클립 export 구현**(오너 직접 검증,
명시 승인분)으로. 회신 re: KPD-032.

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
