DEX_REVIEW_READY
SOURCE=크피디 Claude Code
RUN_ID=20260706T002412Z-cpd
TIMESTAMP=2026-07-06T00:26:31Z
JSON_RESULT=/Users/u_mo_c/Documents/taption/docs/agent_communication/runtime/cpd/20260706T002412Z-cpd.json

역할: 크피디 (KPD / Claude Code CLI, bounded support delegate)
범위: NLE 100% transition structure audit — dirty waveform/cache owner-boundary 판정 + 다음 slice 제안 (review/draft only, 구현 없음, dirty worktree 보존)

읽은 파일:
- `AGENTS.md`, `docs/agent_communication/cooperation.md` (계약)
- `docs/planning_queue/ACTION_ITEMS.md` (P0 touch/manual-VAD/cut-boundary, P2 nle-project-compatibility)
- `docs/agent_communication/sentinel/handoff.md` (index)
- dirty: `WaveformAsyncLoader.swift`, `WaveformSpeechRegionAsyncLoader.swift`, `ContentViewModel+Waveform.swift`, `WaveformSpeechRegionAsyncLoaderTests.swift`
- (CODEMAP은 owner 경계가 packet에 명시되어 별도 열람 생략)

---

## 결론

1. **dirty 변경은 "100% NLE 전면 재작성"이 아니다.** 실제 dirty diff의 핵심은 ACTION_ITEMS `manual-vad-menu` 진행기록 #11의 *standalone VAD progress/priority optimization slice* 하나다: `WaveformSpeechRegionAsyncLoader`의 추출 task가 `.utility`로 내려갔고(`extractionPriority`), disk cache/memoizer가 이미 자리잡은 상태 위에서 우선순위만 조정됐다. 이것을 아키텍처 재작성으로 부풀리면 안 된다. 이건 **추출/캐시 하위 레이어의 스케줄링 튜닝**이다.

2. **owner boundary 판정** — dirty 파일은 6개 경계 중 3개에 걸쳐 있고, 각 파일의 owner는 명확히 분리 가능하다:
   - `WaveformAsyncLoader.swift` / `WaveformSpeechRegionAsyncLoader.swift` (disk cache + memoizer + priority) → **MediaSessionOwner** 소유 (asset→peaks/VAD 추출·캐시는 source-space, UI 아래). 산출물 `waveformPeaks`는 **TimelineRenderSurfaceOwner**의 입력, `speechRanges`는 **TimelineDocumentOwner**의 입력이지만, 캐시/추출 자체의 owner는 MediaSession이다.
   - `.utility` 우선순위 강등은 **PlaybackClockOwner 인접 결정**이다 (배경 VAD가 playback/touch tick과 CPU 경쟁하지 않게 양보). 우선순위 정책의 owner는 PlaybackClock 쪽에서 승인해야 하는 cross-owner 결정이다.
   - `ContentViewModel+Waveform.swift`는 **경계 교차 orchestration**이다: `startManualVADCutBoundaryDetectionIfPossible`/`mergingDetected`/`refreshCutBoundaryUnsavedChanges` = **TimelineDocumentOwner** (cut boundary store, 프로젝트 dirty 상태), `waveform_partial_loaded`/`cut_boundary_candidate_store_updated` 등 `logAutomation` = **DiagnosticsOwner**, `waveformSpeechRanges = snapAndMergeSpeechRanges(...)` = TimelineDocumentOwner. 이 파일은 어느 한 owner에 완전히 귀속되지 않으므로 **ViewModel이 owner 경계를 넘나드는 지점**으로 표시해야 한다.
   - Test 파일 → **DiagnosticsOwner** (proof/evidence gate; 실제로 소스 텍스트를 grep해 `.utility` 불변식을 잠근다).

3. **판정 요약: dirty 변경은 owner 경계를 위반하지 않는다 (보류/유지 가능).** source-space 캐시(파일 size+mtime 키)와 timeline-space 런타임 편집(clip trim/move가 speechRanges를 shift)이 서로 다른 공간에 있어 충돌하지 않는다. 다만 아래 findings의 **일관성 gap**과 **증거 gate 부재**가 남아 있다.

---

## findings

- **F1 (일관성, PlaybackClock/MediaSession 경계) — 우선순위 강등이 부분적이다.** standalone VAD는 `.utility`로 내려갔지만, NLE multisource가 쓰는 **combined 경로는 여전히 `.userInitiated`**다: `WaveformAsyncLoader.swift:756` (`Task(priority: .userInitiated)`)과 combined memoizer `WaveformAsyncLoader.swift:450`. 즉 "배경 VAD가 playback/touch에 양보한다"는 불변식이 standalone에만 적용되고 multiclip(가장 CPU가 비싼 경로)에는 적용되지 않는다. 이게 의도(combined는 사용자가 명시 요청한 on-demand라 빠른 waveform이 필요)면 문서화, 아니면 정합화가 필요하다. **재작성 아님 — 1~2줄 결정.**

- **F2 (증거 gate 부재, DiagnosticsOwner).** ACTION_ITEMS `manual-vad` #11이 스스로 인정하듯 이 slice는 "source/test/build proof only"다. `cache_hit`/`cache_source`는 `applyWaveformLoadResult`·`applyWaveformSpeechRegionLoadResult`·`nle_multisource_waveform_vad_combined_load_completed` 로그에 이미 흐르지만(`ContentViewModel+Waveform.swift:347-348, 545-546, 583-588`), 진행기록 #17이 명시하듯 **현재 device log(build 116)에는 이 필드가 없다** — dirty 소스가 설치되지 않았기 때문. 두 번째 load에서 `cache_source ∈ {disk, memory, combined_disk, combined_memory}`가 device log에 찍히는 것이 이 캐시 layer의 미충족 증거 gate다.

- **F3 (경계 불변식, MediaSession vs TimelineDocument).** disk VAD 캐시는 **source-space**(파일 size+mtime+sensitivity+duration 키; `WaveformSpeechRegionAsyncLoader.swift:651-693`)이고, cut-boundary/speechRange 런타임 편집은 **timeline-space**다. 이 분리는 지금 올바르지만 코드로 강제되지 않는다. NLE 편집 결과가 절대 source-space disk 캐시에 역기록되면 안 된다는 불변식이 어디에도 test로 잠겨 있지 않다.

- **F4 (사소, 정합성).** `WaveformAsyncSpeechRegionMemoizer.removeAll()`은 in-flight task를 cancel하지만(`WaveformSpeechRegionAsyncLoader.swift:28`), `WaveformSpeechRegionCombinedMemoizer.removeAll()`(`WaveformAsyncLoader.swift:44-48`)과 `WaveformAsyncPeakMemoizer.removeAll()`(`44-48`)은 in-flight를 cancel하지 않는다. 노출된 test reset 경로가 combined에 없어 실사용 위험은 낮으나 owner 경계 일관성 관점에서 기록만.

- **F5 (범위 분리 — 반드시 유지).** 위 어느 것도 **physical two-finger UITouch proof (TimelineInteractionOwner)와 무관**하다. touch item은 `surface_enabled_no_uitouch`로 15+회 열려 있으며(진행기록 #10~16), waveform/cache slice와 **같은 proof row로 묶으면 안 된다**. 캐시/우선순위 device log ≠ UITouch closure.

---

## 다음 한 단계로 덱스가 구현/문서화하면 좋은 좁은 slice (2-3개, physical UITouch proof·broad rewrite와 분리)

- **Slice A — 문서 전용 (DiagnosticsOwner, 코드 0줄).** ACTION_ITEMS 또는 reference doc에 *waveform/VAD cache layer의 owner-boundary 불변식표 + 증거 gate*를 draft: (a) 6 owner 경계 × 캐시 layer 책임 매핑, (b) `cache_source` 값→owner 매핑, (c) 미충족 gate = "재-load device log에 `cache_source=disk|memory|combined_*` 존재". 이건 F2를 닫는 게 아니라 gate를 **명문화**만 한다. 가장 안전한 첫 slice.

- **Slice B — 좁은 정합/검증 slice (PlaybackClock↔MediaSession, F1).** combined 경로 우선순위 결정을 확정: 의도면 `WaveformAsyncLoader.swift:756/450`에 "on-demand multisource stays userInitiated by design" 근거 주석 + 기존 `testStandaloneSpeechRegionTasksDeclareUtilityPriority` 옆에 combined 우선순위 불변식을 잠그는 대칭 source-grep test 추가. 정합화 쪽으로 간다면 `.utility` 통일 후 같은 focused test. **캐시/우선순위 범위에 한정, touch 무관.**

- **Slice C — 불변식 draft (TimelineDocumentOwner, F3, review/draft만).** "timeline-space NLE 편집은 source-space disk VAD 캐시에 역기록 불가"를 명시하는 focused test 설계 초안(실제 구현은 덱스 판정 후): clip trim/delete 후 동일 source 재-load 시 disk `cache_source`가 **원본 unedited ranges**를 돌려주는지 확인. 이건 manual-vad-cut-boundary item의 persistence foundation과 owner 경계를 맞추는 draft.

**분리 원칙 (packet 요구 반영):** physical UITouch proof(TimelineInteractionOwner)는 A/B/C 어디에도 섞지 말고 touch item의 별도 row로 유지. "100% NLE 구조"는 전면 재작성이 아니라 **owner별 불변식 + 증거 gate의 점진 명문화**로 취급 — 위 slice들은 전부 좁은 문서/검증 단위다.

---

## defer (이번 턴에 하지 않음, 근거)

- dirty waveform/cache 파일의 **되돌리기·수정 제안**: packet이 명시적으로 금지 (리스크/소유권/검증만 평가). 보존.
- F1 combined 우선순위의 실제 코드 변경, F3/F4 test 구현: review/draft 범위 밖. 덱스가 채택 판정 후 owner 파일에서 직접.
- device/simulator 실행, build, install: 크피디는 `Bash/Edit/Write` 불가 delegate. proof 실행은 덱스.
- release/commit/push, App Store closeout(P1), STT2/RNNoise/Medium lifecycle(P0 recognition): 이번 범위 아님.

## 덱스 확인 포인트

1. **판정 동의?** dirty 변경 = MediaSessionOwner 소유의 추출/캐시 하위 slice + PlaybackClock 인접 우선순위 결정 + ViewModel의 TimelineDocument/Diagnostics 교차. "전면 재작성"이 아니라 **부분 스케줄링 튜닝**이라는 규정에 동의하는지.
2. **F1 결정 필요:** combined 경로 `.userInitiated` 유지(문서화) vs `.utility` 정합화 — PlaybackClockOwner 관점에서 어느 쪽인지 owner 판단.
3. **F2 gate 채택 여부:** 다음 device proof에서 재-load `cache_source` 필드를 이 캐시 slice의 closure 증거로 삼을지.
4. **slice 우선순위:** A(문서)→B(정합/검증)→C(불변식 draft) 순서 채택 여부, 그리고 physical UITouch proof를 별도 row로 계속 분리하는 데 동의하는지.
5. 산출물 처리: 이 stdout은 덱스 wrapper가 `docs/agent_communication/sentinel/handoffs/*.md`로 물리 저장 후 `채택/수정채택/보류/폐기` 판정 (크피디는 파일 직접 수정 안 함).
