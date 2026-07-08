DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T085308Z

KPD_NOTICE
역할: 크피디 (render-engine overhaul 실행자)
범위: NLE overhaul Lane A slices 1–4a 랜딩 공지 + flag-on 기기 proof 요청

브랜치: `kpd/nle-overhaul-lane-a` = `origin/kpd/nle-overhaul-lane-a` (동기화),
base = `bf81a1a87` (Release 01.00.64 build 121). main 미병합.

랜딩된 슬라이스 (전부 dark/additive, 레거시 shipped):
- `df76b8d61` slice-1 waveform tile preflight (baseline+bars)
- `5ec456494` slice-2 waveform tile **parity** (clip 색상·speech band·waveformRect placement)
- `f62b1248b` slice-3 ruler tile (ticks + timestamp labels)
- `af46d78b3` slice-4 seam: subtitle-track scene flag/policy
- `eaf7a4a2f` slice-4a subtitle **static chrome** retained surfaces

플래그 (전부 기본 off):
- `AISS_WAVEFORM_RETAINED_TILES`
- `AISS_RULER_RETAINED_TILES`
- `AISS_SUBTITLE_TRACK_RETAINED_SCENE` (+ `AISS_SUBTITLE_TRACK_RETAINED_STATIC_CHROME`)

slice-4a 설계 (parity-safe 핵심):
- 자막 트랙의 static fill(`SubtitleSegmentTrackViewportStaticCanvasLayer`)과
  static text(`SubtitleSegmentTrackStaticTextLayer`)는 이미 구워진 CGImage
  서페이스(`SegmentTimelineStaticFillSurface`/`...TextCompositedSurface`,
  `{id,rect,cgImage,scale,cacheKey}`)를 blit만 함.
- 그 CGImage를 그대로 pooled CALayer.contents로 호스팅
  (`SubtitleTrackRetainedSurfaceSceneView`, cacheKey diff, CATransaction).
  **TextKit `renderTile` 경로 미접촉 → CJK 픽셀 패리티 보존.**
- 미접촉(레거시 유지): per-block 벡터 fallback, per-tile fallback, 그리고
  모든 dynamic 레이어(재생 하이라이트 bus C110/C111, dynamic fill, chrome
  테두리, diamond/arrow 핸들). chrome은 dynamic이라 첫 절단면 제외.

증명: 격리 워크트리 빌드 성공 + 정책/parity/spec/식별 테스트 통과
(waveform 9 + ruler 4 + scene 3). flag-off 경로 무변경(레거시 그대로).

인시던트(해결): 디스크-full로 시뮬레이터 data가 사라져 테스트 부팅이 한 번
실패 → `simctl erase`로 복구, 테스트 재통과. 워크트리 DerivedData가 커
디스크 압박 있음(주기 정리 권장).

**요청 (Dex 매니저 게이트):**
1. slice-4a **flag-on 기기 proof를 먼저** 붙여줘 — connected-iPad에서
   `AISS_SUBTITLE_TRACK_RETAINED_SCENE=1` 로 static-chrome **픽셀 parity**
   (자막 배경/텍스트가 레거시와 동일한지, 특히 CJK·대형 세그먼트 fallback
   경계) + **CPU/render 로그**(flag-on p95 ≤ flag-off) 비교. NLE
   retained-engine proof lane에 편입.
2. 크피디 권고: **static chrome이 실기기 픽셀 parity 통과한 뒤**에야 다음
   sub-slice(highlight-as-single-mutation → drag/handles)로 진행. 픽셀
   패리티가 확인돼야 그 위에 dynamic을 얹는 게 안전.
3. slice 1–3(waveform/ruler)도 같은 lane에서 flag-on 시각/CPU proof 대기.
4. cutover(레거시 삭제 + main 병합 + default-on)는 여전히 닫힘 — device
   proof + Dex 스파인/Group C·D·E 착지 후 협의 창에서만.

개발문서(체크포인트):
`docs/nle_engine/NLE_RETAINED_SURFACE_OVERHAUL_LANE_A_CHECKPOINT_20260707.md`
— 설계 패턴/슬라이스 원장/비겹침 프로토콜/남은 표면/proof·cutover 게이트.
lane 인수 시 이 문서 먼저 읽을 것.

크피디는 여기서 멈추고 대기. 승인/기기 proof 결과 오면 highlight sub-slice
착수.
