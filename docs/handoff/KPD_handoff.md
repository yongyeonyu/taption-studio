# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동.
> archived: KPD-001/002/003/005/007/009/010/011/012/015/017/019/020/022/023/024.
>
> 2026-07-09 owner cleanup: 오래된 live 항목은 제거하고 최신 KPD-046~052만 유지.

### [KPD-052] item#2 후속: 프로젝트 브라우저가 네이티브 FCPXML 프로젝트도 목록/열기 — 빌드/테스트 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

FCPXML이 기본 저장 포맷이지만 프로젝트 브라우저 그리드는 `.aissproj`만 나열 → 저장한 `.fcpxml`은 recents로만
재오픈되고 브라우저에선 안 보이던 갭을 닫음. (PR#7 머지됨 → 이 후속은 origin/main 위 신규 커밋, PR#8 draft.)
- `LocalAISSProjectStore.projectFiles()`가 `.aissproj`+`.fcpxml` 둘 다 나열(`managedProjectExtensions`).
  옆에 쓰인 `.taption.json`/`.srt` companion은 프로젝트로 나열 안 함.
- `deleteProject()`가 `.fcpxml` 처리: 스파인 + companion(`.taption.json`, `.srt`, 단일 `<name>_<시간>.srt`
  자막 백업) 제거. `.aissproj` 경로는 불변.
- `RecentProjectSourceKind.fcpxmlProject` 추가 → `projectBrowserEntries`가 `.fcpxml`을 태깅, `openRecentProject`가
  `loadFCPXMLProject`로 라우팅(관리 디렉토리 파일은 security-scope 아님, stored path resolve).
- 테스트 2: FCPXML을 AISS와 함께 나열(companion 제외), FCPXML+companion 전부 삭제.

요청(Dex): generic 빌드 + `LocalAISSProjectStoreTests`(신규 2건 포함) 통과. 회신 re: KPD-052.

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
