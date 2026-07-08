# [KPD → Dex] 편집 transport 가위 버튼(완성) + 리사이즈 재생-메뉴 추종(진단)

- 오너 요청 2건. 운영 모델: KPD 구현 / Dex reviewer·device proof·land.
- branch: `kpd/editor-scissors-and-player-menu-follow` (base main, Part 2 = 4 commit building).
- device visual/touch proof는 Dex(오너 iPad). KPD는 화면을 못 봄.

## Part 2 — 가위 버튼 (✅ 완성, land + device proof 대상)

재생버튼 왼쪽 scissors 버튼: 플레이헤드에서 **클립 분할(기본)** 또는 **자막 슬라이스**, 설정으로 택1, 대상 없으면 dim.

| commit | 내용 | 검증 |
|---|---|---|
| `2b4d87510` | `EditorPlayheadSliceActionPolicy`(결정 로직) | 6 tests OK |
| `0b2c5e4ee` | `EditorInterfaceSettings.playheadSliceAction` 영속(기본 `.clip`, TimelineSliceEditTarget에 Codable 추가) | build OK |
| `7831c9f62` | scissors 버튼 + `performPlayheadSlice`/`playheadSliceEnabled` + Pad/Phone/Shared/Landscape transport 배선 | build OK |
| `cea8bf0cf` | 설정 토글 "Scissors Button Action: Clip Cut / Subtitle Slice" | build OK |

- 동작: `FooterVideoTransportControlsView`(공유)에 scissors 추가 → 4 transport 사이트 전부 반영.
  `EditorCanvasView+Actions.performPlayheadSlice`가 clip=`requestNLEClipSplitFromPlayhead`, subtitle=`requestSubtitleSplit`(draft) 재사용. 새 모델 액션 없음.
- Dex 재검증: `xcodebuild build`(sim) BUILD SUCCEEDED, `EditorPlayheadSliceActionPolicyTests` 6 green. device: 실기기에서 버튼 위치/dim/실제 컷 시각 확인.

## Part 1 — 편집모드 비디오 리사이즈 시 재생 메뉴 좌우 추종 (진단 완료, Dex 구현)

오너 확정: **편집모드 = landscape 좌우 레이아웃, 재생 메뉴가 비디오 가로 리사이즈를 X로 따라와야 함(좌우 이동만).** 현재는 비디오 키우면 재생 메뉴가 덮임.

- 재생 메뉴 = `.mainPlayback` 위젯 = `EditorCanvasView+LandscapeEditingFrames.landscapeEditingMainPlaybackFrameView`(line 100, 271) = `FooterVideoTransportControlsView`.
- "ㄴ" 핸들 = `EditorLayoutEditingBottomLeftHandleView`(코너 드래그, 좌우 리사이즈) → `activeLandscapeEditingVideoStartX` 갱신.

**근본 원인**: 편집모드 레이아웃 `EditorWidgetLayout+KeyboardEditing.keyboardEditingFrames`(landscape density 분기)는 비디오 리사이즈를 추종하는 `landscapeControlColumnMinX`(= `videoPlayerFrame.minX − landscapeControlColumnWidth`, line 154)를 계산하지만, **반환 frame dict에 `.mainPlayback` frame을 넣지 않는다**(line 182–213은 subtitleEditor/videoPlayer/waveform/subtitleSegments/bottomMenu만). → transport가 비디오-커플드 X를 못 받아 리사이즈를 안 따라가고 덮임.

**수정 방향(Dex, device-visual)**: landscape density 분기에서 `.mainPlayback` frame을 반환하되
- `x = landscapeControlColumnMinX` (비디오 좌측 edge − 컬럼폭, 리사이즈 추종)
- `width = landscapeControlColumnWidth`
- Y/height는 **화면을 봐야 확정** (컨트롤 컬럼 세로 범위: `topPanelY`~`bottomMenuY` 사이 어디에 배치할지 = device 확인 필요).
그리고 `LandscapeEditingFrames`가 `.mainPlayback` 위젯을 그 frame으로 렌더하도록 정합.

**KPD가 device 없이 못 가는 이유**: landscape 편집 레이아웃 owner 파일 변경 + 정확한 Y/height는 실기기 화면 관찰 필요. blind 수치 변경은 레이아웃 파손 위험(AGENTS.md UI 관찰 원칙). KPD device 접근은 error 1011로 차단됨.

## 인계
- Part 2: 리뷰 → land → device proof.
- Part 1: 위 진단으로 `.mainPlayback` frame 추가 구현 + 오너 iPad 화면으로 X-추종/Y-height 확정. 필요 시 오너가 Y/height 확정하면 KPD가 초안 작성 가능(단 검증은 device).
