# ACTION_ITEMS.md

## 운영 규칙
- 이 파일은 **현재 live queue만** 유지한다.
- 완료된 세부 이력은 `docs/complete_action_item.md`, `docs/releases/`, git history에 남기고 여기에는 남기지 않는다.
- 기본값은 상단 우선순위부터 1개씩 좁게 처리하는 것이다.
- owner가 채팅에서 우선순위를 직접 바꾸면 그 지시를 우선한다.
- UI / UX는 owner가 명시한 수정사항 외에는 변경하지 않는다.
- Jammini 전달은 여러 planning / review / refactor 항목이 걸리면 **큐리스트 1회**로 묶어 보낸다.
- broad simulator / 전체 기능 테스트는 owner가 직접 요청할 때만 수행한다.
- 평소 검증은 수정한 부분과 직접 영향 가능성이 있는 owner 범위로 제한한다.
- 완전 NLE 전환 실행은 `docs/NLE_EXECUTION_PROTOCOL.md`를 따라 sleep guard,
  clean checkpoint commit/push, simulation gate, Jammini/Codex subagent lane을
  함께 운영한다.

## Current Queue

현재 truth:
- canonical branch: `main`
- current working branch: check live with `git status --short --branch`
- project: `ios/taption.xcodeproj`
- scheme: `Taption`
- bundle id: `com.taption.app`
- current release checkpoint: `01.00.17 (73)`
- release tag: `v01.00.17`
- latest release commit: `v01.00.17` tag target
- latest TestFlight result: build `73`, `VALID` / `INTERNAL_ONLY`, delivery UUID `6b67b988-8b88-444c-9a28-22330ac1a8d7`
- latest connected iPad proof: prior install / launch succeeded on `4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E`; build `73` physical behavior proof is pending owner TestFlight install and iCloud log upload
- first public release scope: `iPad landscape + iPad portrait integrated edit mode`
- next device roadmap: `iPhone support`

### P0. Architecture Pivot

- `app-wide NLE architecture migration`
  - 목적:
    - 01.00.15의 UI/UX 시나리오를 절대 보존하면서 내부 구조를 Final Cut Pro, LumaFusion, CapCut, VLLO 같은 NLE-class 동영상 편집 앱 구조로 완전히 전환한다.
    - 이 목표의 실행 프로토콜은 `docs/NLE_GOAL_PROTOCOL.md`를 따른다.
    - 장시간 실행/체크포인트/시뮬레이션/AV1 codec lane은 `docs/NLE_EXECUTION_PROTOCOL.md`를 따른다.
    - media session, 재생 clock, timeline render surface, drag preview transaction, document command/commit, undo/autosave, text focus, export render, diagnostics owner를 분리해 120Hz 체감 성능과 안정성을 같이 확보한다.
    - 메모리 적재가 아니라 SwiftUI 렌더/무효화 오버헤드가 병목이라는 진단을 기준으로, static/dynamic layer split과 direct 2D surface를 구현한다.
    - AVPlayer/decoder/periodic observer는 소스 영상 FPS까지만 책임지고, 120Hz 체감은 timeline visual layer에서 처리한다.
    - TaptionEncoder의 AV1 -> H.265 route-based 구조를 Taption의 `MediaCodecRouteOwner` lane으로 편입한다. codec은 한 번에 하나씩 추가하며 첫 대상은 AV1이다.
  - 현재 상태:
    - build 73 Metal/default-renderer 라인은 꼬리 흔들림, 자막 상단 blur, boundary stutter, keyboard churn을 구조적으로 해결하지 못했다.
    - active 문서 기준은 `docs/NLE_GOAL_PROTOCOL.md`, `implementation_plan.md`, `optimize.md`의 app-wide NLE-style owner separation이다.
    - renderer swap, walkthrough, handoff, build success, install success는 NLE 전환 완료 증거가 아니다. owner-boundary evidence와 실기기 behavior proof가 있어야 한다.
    - C0-C8 checkpoint는 내부 owner seam, simulator build/test, AV1 -> HEVC tiny-fixture artifact proof까지 진행됐다.
    - C7f에서 TaptionEncoder AV1 MP4 fixture를 Taption의 `AV1HEVCTranscodingService`로 변환해 HEVC/hvc1 output artifact를 만들었다. 이는 cross-repo fixture proof이며 실기기/장기미디어 proof는 아니다.
    - C10에서 실기기 timeline log analyzer proof guard를 복구했다. 이 guard는 stale/launch-only/under-sampled 로그를 거절하지만, 실제 iPad proof 자체를 대체하지 않는다.
    - C11에서 SwiftVLC/libVLC software codec release gate audit를 추가했다. 현재 런타임 의존성은 감지되지만 app-visible notice, archive-size approval, App Store review-risk approval, real-device proof가 없으므로 release-ready가 아니다.
    - C12에서 실기기 timeline analyzer가 `display_fps`와 `observer_fps` 분리를 강제할 수 있게 됐다. 30fps 소스에서 120Hz 화면을 주장하려면 observer는 source FPS 이하이고 display는 120Hz임을 로그로 증명해야 한다.
    - C13에서 `audit_av1_current_path.py`가 현재 AV1 editor path를 HEVC compatibility transcode -> native AVPlayer editing으로 고정하고, 과거 direct-original-AV1 문구 부채를 거절한다.
    - C14에서 analyzer fixture가 playback 중 static cache rebuild churn과 SwiftUI publish churn을 예산 초과로 거절하는지 검증한다.
    - C15에서 `TimelineFrameXCoordinateCache` seam을 추가해 frame -> contentX 좌표를 active signature 기준으로 사전 계산할 수 있게 했다. 아직 live playback loop에는 연결하지 않았다.
    - C16에서 frame-to-X cache가 fractional render frame을 보간하고 content-space 좌표를 pixel quantize하지 않도록 parity test를 추가했다.
    - C17에서 `TimelineFrameXCoordinateCacheStore`를 추가해 같은 signature에서는 frame-to-X map을 재사용하고, zoom/frame/display-scale 변경 때만 rebuild하도록 했다.
    - C18에서 `TimelineViewportLayout.make`가 matching `TimelineFrameXCoordinateCache`를 geometry drift 없이 받을 수 있고 mismatched cache는 무시하도록 했다.
    - C19에서 `TimelineViewportCanvas`가 non-publishing frame-X cache owner를 보관하고 layout 생성에 cache를 전달하도록 live hookup했다.
    - C20에서 `timeline_frame_x_cache_rebuild` 로그와 `--max-playback-cache-rebuild-events` analyzer gate를 추가해 실기기에서 playback 중 frame-X map rebuild churn을 잡을 수 있게 했다.
    - C21에서 connected iPad/iPhone이 `unavailable`이고 최신 iCloud Taption log가 없어 real-device proof를 아직 완료할 수 없음을 기록했다.
    - C22에서 C19/C20 live hookup 이후 11-inch/13-inch simulator owner-suite와 generic iOS build를 통과시켰다. 이는 양쪽 iPad 크기에서 cache-fed layout 경로가 깨지지 않는다는 non-device proof이며, 실기기 120Hz/CPU/blur/jitter proof를 대체하지 않는다.
    - C23에서 기존 Poincare/Pasteur/Nash subagent 산출물과 Sentinel/Jammini direct-AV1 notes를 Dex가 `수정채택`/`보류`로 분류했다. 새 Hubble/Halley explorer 결과는 완료 후 별도 checkpoint에서 분류한다.
    - C24에서 Hubble/Halley explorer 결과를 `수정채택`으로 분류하고, 다음 non-device 실행 게이트를 C25 UI/UX drift guard와 C26 AV1/software-codec preflight로 확정했다.
    - C25에서 stale diamond UI test fixture를 붙은 자막 경계 전용 fixture로 수정했고, snap arrow/diamond, edit-mode keyboard retention, playback-boundary live text owner stability UI smoke를 11-inch/13-inch simulator에서 통과시켰다. 이는 simulator proof이며 실기기 proof를 대체하지 않는다.
    - C26에서 AV1 current-path guard, software-codec release-gate audit, Taption AV1 -> HEVC simulator artifact test, TaptionEncoder route truth checks를 통과시켰다. 단 software-codec gate는 현재 `open`이 정상이며 release-ready가 아니다.
    - C27에서 device timeline analyzer fixture rehearsal 10 tests를 통과시켰고, 연결된 iPad/iPhone은 여전히 `unavailable`, 최신 iCloud Taption log는 없음으로 확인했다.
    - C28에서 Open Source Notices Help에 SwiftVLC/libVLC AV1 compatibility conversion 고지를 추가해 `app_help_notice_present` gate를 닫았다. software-codec release-ready는 license/binary/App Store review/real-device gates 때문에 여전히 `open`이다.
    - C29에서 30초 AV1 source를 simulator에서 AV1 -> HEVC로 변환해 `hvc1`, 30초, 450-frame output artifact를 만들었다. 이는 non-device long-media rehearsal이며 실기기 thermal/performance/cancellation/retry proof는 아니다.
    - C30에서 C29 AV1 rehearsal을 `ios/Scripts/run_av1_hevc_rehearsal.sh`로 자동화했다. 이 runner는 simulator env를 fresh하게 쓰고 output artifact와 ffprobe facts를 함께 검증해 stale fixture proof를 막는다.
    - C31에서 runner strict mode를 추가해 rehearsal 중 fixture/output env가 없으면 repo-local fallback으로 통과하지 못하게 했다. C9 completion audit의 C7e-only long-media 문구도 C29/C30 상태에 맞게 갱신했다.
    - C32에서 timeline/playback owner-suite, analyzer fixture, generic iOS build를 한 번에 재실행하는 `ios/Scripts/run_nle_timeline_playback_rehearsal.sh`를 추가했다. 기본은 빠른 non-device gate이며 C25 UI drift는 `RUN_UI_DRIFT=1` 옵션으로 분리했다.
    - C33에서 real-device analyzer에 `--min-render-packet-samples`를 추가해 playback-only 로그가 timeline render packet producer evidence 없이 통과하지 못하게 했다.
    - C34에서 AV1 -> HEVC artifact proof가 `MediaCodecRouteOwner` route diagnostic contract까지 같은 테스트에서 확인하도록 강화됐다. 이는 non-device route contract proof이며 실기기 backend proof는 아니다.
    - C35에서 `ios/Scripts/run_nle_goal_protocol_preflight.sh`를 추가해 NLE 목표 문서 마커, sleep guard, Jammini canonical route, 핵심 proof script, generic iOS build를 한 번에 확인할 수 있게 했다.
    - C36에서 `RUN_UI_DRIFT=1` timeline/playback rehearsal과 AV1 route rehearsal을 함께 통과시켰다. stale trackpad UI smoke는 기존 force playhead movement seam을 실제 touch owner에 연결하고 현재 접근성 ID/방향 계약에 맞춰 복구했다.
    - C37에서 실기기 timeline analyzer에 `--expected-version`, `--expected-build`, expanded codec route execution/capability field gate를 추가했다.
    - C38에서 AV1 rehearsal runner가 git SHA, simulator target, strict env, source/output SHA256/size/mtime/ffprobe 로그를 manifest JSON으로 남기게 했다.
    - C39에서 `run_xcodebuild_quiet`가 sparse/empty Xcode 로그 옆에 exit status, git SHA, destination, selectors, timestamps를 담은 `.log.json` sidecar를 남기게 했다.
    - C40에서 timeline/playback rehearsal runner가 `suite_kind=focused_owner_suite`, `is_full_regression=false`, selector 목록을 담은 suite manifest를 남기게 했다.
    - C41에서 `docs/test_result.md` Current Verification Snapshot이 최신 `docs/NLE_C*.md` checkpoint를 가리키는지 확인하는 audit을 추가했다.
    - C42에서 software-codec release gate를 문서 문자열 marker가 아니라 `docs/evidence/software_codec_release_gate.json` 구조화 증거 파일로 판단하게 했다. 현재 gate는 `open`이 정상이다.
    - C43에서 `ios/Scripts/run_nle_goal_protocol_non_device_rehearsal.sh`를 추가해 preflight, timeline/playback rehearsal, AV1 rehearsal을 한 번에 실행하고 top-level manifest를 남기게 했다.
    - C44에서 `ios/Scripts/audit_nle_goal_completion.py`를 추가해 completion criteria를 `proved / partial / unproved`로 분류하고, 현재 run이 아직 `partial`임을 기계적으로 고정했다.
    - C45에서 `ios/Scripts/run_nle_real_device_proof_gate.py`를 추가해 current iPad/iCloud log가 생기면 strict analyzer proof manifest를 남기게 했다. 현재 manifest는 `status=unavailable`이 정상이다.
    - C46에서 completion audit이 active subtitle lookup을 문서 문자열이 아니라 `FrameClockSegmentIndex`, `PlaybackSubtitleSync`, `ContentViewModel.TimelineCache`, playback hot path, focused tests의 구조화 증거로 판정하게 했다. 해당 criterion은 `proved`이고 전체 NLE goal은 여전히 `partial`이다.
    - C47에서 Jammini/Codex support output 분류를 `docs/evidence/nle_agent_output_classification.json` 구조화 증거로 관리하게 했다. `agent-output-classification` criterion은 `proved`이고 전체 NLE goal은 여전히 `partial`이다.
    - C48에서 current `HEAD` 기준 full non-device rehearsal을 다시 실행했고, completion audit이 최신 full non-device manifest를 선택하게 했다. C43 stale manifest 경고는 사라졌고 전체 NLE goal은 여전히 `partial`이다.
    - C49에서 GOAL_PACKET owner seam을 `docs/evidence/nle_owner_seams.json` 구조화 증거로 관리하게 했다. `owners-explicit-seams` criterion은 `proved`이고 전체 NLE goal은 여전히 `partial`이다.
    - C50에서 real-device proof gate를 current `HEAD` 기준으로 재실행했고, completion audit이 최신 `*real-device-proof*manifest.json` 후보를 선택하게 했다. 현재 status는 `unavailable`이며 전체 NLE goal은 여전히 `partial`이다.
    - C51에서 current `HEAD` 기준 full non-device rehearsal을 다시 실행했고, `Anscombe` subagent 검토를 `수정채택`으로 분류했다. stale non-device manifest 경고는 제거됐지만 전체 NLE goal은 여전히 `partial`이다.
    - C52에서 AV1 -> HEVC artifact가 codec/container만 맞고 duration/frame을 잃어도 XCTest가 통과하던 구멍을 막았다. service는 frame contract 위반 출력을 reject하고 fallback하며, artifact test와 strict rehearsal이 `30.000000s / 450 frames`를 검증한다.
    - C53에서 SwiftVLC/libVLC release 관측 증거를 `docs/evidence/software_codec_release_observations.json`로 구조화했다. 이는 pin/license/artifact/source/help evidence일 뿐이고 release-ready approval은 아니며, software-codec gate는 여전히 `open`이다.
    - C54에서 release binary-size 관측 증거를 `docs/evidence/release_binary_size_observations.json`로 구조화하고, completion audit이 canonical software-codec release audit 결과를 직접 포함하게 했다. 선택된 export는 `01.00.17 (73)`이고 current project는 `01.00.15 (50)`이므로 approval이 아니다.
    - C55에서 final real-device proof gate가 current project `01.00.15 (50)`을 expected app version/build로 자동 고정하고 manifest에 기록하게 했다. 따라서 stale device log는 completion proof로 통과할 수 없다.
    - C56에서 current `HEAD` 기준 full non-device rehearsal을 다시 실행했고, `Jason` subagent 검토를 `수정채택`으로 분류했다. stale non-device manifest 경고는 제거됐지만 전체 NLE goal은 여전히 `partial`이다.
    - C57에서 current `HEAD` 기준 final real-device proof gate를 다시 실행했고, `Sartre` subagent 검토를 `수정채택`으로 분류했다. selected manifest는 current지만 `status=unavailable`이라 전체 NLE goal은 여전히 `partial`이다.
    - C58에서 non-device proof freshness를 scope-aware로 바꿨다. docs/checkpoint-only commit은 `compatible_non_runtime_changes`로 유지되고, runtime/test/project/fixture/proof-runner 변경이나 dirty/untracked relevant file은 stale non-device proof로 막는다. `Peirce` 검토는 `수정채택`했다.
    - C59에서 full non-device rehearsal manifest가 child proof file의 SHA-256/size를 기록하고, completion audit이 hash mismatch, missing metadata, size mismatch, recorded/top-level path disagreement를 stale proof로 보고하게 했다. `Helmholtz` 검토는 `수정채택`했다.
    - C60에서 software-codec release approval packet을 regenerated review material로 만들었다. `release_ready=false`, `release_approval=not_granted`, `release_gate_status=open`이 정상이며, owner/legal/binary-size/App Store/real-device gate는 여전히 열려 있다.
    - C61에서 final real-device proof gate가 5개 이상 playback/render samples, static/dynamic render evidence, CPU p95 <= 65, frame-drop/cache/SwiftUI publish counter evidence, zero dropped frames, zero playback cache rebuilds, zero high-frequency SwiftUI publish churn을 요구하게 했다.
    - C62에서 실기기 visual proof를 구조화했다. `docs/evidence/nle_real_device_visual_proof.json`는 current `HEAD`, real-device only, local non-simulator screenshot + analysis refs, SHA-256 metadata, reviewer refs, dirty proof-relevant file 없음, 그리고 segment fill/border, playhead tail, resize dashed preview, move guide, arrow/diamond handles, keyboard/focus edit mode 시나리오를 모두 통과해야 한다. `Chandrasekhar` 검토는 `수정채택`했다.
    - C63에서 connected iPad/iPhone available 상태를 확인했고 iPad current Debug build/install은 성공했다. 다만 launch는 iPad locked 상태로 거절되어 `audit_nle_device_launch_precondition.py` 결과가 `status=partial`, `launch_status=locked`다. Cicero 검토는 `수정채택`했으며, exact `device-launch.log` 자동 선택과 visual/UX criteria의 launch-precondition gating을 추가했다. 이는 runtime proof가 아니며 iPad unlock 후 재실행해야 한다.
    - C64에서 current `HEAD` 기준 final real-device proof gate를 재실행했다. `nle-c64-real-device-proof-refresh-manifest.json`는 `git_sha_matches_head=true`, `final_gate=true`, `expected_version=01.00.15`, `expected_build=50` 상태지만 `status=unavailable`이라 stale metadata 제거만 의미하고 behavior proof는 아니다. 이후 connected iPad build/install/launch precondition은 `status=proved`, `launch_status=launched`로 올라갔지만 iCloud `TaptionLogs`가 없어 runtime proof는 여전히 없다.
    - C65에서 iCloud 없이 connected iPad app-container에서 `latest.jsonl`/`input.jsonl`을 직접 수집했다. final analyzer는 `analysis_failed`: display 120Hz와 observer/source 30fps decoupling은 확인됐지만 CPU p95 99.1, cache rebuild 493, render packet sample 0, codec route evidence 없음, frame-drop counter evidence 없음, automation_session_id 없음으로 실패했다. completion audit은 이제 C65 `*real-device-log*manifest.json`을 선택한다. Locke 검토는 `수정채택`이며, C65는 로그 부재가 아니라 current 실기기 negative runtime evidence로 취급한다.
    - 현재 AV1 release path는 direct original-AV1 editor playback이 아니라 AV1 감지 후 HEVC compatibility output을 만들어 native AVPlayer editor path로 로드하는 방식이다.
  - 남은 일:
    1. connected iPad 로그와 스크린샷으로 source_fps/observer_fps 분리, CPU p95, 120Hz cadence, blur/jitter, keyboard churn, SwiftUI publish count, static cache rebuild count, owner-boundary trace, codec route trace를 검증
    2. restored C10/C12/C14 analyzer를 current real-iPad log에 적용해 launch-only/stale/under-sampled proof, display/observer cadence 혼동, cache rebuild/publish churn을 거절
    3. representative long-media AV1 source로 real-device AV1 -> HEVC route log, output artifact, thermal/performance, cancellation/retry behavior를 검증
    4. `ios/Scripts/audit_software_codec_release_gate.py --require-release-ready`가 통과하도록 license notice, binary size, App Store review-risk, real-device thermal/performance evidence를 실제 증거로 닫기
    5. `ios/Scripts/audit_av1_current_path.py --repo-root .`를 계속 통과시키고, direct original-AV1 editor playback을 되살릴 경우 별도 checkpoint로 분리하기
    6. C15-C22 frame-X cache seam/live-hookup simulator proof를 계속 유지하고, 이후 좌표/guide/UI 계약 변경이 생기면 01.00.15 playhead/segment/guide 동등성 테스트를 먼저 갱신하기
    7. C20 analyzer를 connected-iPad log에 적용해 playback tick마다 frame-X map이 rebuild되지 않는지 확인하기
    8. C19/C20 live hookup을 connected-iPad log로 검증하고, mismatch fallback 또는 playback rebuild churn이 실제 로그에서 발생하면 owner signature drift로 보고 조사하기
    9. software-codec release gate 중 license notice, binary size, App Store review-risk approval marker는 owner/legal/release approval 없이는 닫지 않기
    9a. C53 observation evidence를 approval evidence로 착각하지 않기. `--require-release-ready`는 실제 승인/실기기 proof 전까지 실패해야 정상이다.
    9b. C54 binary-size observation은 prior export/archive fact일 뿐이며 current release candidate 승인으로 쓰지 않기.
    9c. C55 이후 real-device proof는 current project expected version/build가 manifest에 있어야 하며, 다른 build log는 stale proof로 취급하기.
    9d. C56 이후 non-device proof는 current `HEAD` manifest freshness를 유지하되, 실기기 cadence/CPU/visual/keyboard proof로 보고하지 않기.
    9e. C57 이후 real-device proof는 current `HEAD` manifest freshness를 유지하되, `status=unavailable`은 absence proof로만 보고하기.
    9f. C58 이후 non-device proof는 `proof_scope_matches_head`, `proof_relevant_changes_since_manifest`, `dirty_proof_relevant_changes`를 함께 보고하기.
    9g. C59 이후 full non-device proof는 `proof_file_hashes_match`, `proof_file_hash_mismatches`, `proof_file_metadata_missing`, `proof_file_path_mismatches`를 함께 보고하기.
    9h. C60 이후 software-codec approval packet은 review material일 뿐이다. ignored/generated `docs/evidence/software_codec_release_approval_packet.json`의 `release_ready=false`, `release_approval=not_granted`, `release_gate_status=open`을 함께 보고하고, owner/legal/binary-size/App Store/real-device gate를 임의로 닫지 않기.
    9i. C61 이후 final real-device proof는 `--min-playback-samples 5`, `--min-render-packet-samples 5`, `--require-static-dynamic-render-evidence`, `--max-cpu-p95 65`, `--require-frame-drop-evidence`, `--max-frame-drop-count 0`, `--require-cache-rebuild-counter-evidence`, `--max-cache-rebuild-events 1`, `--max-playback-cache-rebuild-events 0`, `--require-swiftui-publish-counter-evidence`, `--max-swiftui-publish-events 0` 기준을 함께 보고하기. `status=unavailable`은 여전히 behavior proof가 아니다.
    9j. C62 이후 visual proof는 `ios/Scripts/audit_nle_real_device_visual_proof.py --require-pass`와 `docs/evidence/nle_real_device_visual_proof.json` 결과를 함께 보고하기. simulator screenshot, URL ref, hash 없는 local file, dirty proof-relevant tree, old build screenshot, reviewer 없는 screenshot은 blur-free/UX parity proof가 아니다.
    9k. C63 이후 device-precondition proof는 `ios/Scripts/audit_nle_device_launch_precondition.py` 결과를 함께 보고하기. `install_succeeded=true`여도 `launch_status=locked`이면 playback/visual/keyboard/CPU/120Hz/AV1 proof를 닫지 않기. 특히 `real-device-visual-proof`, `static-dynamic-layer-split`, `v010015-ui-ux-unchanged`는 launch precondition이 `proved`가 아니면 닫지 않기.
    9l. C64 이후 real-device final gate manifest는 currentness evidence로만 쓰기. `status=unavailable`이면 stale 경고는 줄일 수 있지만 `ipad-visual-cadence`, `real-device-display-observer-decoupling`, `real-device-cpu-frame-drop-improvement`를 닫지 않기. `launch_status=launched`도 install/launch precondition proof일 뿐 playback/visual/CPU proof가 아니다.
    9m. C65 이후 app-container 실기기 로그를 우선 proof source로 사용할 수 있다. `status=analysis_failed`는 negative proof이며 다음 구현은 CPU p95 99.1과 cache rebuild 493을 먼저 낮추고, render packet/frame-drop/codec route/session id evidence를 복구하는 데 집중하기. `analysis_failed`를 `unavailable`이나 `no log`로 축약하지 않기.
    10. iPad가 available 상태가 되면 즉시 설치/실행 또는 사용자가 올린 iCloud log를 C10/C12/C14/C20 analyzer로 검증하기
    10a. iPad가 unlocked 상태가 되면 `Scripts/install_connected_device.sh` 또는 `devicectl process launch`를 재실행하고, `audit_nle_device_launch_precondition.py --require-launched`를 먼저 통과시킨 뒤 final real-device proof gate와 visual proof manifest를 진행하기.
    11. representative long-media AV1 source로 real-device route log, output artifact, thermal/performance/cancellation/retry behavior 검증하기
  - owner focus:
    - `implementation_plan.md`
    - `optimize.md`
    - `ios/Taption/UI/Release/ContentViewModel+Playback.swift`
    - `ios/Taption/UX/Release/PlaybackRefreshClock.swift`
    - `ios/Taption/UX/Release/TimelineViewportState.swift`
    - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
    - `ios/Taption/UI/Release/SegmentTimelineBlockView.swift`
    - `ios/Taption/UI/Release/SegmentTimelineChromeStyleResolver.swift`
    - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
    - `ios/Taption/UX/Release/SubtitleBoundaryDragging.swift`
    - `ios/Taption/Core/Release/Media/AV1ReaderWriterHEVCTranscoder.swift`
    - `/Users/u_mo_c/Documents/taption_encoder/TaptionEncoder/Core/Codecs/*`
    - `/Users/u_mo_c/Documents/taption_encoder/TaptionEncoder/Core/MediaInspection/MediaInspector.swift`

### P0. First Release Ship Blockers

- `release monetization proof`
  - 목적:
    - free path 광고 정책과 paid path 광고 제거 정책을 release 기준으로 증명한다.
    - same Apple account iPad purchase / restore proof를 current gate로 유지한다.
  - 현재 상태:
    - 코드/문서/focused tests는 대체로 정리되어 있다.
    - real-device purchase / restore proof와 live AdMob serving proof는 여전히 weak evidence다.
  - 남은 일:
    1. connected iPad 기준 purchase / restore current-gate proof
    2. free banner / paid hidden-banner physical evidence 정리
    3. no-fill / review-pending / code-path 문제를 최종 분리
  - owner focus:
    - `ios/Taption/Core/Common/Monetization/*`
    - `ios/Taption/UI/Release/AdMobHomeBannerView.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`
    - `ios/Reports/ReleaseGates/premium_cross_device_purchase_restore_2026-06-02.md`

- `edit-mode stabilization watchlist`
  - 목적:
    - 01.00.13에서 닫은 키보드/포커스/덮치기 팝업/재생 동기화 경로가 실제 iPad에서 계속 같은 패턴으로 유지되는지 추적한다.
  - 현재 상태:
    - boundary drag keyboard preservation, playhead-driven edit cursor sync, overwrite popup placement, playback stop focus restoration을 01.00.13 release truth로 묶었다.
    - 관련 lesson과 automation log contract는 `docs/lesson_n_learned.md`, `docs/AUTOMATION_LOGGING.md`, `docs/test_result.md`에 정리한다.
  - 남은 일:
    1. owner가 새 iPad 로그/영상으로 재현을 보고하면 최신 `ios/Reports/Automation/*-input.jsonl`을 source of truth로 분석
    2. keyboard hide / popup / playback hitch는 서로 다른 owner로 나눠 패치
    3. build/install 성공을 behavior proof로 과장하지 않기
  - owner focus:
    - `ios/Taption/UI/Release/EditorCanvasView.swift`
    - `ios/Taption/UI/Release/EditorCanvasView+Keyboard.swift`
    - `ios/Taption/UI/Release/EditorCanvasView+SubtitleEditorEditMode.swift`
    - `ios/Taption/UI/Release/TouchWidgetPopupViews.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/UX/Release/SubtitleFrameTrackGestureManager+Drag.swift`

- `release closeout residual`
  - 목적:
    - 01.00.17 이후 남은 App Store / TestFlight / device proof 상태를 분리해 관리한다.
  - 현재 상태:
    - local version/build truth, release note, and TestFlight upload proof are synchronized to 01.00.17 (73).
    - optional connected iPad behavior proof는 별도 증거로 분리한다.
    - App Store Connect의 심사 제출/메타데이터/monetization proof는 별도 owner gate다.
  - 남은 일:
    1. App Store metadata / screenshots / privacy / monetization evidence 최종 점검
    2. WebRTC/libfvad BSD/PATENTS notice가 Help/legal notice surface에 노출되는지 확인
    3. 다음 release가 필요하면 build number만 증가시키고 `cd ios && Scripts/validate_version.sh`와 release checkpoint test를 같이 갱신
    4. release docs는 `docs/releases/RELEASE_v*.md`에만 상세 보관
  - owner focus:
    - `ios/Taption/Core/Common/AppVersion.swift`
    - `ios/taption.xcodeproj/project.pbxproj`
    - `ios/Taption/Info.plist`
    - `docs/releases/`
    - `docs/test_result.md`

### P1. Release-Adjacent But Not Launch Blockers

- `first-release feature gating / internal-vs-release surface`
  - 목적:
    - 첫 릴리즈 포함 / 제외 / 보류 기능을 runtime surface 기준으로 확정한다.
    - internal build와 release build가 서로 오염되지 않게 한다.
  - 남은 일:
    1. hidden / disabled / upsell surface proof 정리
    2. Help / App Store / popup wording 충돌 재점검
    3. `Settings > Internal` 기준과 release surface 기준 대조
  - owner focus:
    - `ios/Taption/Core/Common/Monetization/*`
    - `ios/Taption/UI/Release/ContentViewModel.swift`
    - `ios/Taption/UI/Release/EditorCanvasView.swift`
    - `ios/Taption/Core/Common/Help/HelpContent.swift`
    - `ios/Taption/Core/Common/AppStore/AppStoreProductPageCopy.swift`

- `Luma / FCPXML / VLLO / advanced export`
  - 목적:
    - 첫 릴리즈를 흔들지 않도록 post-release 또는 gated backlog로 남긴다.
  - 남은 일:
    1. release 이후 reopen 순서 유지
    2. owner boundary와 proof order만 보존
    3. Help/App Store public copy에 beta export 기능을 섞지 않기
  - owner focus:
    - `ios/Taption/Core/Export/*`
    - `ios/Taption/UI/Common/SharedEditorViews.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`

### P2. Post-Release Next Roadmap

- `shared portrait/iPhone strategy`
  - roadmap priority:
    1. `iPad portrait integrated edit mode refinement`
    2. `iPhone support`
  - 기본 원칙:
    - `same core, different frame assembly`
    - `iPad portrait integrated edit mode`를 첫 적용 surface로 사용하고, 같은 frame system을 iPhone portrait에 재사용
  - 남은 일:
    1. iPad portrait integrated edit mode 실기기/스크린샷 proof
    2. shared widget spec 보강
    3. iPhone portrait reuse
    4. portrait bottom-safe-area / keyboard flow refinement
  - owner focus:
    - `ios/Taption/UX/Common/EditorWidgetLayout.swift`
    - `ios/Taption/UI/Release/EditorCanvasView.swift`
    - `ios/Taption/UI/Release/TimelineViewportCanvas.swift`
    - `ios/Taption/UI/Release/VideoTimelinePanels.swift`
    - `ios/Taption/ContentView.swift`
    - `ios/Taption/UI/Common/SharedEditorViews.swift`
    - `ios/Taption/UI/Release/Pad/PadBottomMenuBarView.swift`
    - `ios/Taption/UI/Release/Phone/PhoneBottomMenuBarView.swift`
    - `ios/Taption/Core/Common/Utilities/TaptionOrientationPolicy.swift`

- `Mozilla RNNoise audio noise reduction integration`
  - 목적:
    - 저장된 비디오 파일의 오디오 소음 제거 기능을 post-release 기능으로 검토한다.
  - 남은 일:
    1. RNNoise C source/model licensing 확인
    2. Objective-C bridge 및 Swift wrapper 설계
    3. `AVAssetReader` / `AVAssetWriter` 파이프라인 proof
    4. export UI toggle은 release surface와 premium gating 검토 후 결정
  - owner focus:
    - `ios/Taption/Core/Audio/*`
    - `ios/Taption/UI/Release/SubtitleStylePanelView.swift`
    - `ios/Taption/UI/Release/ContentViewModel.swift`

- `on-device Whisper / WhisperKit auto-caption roadmap`
  - 목적:
    - iPad/iPhone에서 비디오 오디오를 외부 서버로 보내지 않고 로컬 Whisper 계열 모델로 자동 자막을 생성할 수 있는지 검토한다.
    - Apple Speech 기반 auto-caption과 별도로, WhisperKit / whisper.cpp 기반 고품질 로컬 STT 경로를 post-release 기능 후보로 관리한다.
  - 현재 판단:
    - Taption의 Swift/iOS 앱 구조에서는 `WhisperKit` / Argmax OSS Swift가 1순위 PoC 후보이고, `whisper.cpp`는 제어권이 더 큰 2순위 후보다.
    - 모델을 외부에서 다운로드하는 방식은 통과 가능성이 있지만, App Review Guideline 2.5.2 관점에서 모델 파일이 실행 코드가 아닌 고정 ML resource임을 명확히 해야 한다.
    - 심사 리스크를 낮추려면 Hugging Face latest 직접 다운로드보다 고정 버전 manifest, checksum 검증, 앱 컨테이너 저장, Apple-hosted Background Assets 또는 자체 고정 URL을 우선 검토한다.
    - user audio/video/subtitle data를 third-party AI service로 전송하지 않는 local-only privacy contract를 App Privacy / Review Notes / in-app copy와 일치시켜야 한다.
  - 남은 일:
    1. WhisperKit, whisper.cpp, Apple SpeechAnalyzer/SFSpeechRecognizer local path를 정확도/속도/앱크기/심사 리스크 기준으로 비교
    2. `DeviceResourceManager`와 `docs/COMPATIBLE_DEVICES.md` 기준으로 iPad/iPhone 모델별 recommended model size 정책 작성
    3. `tiny` / `base` / `small` / `large-v3-v20240930_626MB` 실기기 로드 시간, 메모리, thermal, battery proof 수집
    4. 외부 모델 배포 방식을 App Store 심사에 안전한 resource contract로 설계하고 checksum / rollback / partial-download repair 정책 추가
    5. Review Notes 초안 작성: downloaded model is an on-device ML resource, not executable code; transcription is local-only
    6. Apple Speech auto-caption beta와 Whisper local auto-caption의 premium gating, Help, Privacy copy 충돌 여부 검토
  - owner focus:
    - `ios/Taption/Core/Release/Speech/*`
    - `ios/Taption/Core/Common/Privacy/PrivacyPermissionCopy.swift`
    - `ios/Taption/Core/Common/Utilities/DeviceResourceManager.swift`
    - `ios/Taption/Core/Common/Monetization/MonetizationState.swift`
    - `ios/Taption/UI/Release/ContentViewModel+Import.swift`
    - `ios/Taption/UI/Release/ContentViewModel+MediaOpen.swift`
    - `docs/COMPATIBLE_DEVICES.md`
    - `docs/VALIDATION.md`

- `mobile cut-boundary snap for subtitle boundary drag`
  - 목적:
    - 여러 컷을 하나로 이어붙인 영상에서 자막 시작/끝 경계 드래그가 컷 경계에 정확히 스냅되도록 한다.
    - iPhone/iPad에서는 데스크탑의 dense optical flow 기반 실시간 탐지 대신 가벼운 후보 인덱스 기반 스냅을 우선한다.
  - 현재 판단:
    - 1순위는 export/project/sidecar의 exact stitched cut boundary metadata를 읽어 `cut_exact` 스냅 후보로 재사용하는 것이다.
    - sidecar가 없는 일반 영상은 import/open 직후 저해상도 비동기 pre-scan으로 `cut_detected` 후보만 만들고, 드래그 중에는 영상 분석 없이 기존 boundary snap 후보 조회만 수행한다.
    - 현재 iOS 스냅 owner는 `SubtitleBoundarySnapCandidate` / `SubtitleBoundarySnapping` 경로이므로 새 기능은 컷 후보를 같은 후보 배열에 주입하는 방향으로 설계한다.
  - 남은 일:
    1. 데스크탑 roughcut `stitched_cut_boundaries` / render-plan sidecar 포맷을 iOS import 가능 payload로 정리
    2. Taption project/subtitle import 경로에서 exact cut-boundary 후보 저장 구조 설계
    3. `cut_exact` / `cut_detected` candidate kind, priority, threshold 정책 추가
    4. sidecar 없는 영상용 low-resolution background pre-scan prototype 작성
    5. boundary drag 중 decode/analysis가 발생하지 않는지 focused performance proof
  - owner focus:
    - `ios/Taption/UX/Release/SubtitleBoundarySnapping.swift`
    - `ios/Taption/UX/Release/SubtitleBoundaryAdjustment+Common.swift`
    - `ios/Taption/UI/Release/ContentViewModel+SubtitleDrag.swift`
    - `ios/Taption/Core/Files/*`
    - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/roughcut/edl_generator.py`
    - `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/roughcut/renderer_skeleton.py`

## 우선순위 기준

- 1순위: first public release를 닫는 실기기/계정/심사 증거
- 2순위: release surface와 internal surface의 gating 안정화
- 3순위: edit-mode watchlist의 실제 iPad 로그 기반 회귀 대응
- 4순위: iPad portrait refinement와 iPhone shared architecture
- 5순위: Luma / VLLO / FCPXML / advanced export 재오픈
