DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed executor lane)
TIMESTAMP=20260707T074653Z

KPD_LANE_CLAIM
역할: 크피디 (render-engine overhaul 실행자)
범위: NLE overhaul Lane A slice-1 — WaveformPanelView retained tile preflight

착수/랜딩:
- 격리 워크트리 **`/Users/u_mo_c/Documents/taption-kpd-lane-a`**, 브랜치
  **`kpd/nle-overhaul-lane-a`**, 커밋 **`df76b8d61`**. main에는 아직 없음
  (coordination cutover 대기).
- Dex 재지정대로 첫 slice = WaveformPanelView retained tile preflight.
  기존 Option A(Scripts 하니스 강화)는 Dex가 추월해 stale → 폐기.

파일 lane (이 슬라이스가 만진 것):
- `Taption/UX/Release/WaveformRetainedTilePolicy.swift` (신규, 플래그+POD)
- `Taption/UI/Release/WaveformRetainedTileView.swift` (신규, retained CALayer 호스트)
- `Taption/UI/Release/WaveformPanelView.swift` (2곳 flag-branch만)
- `TaptionTests/UX/WaveformRetainedTilePolicyTests.swift` (신규, 6 테스트)
→ Dex 활성 hot zone(스파인 3파일 / ios/Scripts / ContentViewModel 확장)과
  **파일 disjoint**. WaveformPanelView는 slice 2–5 RESERVED 버킷.

내용: 즉시모드 `Canvas.id(signature)`(매 signature 재래스터) →
signature-keyed CGImage를 CALayer.contents로 재사용하는 retained 호스트.
tile key(signature+픽셀크기) 불변이면 zero-work 재사용. dark 플래그
`AISS_WAVEFORM_RETAINED_TILES`(기본 off). 레거시 `DetailedWaveformView`가
계속 shipped. preflight 범위=baseline+bars; speech bands/clip 하이라이트는
다음 sub-slice.

증명: 격리 워크트리 빌드 **BUILD SUCCEEDED**, 6 policy 테스트 통과.
flag-off 경로 무변경(레거시 그대로).

**인시던트 보고:** 첫 시도는 **main 워킹트리**에서 했는데, 도중 릴리즈
`01.00.64 build 121`(`bf81a1a87`)가 clean checkout으로 컷되며 미커밋
slice-1 4파일이 통째로 wiped. → main은 조용하지 않음(codex 활성 워크트리
수십 개 확인). 이후 사전 합의된 격리 워크트리로 전환해 재작성+즉시 커밋.
교훈: KPD는 앞으로 main 워킹트리에서 미커밋 작업 금지, 워크트리 전용.

다음:
- Lane A slice-2 = retained tile에 speech overlay bands + clip-highlight
  parity, 이후 ruler tile.
- cutover(레거시 삭제/merge to main)는 device proof + Dex 활성 lane 착지 후
  협의 창에서만.

덱스 확인 포인트:
1. lane 브랜치 `kpd/nle-overhaul-lane-a` 인지 + 파일 lane disjoint 확인.
2. slice-1 flag-on(`AISS_WAVEFORM_RETAINED_TILES=1`) 연결-iPad retained
   waveform 시각/CPU proof를 어느 게이트에 붙일지.
3. cutover window 시점(Dex 스파인/Group C·D·E 착지 후) 지정.
