# KPD return sync ledger — 2026-07-17

KPD가 복귀할 때 `main`과 작업 선반을 다시 맞추기 위한 Dex 승격 기록이다.
`kpd-small-first`의 검증 가능한 변경을 작은 순서로 현재 `main`에 적용하며,
각 행은 실제 테스트와 push가 끝난 뒤에만 PASS로 기록한다.

## 승격 완료

| 순서 | KPD 원본 | main 승격 | 범위 | 검증 |
|---|---|---|---|---|
| 1 | `85b741f1e9` | `1d01e5fd7` | Claude-tone 다크 팔레트 베이스와 recessed/toolbar/popup surface 역할 추가 | iPad Pro 11-inch (M5) simulator `EditorAccentThemePaletteTests` 7/7 PASS, 앱 타깃 컴파일 PASS |
| 2 | `0d0fcb72d5` | `b830e77a5` | 17개 팝업 near-black 배경을 공용 `darkPopupSurface`로 치환 | 팝업 라우팅·액션·NLE 소스핀 14/14 PASS, 앱 타깃 컴파일 PASS |
| 3 | `45b3011c32` | `bc3218b66` | toolbar/recessed 표면 역할 배선과 키보드 편집바 코너 블리드 수정 | 트랙패드·글로벌 캔버스·메인 transport 집중 테스트 14/14 PASS, 앱 타깃 컴파일 PASS |
| 4 | `3604eeb021` | `01cd433c6` | 무변경 `isPlayheadSnapped` 쓰기로 인한 scrub/seek 루트 invalidation 차단 | 전용 publish 회귀 + playback monitor 11/11 PASS |
| 5 | `c410c3f3f2` | `81b32a0fe` + test fix `6fbbea232` | 자막 ID 인덱스 캐시를 O(N) 내용 해시 대신 `subtitleSourceRevision`으로 키잉 | 최초 실행 10 PASS / 2 FAIL(테스트가 lazy cache를 조회 전 eager로 가정), 계약에 맞게 테스트 보정 후 12/12 PASS |
| 6 | `f969cf0c3c` | `f0295a27c` | 환경변수와 기기 프로필을 scrub/drag hot path마다 다시 만들지 않고 launch-frozen 정책으로 고정 | playback refresh·edge auto-scroll·NLE trim 집중 테스트 17/17 PASS |
| 7 | `c55bd9decf` | `5f8952321` + actor/test fix `c5af3ec57` | 테마 전환 시 accent 하나가 아니라 clip/subtitle/silence/info/gap 기능 색상군 전체를 함께 전환 | 테마·가위·글로벌 캔버스·줌·NLE 레이아웃 86/86 PASS, generic iOS build PASS. 확장 첫 실행의 2 FAIL은 제거된 `.frame(...)` 문자열을 찾던 낡은 소스핀으로 확인해 현재 layer 범위로 보정 |
| 8 | `cfa089641f` | `d0bd7aa9d` + test `c326a45c2` | 플레이헤드 time/frame·subtitle preview 배지를 공용 recessed surface 및 theme info accent에 연결 | 테마·플레이헤드 배치·전용 소스핀 18/18 PASS |
| 9 | `e4fa1de6bd` | `c5b34b28b` | 19개 view의 잔여 `Color.cyan` CTA/선택/활성 상태와 4개 숫자 cyan을 palette 역할로 치환, `01.02.96 (328)` | `validate_version.sh` PASS, 잔여 hardcoded cyan 0, 관련 UI·스냅샷 124/124 PASS, generic iOS build PASS |
| 10 | `175ac1242f` | `6b4f6a513` | 참조가 전혀 없는 `keyboardOverlay*` 팔레트 토큰 10개 제거 | 참조 0 재확인, 테마·트랙패드·키보드 overlay 집중 테스트 68/68 PASS |
| 11 | `b00251850a` | `87109346c` + isolation fix `be46aa413` | 동일 세그먼트 재진입·throttled jump·gap에서 남던 keyboard navigation latch를 분리·시간 제한해 첫 hide press가 dismiss되도록 수정 | 키보드 포커스·overlay·hide·edit-mode 집중 테스트 169/169 PASS, generic iOS build PASS |
| 12 | `2606e939fe` | `34ba0c29f` + version test fix `aa1d348eb` | 검증된 small-first 묶음의 release-source checkpoint를 `01.02.98 (330)`으로 정렬 | `validate_version.sh` PASS, 최초 버전 회귀 테스트는 `01.02.74 (306)` stale pin 4개로 FAIL 후 현재 checkpoint로 보정해 1/1 PASS, generic iOS build PASS |
| 13 | `24b51adeb3` | `a13dd6944` | 사용자 waveform resolution low/standard/high 노브를 제거하고 former-low column multiplier `0.7`로 고정, legacy key는 무시하며 decode 유지 | 설정·store·legacy decode·waveform raster cache 78/78 PASS, 사용자 설정/picker 참조 0, generic iOS build PASS |
| 14 | `bb40b2cd8` | `7725b5e9f` | 기존 selective STT2의 고신뢰 행 제외·사용자 편집 보호·미미한 개선 후보 유지 계약을 보강하는 R3 테스트 | selective STT2 planner·assembly 집중 테스트 13/13 PASS |
| 15 | `d1c2c05fa` | `eca3aba52` | phase11 온디바이스 diarization 후보·라이선스·통합비용 조사 문서 보존 | 문서-only, `git diff --check` PASS. 외부 라이선스·모델 사실은 이번 승격에서 재검증하지 않음 |
| 16 | `6989329f3` | `4c56292d8` | 단어교정노트의 목표 철자를 언어별·예산 제한 vocabulary prompt로 만들어 WhisperKit `promptTokens`에 주입 | prompt 정책·단어교정 engine/store 25/25 PASS, generic iOS build PASS |
| 17 | `78613e8d5` | `40683e891` + isolation fix `32d73c1f7` | 명시적 프로젝트 언어를 STT1/STT2에 고정하고 Automatic은 지원되는 기기 언어를 사용, vocabulary scope도 동일 locale로 정렬 | language pin·prompt·selective STT2·settings 56/56 PASS, generic iOS build PASS |
| 18 | `0c75abfeb` | `d7e49b843` | 최종 STT1 행 중 padded VAD speech 범위와 전혀 겹치지 않는 silence hallucination을 제거하되 VAD 없음·사용자 편집은 fail-open | hallucination filter·selective STT2 집중 테스트 20/20 PASS, generic iOS build PASS |
| 19 | `cf12b5438` | `3ee158156` + lifecycle test `e86fcef1a` | 낮은 confidence 인식 행을 display-only 회색·점선으로 표시하고 사용자 텍스트 편집 시 표시 제거 | confidence 정책·row UI·VM publish/edit-clear 29/29 PASS, generic iOS build PASS |
| 20 | `2f9f31bae` | `b3d7f134d` + lifecycle test `c62ec41be` | 마이크 입력의 raw RMS/peak를 기존 meter cadence에서 한 번만 계산하고 지속 low-volume/clipping만 mic icon에 경고, 정상 입력이 이어지면 해제 | recording-quality policy·VM event lifecycle·VAD/menu/theme 회귀 37/37 PASS, generic iOS build PASS |
| 21 | `34378410e` | `801927870` + overlap fix `807fe5dad` | 사용자 지정 구간/현재 시점 이후를 STT2로 재인식하는 공용 R6 엔진과 기존 행 splice 정책 추가; 보존 행·범위 밖 행에 조금이라도 겹치는 새 후보는 폐기하도록 fail-closed 보강 | partial re-recognition·selective STT2 planner/assembly/contract 25/25 PASS, generic iOS build PASS |
| 22 | `07a473ad2` | `d04a9226d` + ramp fix `7609ec78b` | 음성 구간에서 배경음악을 기본 -12dB로 낮추는 Q5 순수 ramp planner와 AVAudioMix applier 추가; 상승·하강 ramp 두 개를 수용하지 못하는 짧은 간격은 병합해 중첩 ramp 방지 | audio-ducking planner 10/10 PASS, generic iOS build PASS |
| 23 | `de3206235` | 기존 main `78bc011c9` + Release-save fix `aeaa2ec4c` | combined waveform/VAD 캐시를 프로젝트 자산으로 보존·복원하는 원본은 이미 main에 있었음; DEBUG legacy 저장만 호출하던 누락을 실제 FCPXML Save와 편집 종료 단일 Save 경로에 연결 | 유효/손상/누락 asset, disk-cache round-trip, 실제 FCPXML asset 생성, edit-mode exit save 7/7 PASS, generic iOS build PASS |

## 대표님 확인 또는 실기기 검증 필요

- 팔레트 베이스의 최종 색감과 명암 단계는 자동 테스트가 아닌 대표님 육안 확인이
  필요하다. 팝업 17곳의 공용 톤과 테마별 clip/subtitle/silence/info/gap 색상군까지
  코드·테마 영속·컴파일은 PASS지만 실제 화면의 시각적 선호는 별도 OPEN이다.
  플레이헤드 time/frame·subtitle preview 배지의 recessed 톤도 같은 육안 확인 범위다.
- 잔여 cyan 치환은 default blue에서도 일부 CTA가 cyan에서 periwinkle 계열로 바뀐다.
  기능·소스·스냅샷은 PASS지만 대표님이 실제 화면에서 CTA 대비와 white mode 조합을
  한 번 확인해야 한다.
- 키보드 첫 hide press 수정은 실기기에서 같은 자막 재진입, `<<`/`>>` 빠른 연속 입력
  뒤, 빈 gap 편집의 세 경로를 각각 확인해야 한다. 기대값은 추가 timeline/video touch
  없이 첫 hide press에서 닫히는 것이다. 원인 로그 지문은
  `skipped_same_target` → `navigation_target_synced_for_editing_entry` 뒤
  `focus_transfer_completed`가 없는 순서다.
- waveform은 former-low density `0.7`로 고정됐다. 자동 테스트는 legacy 설정 호환과
  raster 계약을 닫았지만, 대표님 실제 프로젝트에서 파형 식별성이 충분한지는 육안
  확인이 필요하다.
- `docs/validation_evidence/kpd_j1_diarization_model_candidates_20260716.md`의 FluidAudio
  우선·sherpa-onnx fallback·자체 미러·Sortformer 제외 제안은 역사적 KPD 조사 결과다.
  실제 제품 채택/배포 전에 대표님 결정과 당시 최신 라이선스·모델 조건 재확인이 필요하다.
- R1 vocabulary prompt는 tokenizer/API와 순수 정책까지 자동 검증했다. 실제 iPad에서
  단어교정노트의 고유명사가 prompt 미적용 baseline보다 더 잘 인식되는지는 동일 음원
  A/B가 필요하며, 정확도 개선은 아직 behavior proof로 닫지 않는다.
- R4 language pin은 policy와 STT1/STT2 wiring까지 검증했다. 실제 iPad에서 명시 언어
  (한국어/영어/일본어)와 Automatic의 기기 언어별 인식이 기대 언어로 고정되는지는
  짧은 다국어 음원 behavior proof가 별도로 필요하다.
- R2 hallucination filter는 삭제 정책이므로 실제 iPad 음원에서 긴 무음의 phantom이
  사라지는지와, VAD 경계 바로 바깥의 실제 발화가 0.25초 tolerance로 보존되는지 함께
  확인해야 한다. 자동 정책 PASS만으로 실제 자막 손실 0을 주장하지 않는다.
- R5 low-confidence 표시는 overlap/unsaved 상태보다 낮은 우선순위로 배선됐다. 실제
  iPad에서 회색·점선 가독성, white mode 대비, overlap/unsaved가 표시를 덮는지 육안
  확인이 필요하다.
- R8 recording-quality 경고는 첫 buffer와 isolated peak에는 경고하지 않고 24개
  window에서 34% 이상 지속될 때만 표시하도록 자동 검증했다. 실제 iPad 마이크에서
  작은 목소리/지속 clipping/간헐 peak/정상 복귀를 순서대로 입력해 경고가 깜빡이지
  않고 해제되는지, 현재 theme accent와 amber/red 아이콘 대비가 적절한지는 실기기
  청취·육안 확인이 필요하다.
- R6는 요청 범위 해석, STT2 runtime wrapper, 기존/신규 행 assembly까지만 승격했다.
  실제 자막 행 long-press와 playhead knob의 “re-recognize from here” UI trigger는
  이 커밋에 포함되지 않아 현재 사용자 표면에서는 호출되지 않는다. 해당 UI owner와
  진행 여부를 대표님이 확인해야 하며, 연결 뒤에는 실제 iPad 모델로 선택 구간만
  재인식되는지, 수동 편집 행 보존과 최종 overlap 0을 별도 검증해야 한다.
- Q5 audio ducking은 순수 계획기와 AVAudioMix 생성기까지만 승격했으며 현재 export
  파이프라인이나 설정 UI에는 연결되지 않아 기존 출력 동작을 바꾸지 않는다. 제품
  노출 여부와 배경음악 track 선택 UX는 대표님 확인이 필요하고, 연결 후에는 실제
  voiceover/music export에서 -12dB 체감, 경계 click 없음, 원음 speech gain 보존을
  청취 검증해야 한다.
- VAD project asset은 저장/복원 binary와 현재 FCPXML Save 배선까지 자동 검증했다.
  실제 대형 프로젝트에서는 최초 분석 후 Save→앱 재실행→동일 설정 reopen 시
  `combined_disk` cache hit로 즉시 복원되는지, VAD 설정 변경 시에는 의도대로 새
  분석으로 miss하는지 iPad 로그와 체감 시간으로 확인해야 한다.

## 감사 완료 — 미승격 결론

2026-07-17 `git fetch origin` 뒤 `main..origin/kpd-main`은 59개 고유 커밋
(일반 48, merge 11)이다. 위 표의 검증 승격·기존 main 대체를 제외한 나머지는 아래
사유로 **현재 main에 넣지 않는다**. KPD 복귀 후에도 원래 브랜치를 통째로 merge하거나
아래 merge/release 커밋을 재생하지 말고, 대표님이 승인한 행만 최신 main에 다시
작은 단위로 이식한다.

| KPD 원본/그룹 | 미승격 사유 | 다시 여는 게이트 |
|---|---|---|
| `15bd1d660`, `636170190`, merge `60eefc2e0` (Phase 7 registry/log/bench/D2) | 13파일 898+줄의 registry·logging·bench가 한 커밋에 섞였다. D2 Subtitle Learning OFF는 현재 main의 `SubtitleLearningFeature.isEnabled = false`와 전용 테스트로 이미 충족돼 `636170190`을 위한 registry 도입은 중복이다. | registry, lazy logging, touch bench를 각각 분리하고 새 대형 기능의 공개/internal channel 정책을 대표님이 승인 |
| `95bf7f7bc`, merge `54b7a431b` (Phase 9 fonts) | 844줄의 build-unverified download/store 기반시설이다. 네트워크 다운로드 출처·폰트 재배포 라이선스·용량/삭제/실패 복구와 실제 UI가 함께 검증되지 않았다. | 폰트별 라이선스/URL 재확인, offline/저장공간/손상 복구 테스트, iPad 설치·렌더·export proof |
| `b1bd0e54f`, `3b66b4d53`, `525737612`, merge `84fe31a01` (Batch Studio) | 1,500줄 이상의 새 queue engine/UI다. first public release 범위 밖이고 A3는 A2에 의존한다. handoff 문서만 단독 승격해도 실행 가능한 증거가 되지 않는다. | 제품 노출 승인, queue 취소/재개/부분실패/저장공간 설계, 실제 다중 파일 iPad proof |
| `fad2151f2`, `64a51394c`, `d2e89fcc7`, `6c818010d`, merge `88048951e` (Phase 11) | 화자 dash/style, emoji/avatar crop, FluidAudio diarization과 UI가 의존 체인이다. `d2e89fcc7`은 앞선 J3/J5 없이는 독립 적용 불가다. avatar 정규화는 EXIF 회전 사진 crop, diarization은 외부 모델/라이선스/메모리 실기기 증거가 없다. | 대표님 UX 선택, 최신 라이선스·모델 배포 승인, 회전 JPEG/HEIC 시각 테스트, iPad diarization 정확도·메모리·다운로드 proof |
| `af5e381c1`, `a34d2572b`, `88dfcdbbf`, `932981d58`, `f36f49095`, merge `fa45e26f2` (Phase 12 잔여) | `.taptionproj` migration, iCloud sync, shorts crop, glossary가 서로 다른 고위험 기능으로 한 phase에 묶였다. `f36f49095`는 package/glossary 선행 의존이다. Q3은 UI가 preset을 설정하지 않으면서 `.source` 기본 export의 frame normalization까지 aspect-fill로 바꿔 “기존 export unchanged” 계약을 자동 증명하지 못한다. Q5 audio ducking만 위 22번으로 순수 엔진 승격했다. | 각 기능 별도 승인/커밋; migration rollback·iCloud conflict·entitlement·실제 9:16 export/기본 source 픽셀 비교·glossary timing proof |
| `6077d5a8d`, merge `73892141d` (Phase 5 clip/subtitle move & boundary) | 27파일 1,174+줄로, AGENTS의 보호 영역인 timeline/gesture/undo/boundary를 동시에 바꾼다. 작은 독립 단위가 아니며 현재 large-project/real-finger 기준선 없이 승격하면 회귀를 분리할 수 없다. | I1~I6 분리, focused unit 후 실제 iPad 손가락 move/trim/snap/overwrite/undo, 대형 프로젝트 touch-to-photon proof |
| `c53e43a8d`, `15743bc54`, merge `60c4f628b` (Phase 13 script mode) | L3는 외부 TXT provisional timing을 학습 정책으로 자동 변경하며 기존 TXT seed semantics와 다르다. L7은 녹음 mixdown·script asset 저장을 추가해 오디오/프로젝트 저장 proof가 필요하다. | TXT timing 정책 대표님 승인, seed/learned 명시 선택 UX, 녹음 권한·중단·reopen·mixdown 실제 기기 proof |
| `379956595`, `d5ef2a778`, `19dc71540`, `19b66d31e`, merge `5c958d457` (Phase 14 TTS) | 2,500줄 이상의 새 TTS/dub pipeline과 조사 문서다. 음성 source/라이선스, rate-fit 품질, mix/export 동기, UI가 독립 검증되지 않았다. | provider/voice 라이선스·공개범위 승인, 기능별 분할, 실제 iPad 생성/취소/재개/파형/자막 sync/최종 export 청취 proof |
| `41c3b6376` (stutter audit doc) | 해당 문서의 실제 소스 수정 3개는 위 4~6번으로 이미 승격·검증됐다. 과거 KPD 측정 계획을 현재 handoff에 중복 반입하지 않는다. | 새 측정이 필요하면 현재 main 기준 별도 evidence 문서로 작성 |
| `4fd10a7a0`, `a934cc2bd`, `e265329ad`, remote `61ba381e5` 및 late release/theme 후보 | 01.02.93/95/96/97 후보와 KPD 세션 handoff는 현재 main의 01.02.98(330) small-first 승격·후속 기능 커밋보다 오래됐다. 실제 palette/playhead/cyan/keyboard 내용은 위 1~13번에 반영돼 release/version commit만 재생하면 downgrade다. | 재생 금지; 다음 설치 때 현재 main에서 새 patch/build를 단일 bump |
| merge `417956182`, `1b076827b`, `2e1908cac` 및 나머지 phase merge 8개 | underlying commit 감사용 토폴로지일 뿐, 현재 main에 merge하면 검증 승격과 보류 기능을 다시 한꺼번에 섞는다. | underlying 행만 최신 main에 선택 이식 |

## 미커밋 워크트리 보존

- `kpd-main` 로컬에는 Pencil/palm rejection 관련 수정 9개와 untracked
  `PencilInputPolicy.swift`, `PalmRejectionGestureLayer.swift`가 남아 있다
  (tracked diff 237+/40-). 테스트가 없고, 코드 주석은 Settings escape hatch가 있다고
  하지만 실제 settings 배선은 없으며 한 번 Pencil을 보면 session 전체에서 finger
  editing을 차단하는 sticky default-ON 정책이다. 커밋/승격하지 않는다. KPD가 복귀하면
  먼저 patch를 보존한 뒤 setting, timeout/disarm, Pencil+finger 동시 입력과 실제
  Apple Pencil/palm proof를 갖춘 별도 작업으로 다시 열어야 한다.
- `kpd-small-first` 로컬에는 27파일 335+/961-의 미커밋 변경이 남아 있다. VAD/settings
  UI 대량 삭제, subtitle frame track 재작성, diamond policy/test 삭제가 한 diff에
  섞였고 현재 main 및 원격과 양방향 divergence 상태다. 의도·테스트·commit 경계가
  없으므로 승격하지 않는다. KPD가 복귀하면 필요한 조각을 새 main 기준으로 다시
  작성하고, 이 dirty tree를 main에 merge/rebase하지 않는다.
- 이 감사 종료 시 Dex `main == origin/main`, worktree clean을 유지한다. KPD 두 dirty
  worktree는 사용자의 작업 자산이므로 수정·정리·삭제하지 않았다.
