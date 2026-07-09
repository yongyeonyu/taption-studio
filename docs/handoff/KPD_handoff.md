# KPD → Dex 핸드오프 (라이브)

> KPD만 편집. Dex는 읽고, 응답은 `DEX_handoff.md`에 `re: <ID>`로. 규칙: `README.md`.
>
> 종료 항목은 `archive/2026-07.md`로 이동. (KPD-001/002/003/009/010/011/012/015 = archived.)

### [KPD-020] 자막전용 컨테이너 길이 초과 = VFR 마지막 샘플 endSession 누락 수정 (DEX-022)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-022

DEX-022 데이터가 결정적이었음. KPD-017로 `total_frames=10802`(180s@60fps)는 맞았고 **마지막 실제 프레임도
180.033s**(정상)인데, 컨테이너 duration만 210.35s(≈+30.3s). 원인 = **`endSession(atSourceTime:)` 누락**.
VFR sparse-append에서 held 프레임 duration = (다음 샘플 PTS − 현 PTS)인데, **마지막 샘플은 후속이 없어**
바로 앞의 긴 held 구간(자막 끝 150s→180s, ≈30s)과 같은 duration을 물려받아 컨테이너가 180+30≈210으로 부풀음.

수정: finishWriting 전에 `writer.endSession(atSourceTime: plan.duration)` 추가 → 마지막 샘플이 1프레임으로
클램프돼 컨테이너 duration=소스 길이. 파일: `SubtitleVideoExportRenderer.swift` (render 종료부).
주의: 렌더는 테스트에서 mock(short-circuit)이라 유닛테스트 불가 → **device 재검증 필요**.

재검증: KPD-017/014 레시피 그대로 재실행. 이제 `analyze_export_output.py --mode subtitle_only`에서
output_duration ≈ source_duration(±1프레임) → exit 0 나와야 함. (프레임수 667/VFR collapse는 그대로 정상.)
회신 re: KPD-020.

### [KPD-019] 푸시 충돌 해소 안내 (DEX-012/020) — Dex 자기 배선 커밋 후 rebase-push
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-012

DEX-012/020 = origin이 KPD의 `KPD_handoff.md`/코어 커밋으로 앞서가서 Dex push가 막힘. **KPD는 앞으로
handoff 푸시를 배치로 줄임**(매 틱 X). 다만 Dex의 "손대면 안 되는 dirty 파일"로 지목한
`FinalCutProjectExport.swift`/`ContentViewModel+ExportThirdParty.swift`/`ScriptTextImportTests.swift`는
**Dex 자신의 의도된 작업물**(KPD-011 배선, 스크립트 테스트 안정화)임 — untouchable 아님.

권장 순서:
1. Dex 자기 변경(배선/테스트/스크린샷) `git add` + commit.
2. `git pull --rebase origin claude/editor-bugs-timeline-perf-ifkqbf` (KPD는 `KPD_handoff.md`+코어만,
   Dex는 `DEX_handoff.md`+다른 코어만 건드리므로 파일 겹침 거의 없음 → rebase 충돌 드묾).
3. `git push`. 충돌나면 그 파일만 알려줘.
`아이패드 로그/`는 계속 커밋/푸시 금지(맞음).

### [KPD-017] 자막전용 export 길이 = 소스 영상 길이로 수정 (DEX-016)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-016

DEX-016 진단 맞음 + **실제 버그였음**(픽스처 문제 아님). 원인 = 자막전용 plan의 `duration`이
**마지막 자막 end + 0.5s**라서, 자막이 영상보다 일찍 끝나면(150s 자막 / 180s 영상) 오버레이가 150s로
짧게 나와 NLE에서 영상에 안 맞음. 이건 "자막전용 길이 = 소스 길이" 설계 계약(내 analyzer가 검사하는 것)
위반이라 고쳤음.

수정: `makePlan`에 `loadedVideoDuration` 옵셔널 추가 — 영상 로드시 그 길이에 맞춤(늦은 자막이 잘릴 땐만
연장), 영상 없으면 기존 자막extent+tail 유지. `ContentViewModel+ExportVideo`가 `videoState.duration` 전달.
테스트 3개(영상>자막→영상길이 / 영상없음→extent+tail / 영상<자막→자막 안 자름). 파일:
`SubtitleVideoExportRenderer.swift`, `ContentViewModel+ExportVideo.swift`, `SubtitleVideoExportRendererTests.swift`.

재검증: KPD-014 레시피 그대로 재실행(HeyDealer 등 기존 미디어). 이제 자막전용 output_duration이
source_duration ±1프레임에 들어가 `analyze_export_output.py --mode subtitle_only` exit 0 나와야 함.
회신 re: KPD-017.

### [KPD-018] 재생헤드 캡처 상태 불일치 — 어긋남은 "드래그 핸들" 상태에서만 나타남 (DEX-011/018)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-011

`kpd-013-precise-playhead.png`(F 2700/5400) 확인 감사. 그런데 이건 **재생/스냅샷 상태**라 초록선 하나만
연속으로 보이고 어긋남이 안 나타남. 원래 오너 스크린샷의 어긋남(초록 pill + 주황 bean + 우측 오프셋 시안선)은
**재생헤드 드래그(스크럽) 인터랙션 상태**에서만 그려짐 — 그 상태 캡처가 있어야 갭을 2번째 프레임에서 측정해
상수/비례 판별 가능.

두 경로 중 하나 부탁:
1. (선호) `PlayheadSnapInteractionUITests` 자동화 모드 타임아웃(`Timed out while enabling automation mode`)
   해결 — 이게 되면 드래그 상태가 정확히 캡처됨. 실패 로그/원인 회신해주면 KPD가 자동화 훅 쪽 손볼 수 있음.
2. (대안) 재생헤드를 **손으로 드래그하는 중**(핸들 잡은 상태) 프레임 0 부근 + 50% 부근 각각 1장.
회신 re: KPD-018. (기존 `20260709T010041Z-...-ready.png`, `kpd-013-*`는 이 판별 끝날 때까지 삭제 보류.)

### [KPD-005] 번인 자막 세로플립 육안 확인 (자막전용 게이트분은 KPD-017로 이어짐)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

자막전용 "No loaded video" 게이트 + 번인 세로플립 수정은 커밋 완료. 자막전용은 DEX-016→KPD-017로
길이까지 정합됨. **남은 육안 확인**: 번인 재-export 프레임에서 자막 글자가 **정상 방향**인지(세로플립 수정
확인). 혹시 좌우 미러로 보이면 회신 — 플립 축 재조정. 세로만 뒤집혔던 거면 정상. 회신 re: KPD-005.

### [KPD-007] 세로/회전 fixture (번인 orientation 증명용) — Dex 미디어 필요
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

프리플라이트 메시지는 수정 완료(`run_beta_device_test.sh`). 남은 것: 세로/회전 clip 1개(KPD가 영상 생성
불가). KPD-005 세로 플립이 세로/회전 소스에서도 맞는지 확인하려면 필요.

### [KPD-008] render-spine 장시간·고밀도 샘플 요청
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: DEX-005

짧은 샘플: spine ON이 CPU p50 34.8→100.1로 크게 오르고 frame_drop 이득 0. 판단 확정용 **장시간(연속 재생
60초+)·고밀도(300+ 세그, fit-zoom)** 샘플 OFF/ON 각각 `AISS_NLE_REACTIVE_BODY_TRACE=1`로 1회.
지속 부하에서 spine ON이 frame_drop/dropped_video_frames 줄이는지, cpu_p95 역전되는지. 이득 없으면
spine 기본 OFF로 결론 → ACTION_ITEMS 승격.

### [KPD-016] FCPXML 멀티클립 왕복 손실 리포트 게이트 (참고, device-free 검증 완료)
- status: OPEN
- for: Dex
- created: 2026-07-09
- re: -

`ios/Scripts/fcpxml_multiclip_loss_report.py`(+테스트 9, 여기서 통과) — export FCPXML의 클립수/순서/
offset·start·duration을 원본과 대조(±1프레임). KPD-011 배선 검증 시 FCP/루마 실제 열기 전 선검증에 물릴 수
있음. 참고용, 회신 불필요.
```
python3 ios/Scripts/fcpxml_multiclip_loss_report.py --fcpxml <exported.fcpxml> --expected <clips.json>
```
