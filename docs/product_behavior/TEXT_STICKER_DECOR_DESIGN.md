# Text stickers and decoration (`FEAT-034`, `TXTDCR1205`)

Status 2026-12-13: in the app (`TXTDCR1205`, 2026-12-08) and reached from the
Emoticon Canvas (`EMOCNV1209`, PR #55), which replaced the 꾸미기 tab described
below; since `EMOSEG1213` the canvas is one emoticon row under the subtitle
segments plus an emoticon lane inside the global canvas box. Not yet proved on a device. This file is
the contract the implementation follows; `ACTION_ITEMS.md` (`FEAT-034`) carries
the open work and gates.

## What the owner decided (2026-12-05)

1. One shared package serves FINALiER and BOKKI Editor.
2. Stages 1 to 3 are built together, handwriting included.
3. The bundled emoji sticker art is Fluent Emoji (MIT).
4. The entry point is the Emoticon Canvas (이모티콘 캔버스), a row directly under
   the global canvas (owner, 2026-12-09, `EMOCNV1209`; it replaces the tab in
   the subtitle style panel). Each item is a bar on the global canvas's time
   axis, overlapping items stack in lanes, and the kind is told apart by
   [Superseded 2026-12-13, `EMOSEG1213`: the bars are in ONE emoticon segment
   row directly under the subtitle segments, on the zoomed timeline's time
   axis; items that overlap in time overlap in that row, the front item
   (larger layer, then later in the document, the selected item on top) drawn
   last and taking the touch. A thin read-only emoticon lane inside the global
   canvas box shows the same bars on the whole-video axis. Emoticons stay
   separate from subtitles. Final Cut Pro and LumaFusion export of emoticons:
   `EMOTICON_INTERCHANGE_DESIGN.md`.]
   brightness and a small picture as well as hue. The add button on the row
   and a tap on a bar open the add menu or that item's menu where the subtitle
   editor is; the back button returns to the subtitle list. An item is treated
   as a picture layer (size, position, opacity); text stickers and speech
   bubbles keep their text and color. Photo and GIF files are out of scope.
   No new bottom-menu icon.

Subtitles stay as they are. Decoration is a separate feature and separate data.

## Product rules

- Decoration never changes subtitle text, timing, translation, SRT/WebVTT,
  the subtitles' FCPXML elements, or the lossless smart-cut path. It appears in
  rendered video (burned export and the transparent subtitle video) and, since
  `FCPEMO1214` (owner 2026-12-13, choices 1-1 and 2-1), in the Final Cut Pro
  bundle as its own clips: one PNG per item with the "Emoticons" role on lanes
  above the subtitles, keyframes for entrance and exit motion, a short alpha
  movie per item for motion FCPXML cannot express
  (`EMOTICON_INTERCHANGE_DESIGN.md`). A project without decoration writes the
  same FCPXML as before.
- One immutable plan drives the editor preview, reopen and export, so the three
  cannot disagree. All motion is a pure function of the frame number; there is
  no clock, no random source and no per-device state.
- Sizes are reference pixels on the 3840-wide canvas the subtitle renderer
  already uses; positions are fractions of the canvas. The same sticker
  therefore looks the same at every export size and on both apps.
- Reduce Motion calms the editor preview only. The exported video keeps the
  authored motion.
- Original names and looks only. No competitor preset names or copied visual
  identity; no SF Symbols in video output.

## Data

- Generation blob `decor.json`, schema `finalier.decor.v1`, beside the other
  per-project blobs. A project without the blob has no decoration.
- `DecorDocument { items, unreadItems }`. An item the reader does not
  understand (a newer kind, a broken or duplicate record) is kept verbatim in
  `unreadItems` and written back, so an older app never destroys a newer app's
  work.
- `DecorItem`: id, half-open frame range `[start_frame, end_frame_exclusive)`,
  layer, transform (center, scale, rotation, flip), opacity, lock, hide,
  optional attachment to a subtitle segment, animation, content.
- Content kinds: `text` (`DecorTextSticker`), `image` (`DecorImageSticker`,
  from a content-addressed blob or a bundled pack), `drawing` (`DecorDrawing`,
  timed strokes), `shape` (`DecorShape`).
- User library `finalier.decor-library.v1` (`DecorLibraryDocument`): saved
  stickers and imported packs. Merging never overwrites an existing entry.
- Imported images are content-addressed blobs in the project package; the
  bundled pack is referenced by pack and asset name, never copied into projects.

## Owners

| Concern | Owner |
|---|---|
| Value types, codec, bounds, animation, timeline and handwriting-replay rules, built-in presets | `finalier-kit` → `FinalierDecorKit` (Foundation only) |
| Text layout and drawing (Core Text, Core Graphics) shared by both apps | `finalier-kit` → `FinalierDecorRenderKit` |
| FINALiER state, undo, save/open of the blob, selection | `ios/Taption/UI/Release/Features/Decor/` (`DecorCoordinator`) |
| The only `ContentViewModel` surface | `ContentViewModel+Decor.swift`, a thin bridge |
| Export | a decoration adapter into `ExportOverlayCompositionPlan` (`TaptionVideoOutputKit`), ordered main video → overlays → decoration → subtitles |
| Timeline bars | the multi-layer timeline owner (`LAYDRG1205`). Decoration supplies `DecorLayerBar` and the move/trim/cut rules; it does not edit timeline core files |

`ContentViewModel` holds no decoration state. The editor canvas hosts the
decoration surface as one retained UIKit layer host so the SwiftUI view depth
of the `ContentView` chain does not grow (1 MB main-stack budget).

## 자막에서 시작하는 이모티콘 캔버스 개선안 (CNVNLE1227)

### 편집 구조 점검

FINALiER의 중심은 원본 한 트랙 위에 자막과 표현 레이어를 놓는 비선형 편집기다. 검토 기준은 클립을 편집한 뒤에도 원본 구간, 화면에 그리는 프레임, 자막, 그림, 소리, 저장 결과가 일치하는지다. 프레임 구간은 시작을 포함하고 끝을 제외한다.

| 점검 지점 | 현재 경로와 이번 변경 | 남은 확인 |
|---|---|---|
| 원본과 편집 결정 | 원본 구간을 담은 매핑 클립에 단일 트랙 명령을 적용한다. 이번 변경은 원본 파일, 프레임률과 소스 구간 계산을 바꾸지 않는다. | 가변 프레임률과 29.97·59.94 프로젝트에서 장시간 내보내기 비교 |
| 저장 시간과 표시 시간 | 숨긴 클립이 있으면 화면에 투영된 자막에서 현재 대사를 선택한다. 무음 컷은 화면에서 제거한 구간, 트림은 실제 적용된 전후 프레임 차를 사용한다. | 연속 숨김·복원으로 시계가 달라지는 조합과 다중 클립 재배치 |
| 클립과 표현 레이어 | 겹친 컷은 합쳐 한 번만 뺀다. 컷 안에만 있던 항목은 제거하고 경계에 걸친 항목은 줄인다. 앞 빈칸 닫기는 선택 클립의 끝까지만 옮긴다. 클립 순서를 바꾸면 한 클립 안의 이모티콘은 그 클립을 따라간다. 여러 클립에 걸친 그래픽은 프로젝트 시간에 둔다. | 숨김과 영구 삭제를 구별하는 부착 정책, 전환 길이 변경과 일괄 명령 경로 |
| 실행 취소와 저장 | 클립 변경과 이모티콘 변경 전후를 한 이력에 기록한다. 새 말풍선 속성은 선택 사항이다. 기존 프로젝트에 없는 속성은 기존 방식으로 그린다. | 앱 전체에서 실행 취소·다시 실행·재실행 및 다른 기기의 이전 리더로 다시 저장 |
| 미리보기와 출력 | 글자 측정과 모양을 공용 렌더러에서 결정한다. 획 재생의 영상과 소리가 같은 프레임 수를 참조한다. Final Cut 번들은 움직이는 필기를 동영상 경로로 보낸다. | 실기기에서 투명 자막 영상, 일반 영상, Final Cut 번들 각각의 픽셀과 오디오 비교 |

### 이번 편집 흐름

1. 자막 위에 재생 헤드를 두고 텍스트 탭의 겹친 말풍선을 누른다. 글과 표시 구간을 별도 스티커로 복사한다. 원본 자막은 화면과 SRT에 그대로 남는다. 두 레이어가 모두 보이는 기존 출력 순서를 유지한다.
2. 짧은 한 줄은 둥글게, 여러 줄은 모서리를 둥글린 사각형으로 그린다. 글꼴의 실제 폭과 자간으로 자동 줄바꿈하며 수동 줄바꿈과 조합 문자를 보존한다. 고정 모양, 폭, 여백, 색, 꼬리 각도를 직접 정할 수 있다.
3. 첫 대사는 화면 위쪽 가운데에서 시작한다. 한 번 옮기면 같은 화자의 앞선 말풍선 중 숨기지 않은 가장 최근 항목의 중심과 꼬리 각도를 재사용한다. 화자가 없으면 기본 위치를 사용한다. 내 스티커에 저장할 때 화자 표시는 제외한다.
4. 글꼴과 간격에서 설치 글꼴, 굵기, 기울임, 정렬, 글자 크기, 자간과 행간을 조절한다. 자간 단위는 글자 크기의 1,000분의 1, 행간은 백분율이다. 외곽선과 그림자에서 외곽선을 최대 세 겹까지 추가하고 선마다 폭·색을 바꾼다. 그림자 색·흐림·수평 및 수직 거리도 조절한다. 글자·외곽선·그림자·말풍선은 iOS 색상 선택기로 색과 투명도를 조절한다. 슬라이더는 매 입력에서 미리 보고 놓을 때 한 번 기록한다.
5. 글씨와 삽화를 각자 그리고 같은 프레임에서 시작하도록 놓는다. 획 재생 메뉴에서 한 개를 구간에 맞추거나 여러 개를 아래 레이어부터 이어 그린다. 같은 층이면 문서 순서를 따른다. 잠금·숨김은 제외한다. 각 항목에 최소 한 프레임을 주고 공통 구간의 약 1/8은 완성 화면으로 남긴다. 나머지는 실제 필기 시간과 속도에 비례해 나눈다. 원래의 점·필압·도구·효과음·끝 프레임은 보존한다. 기존 재생 형식의 항목별 한도는 600프레임이다. 이후 구간을 줄이면 구간에 맞춘 그림의 마지막 획과 소리가 끝 프레임을 넘지 않도록 줄인다.

### 다음 단계와 합격 기준

| 순위 | 사용 장면과 설계 | 완료 기준 |
|---|---|---|
| 1 | **자막과 연결된 말풍선**. 복사와 연결을 별도 선택으로 제공한다. 연결은 자막 ID와 앞뒤 여유 프레임을 저장한다. 원문 교정과 트림은 자동 반영하고 사용자가 별도로 고친 문구는 덮어쓰지 않는다. 말풍선만 표시하면 해당 자막의 화면 중복만 끄고 SRT에는 원문을 유지한다. | 분할·합치기·삭제·번역 전환·실행 취소 후 중복과 유실이 없다. 연결이 끊기면 마지막 모양과 시간을 유지한다. |
| 2 | **화자별 연출**. 화자 태그와 화면 속 인물은 구별한다. 대화 첫 장면에서 사용자가 좌우 인물을 탭해 화자에 대응시킨다. 기기 안에서만 얼굴 영역을 추적하고 컷 전환 시 매칭을 초기화한다. 얼굴·기본 자막·안전 영역 침범이 적은 후보에 말풍선을 놓는다. | 두 명이 교차하고 화면 밖에서 말할 때도 낮은 신뢰도면 수동 위치로 돌아간다. 이동은 완만하고 직접 옮긴 항목을 우선한다. 원본 얼굴 이미지를 프로젝트에 보관하지 않는다. |
| 3 | **화자 스타일과 배치 편집**. 선택한 말풍선의 글자, 선, 그림자, 배경을 이름 있는 스타일로 묶어 같은 화자 또는 선택 범위에 적용한다. 위치·문구·타이밍 적용은 분리한다. | 적용 전후 비교와 한 번의 실행 취소를 제공한다. 긴 번역은 최대 줄 수와 안전 영역을 검사하고 잘림을 표시한다. |
| 4 | **설명 순서 편집**. 제목 쓰기 → 화살표 → 강조 원처럼 순서를 별도로 정하고 자막의 단어 경계에 시작점을 맞춘다. 순서, 대기, 완성 후 유지 시간을 다시 편집할 수 있게 원본 획과 별도로 저장한다. | 24·30·60fps에서 매 획의 첫 점과 소리 시작이 한 프레임 안에 일치한다. 펜을 뗀 동안 마찰음이 없고 순서 편집 후에도 필압과 모양을 보존한다. |

설계 참고 자료는 [Final Cut Pro의 텍스트 설정](https://support.apple.com/en-ie/guide/final-cut-pro/ver842700521/12.4/mac/26.6), [Premiere의 자막 스타일](https://helpx.adobe.com/premiere/desktop/add-text-images/insert-captions/create-styles-for-captions.html), [Motion의 Write On](https://support.apple.com/en-asia/guide/motion/motn173b4e98/6.4/mac/26.6)이다. 각 앱의 글자 속성 구분, 반복 적용 범위, 획의 시간 제어를 참고했다.

## Timeline behaviour

- A cut removes its frames from every item: an item wholly inside the cut is
  dropped (and reported so undo can restore it), one that straddles it is
  shortened, later ones shift left.
- An attached item follows its subtitle segment with its lead and tail offsets.
  If the segment is deleted the item stays where it was and becomes free.
- Move keeps the length and stays inside the project; trim keeps at least one
  frame.

## Stages (built together, verified in this order)

1. Text stickers (font, fill, outline, shadow, backdrop, sticker edge), 30
   original presets, Fluent Emoji pack, kaomoji, shapes and hand-drawn marks;
   place, scale, rotate, snap, order, lock, hide; save/reopen; preview; export.
2. Gradient and hollow fills, up to three outlines, glow, extrusion, curved
   text, per-letter variation, speech bubbles and labels; in/out/loop animation
   by whole, line, word or letter; my stickers; photo subject cutout (Vision);
   subtitle line copied into a sticker.
3. Apple Pencil handwriting with replay in the order and speed written
   (PencilKit capture, own stroke model); the write-on reveal for fonts
   (reading order, not real stroke order: no commercial-use Hangul stroke-order
   data exists); animated image stickers (GIF/APNG); sticker pack export/import.

Later, not in this batch: Lottie/vector animation packs, 3D text, tracking a
sticker to a moving subject.

## Licences

Apple frameworks only for layout, drawing and capture. Bundled assets must be
MIT, Apache 2.0 or OFL and each gets a notice under
`Resources/ThirdPartyNotices`. Excluded: GPL editor code, OpenMoji (CC BY-SA),
KanjiVG and Make Me a Hanzi data, libass.

## Proof required before it ships

- Kit: byte-level round trip, unknown-item preservation, bounds, animation
  endpoints and determinism, cut/attachment rules (`FinalierDecorKitTests`).
- Render: the same plan produces the same pixels for preview and export at two
  sizes.
- App: save/reopen round trip; export frame check; undo of every edit.
- Physical device: gestures on the video, Pencil capture and replay, export
  watched on the iPad, one shared project opened by BOKKI Editor.
