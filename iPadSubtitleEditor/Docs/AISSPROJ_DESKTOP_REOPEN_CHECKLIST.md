# Desktop `.aissproj` Reopen Compatibility Checklist

## Purpose

이 체크리스트는 iPad/iPhone Taption에서 데스크탑 `.aissproj`를 열고 저장한 뒤,
데스크탑 AI Subtitle Studio에서 다시 열 때 자막 편집 결과와 reference track이
안전하게 유지되는지 확인하기 위한 Phase 6 기준이다.

현재 모바일 v1 범위는 conservative compatibility다. 모바일은 editable
`final.srt`를 로드/저장하고, `stt1.srt` / `stt2.srt`는 reference track으로
보존한다. 전체 `.aissproj` JSON 재작성, recovery checkpoint, roughcut,
analysis artifact 호환은 아직 후속 단계다.

## Desktop Reference

- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/project/project_assets.py`
  - `externalize_project_text_assets(..., rewrite_stt_reference_tracks=False)`는
    `final.srt`만 쓰고 기존 STT reference asset manifest를 보존한다.
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/project/project_manager.py`
  - `save_project(..., persist_analysis_artifacts=False, rewrite_stt_reference_tracks=False)`는
    수동 저장에서 무거운 analysis artifact와 STT reference rewrite를 피한다.
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/core/project/project_context.py`
  - `project_segments_to_editor(...)`가 desktop editor row 복원 기준이다.
  - `project_stt_preview_segments(...)`가 STT1/STT2 preview/reference lane 복원 기준이다.
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/ui/editor/editor_project_open_native.py`
  - opened SRT sidecar와 `.aissproj` / `.assets/subtitles/final.srt` 매칭 기준이다.
- `/Users/u_mo_c/Downloads/ai_subtitle_studio/tests/test_project_context.py`
  - sibling `final.srt`, `stt1.srt`, `stt2.srt` recovery
  - external `final.srt` authoritative load
  - STT reference asset preservation
  - hot-open cache reuse

## Mobile Compatibility Contract

모바일에서 `.aissproj`를 열 때:

1. `.aissproj` JSON에서 `video`, `timeline`, `subtitles`, `asset_storage`,
   `editor_state`를 읽는다.
2. editable track은 `asset_storage.tracks.final` 또는 desktop-compatible
   subtitle path에서 resolved `final.srt`로 결정한다.
3. `final.srt`만 `subtitles` 편집 배열에 넣는다.
4. `stt1.srt` / `stt2.srt`는 `projectReferenceTracks`로 보존하고 편집 배열에
   섞지 않는다.
5. 같은 프로젝트에 video asset이 있으면 video도 로드하고, 없으면 `.aissproj`
   timebase / total frame / last playhead metadata로 fallback한다.

모바일에서 `.aissproj` 세션을 저장할 때:

1. Free 상태는 기존 SRT save short ad gate를 유지한다.
2. 광고 gate 통과 후 iOS document exporter를 열지 않고 editable `final.srt`를
   직접 갱신한다.
3. `stt1.srt` / `stt2.srt` 파일과 reference track snapshot은 쓰기 대상에서
   제외한다.
4. full project JSON save compatibility는 아직 완료로 보지 않는다.

## Required Artifact Layout

데스크탑 재오픈 체크 대상 프로젝트는 최소 아래 파일을 가진다.

```text
Example.aissproj
Example.assets/
  subtitles/
    final.srt
    stt1.srt
    stt2.srt
```

필수 JSON 경로:

- `subtitles.srt_path` 또는 `asset_storage.tracks.final.path`가
  `Example.assets/subtitles/final.srt`를 가리킨다.
- `asset_storage.tracks.stt_stt1.path` 또는 `editor_state.stt.external_tracks.STT1.path`가
  `Example.assets/subtitles/stt1.srt`를 가리킨다.
- `asset_storage.tracks.stt_stt2.path` 또는 `editor_state.stt.external_tracks.STT2.path`가
  `Example.assets/subtitles/stt2.srt`를 가리킨다.
- `timeline.timebase.primary_fps` 또는 clip FPS가 존재한다.

## Pre-Save Baseline

모바일 저장 전 아래 값을 기록한다.

```bash
PROJECT=/absolute/path/Example.aissproj
ASSETS="${PROJECT%.aissproj}.assets/subtitles"
shasum -a 256 "$ASSETS/final.srt" "$ASSETS/stt1.srt" "$ASSETS/stt2.srt"
```

기준 메모:

- `final.srt` 첫/마지막 cue timecode
- `final.srt` segment count
- `stt1.srt` hash
- `stt2.srt` hash
- desktop에서 보이는 첫 subtitle row text
- desktop에서 보이는 STT1/STT2 preview lane count

## Mobile Save Check

1. iPad/iPhone app에서 `Open File`로 `.aissproj`를 연다.
2. subtitle editor 또는 subtitle segment에서 한 row text를 수정한다.
3. `Save`를 누른다.
4. Free 상태이면 short SRT save ad gate를 통과한다.
5. 저장 후 아래를 확인한다.

Pass:

- `final.srt` hash가 변경된다.
- `final.srt` 안에 모바일에서 수정한 text가 있다.
- `stt1.srt` hash가 저장 전과 같다.
- `stt2.srt` hash가 저장 전과 같다.
- automation log에 `aiss_project_final_srt_saved`가 있다.

Fail:

- `stt1.srt` 또는 `stt2.srt` hash가 바뀐다.
- iOS document exporter가 뜬다.
- `final.srt`에 모바일 수정 text가 없다.
- 저장 성공 메시지 없이 ad gate 후 상태가 멈춘다.

## Desktop Static Reopen Check

데스크탑 repo에서 실행한다.

```bash
cd /Users/u_mo_c/Downloads/ai_subtitle_studio
PROJECT=/absolute/path/Example.aissproj
./venv/bin/python3.11 - <<'PY'
import os
from pathlib import Path
from core.project.project_manager import load_project
from core.project.project_context import (
    project_segments_to_editor,
    project_stt_preview_segments,
)

project_path = Path(os.environ["PROJECT"])
loaded = load_project(str(project_path), hydrate_text_assets=True)
segments = project_segments_to_editor(loaded, include_analysis_candidates=False)
previews = project_stt_preview_segments(loaded)

print("segment_count", len(segments))
print("first_text", segments[0].get("text", "") if segments else "")
print("preview_count", len(previews))
print("preview_sources", sorted({row.get("stt_preview_source", "") for row in previews}))
PY
```

Pass:

- `segment_count`가 모바일 저장 후 `final.srt` cue count와 같다.
- `first_text` 또는 수정 대상 row text가 모바일 저장 결과와 같다.
- `preview_sources`에 `STT1` / `STT2`가 유지된다.

Fail:

- desktop `project_segments_to_editor(...)`가 stale row를 보여준다.
- STT preview count가 0인데 `stt1.srt` / `stt2.srt` 파일은 존재한다.
- desktop이 inline JSON `editor_state.subtitles.segments`를 우선해서
  `final.srt` 변경을 무시한다.

## Hot-Open Cache Risk Check

데스크탑은 빠른 reopen을 위해 `_hot_open_subtitle_segments_cache`와
`_hot_open_stt_preview_segments_cache`를 재사용할 수 있다. 모바일 v1의
final-only save는 아직 `.aissproj` JSON cache를 재작성하지 않으므로, 이 항목은
반드시 확인해야 한다.

```bash
cd /Users/u_mo_c/Downloads/ai_subtitle_studio
PROJECT=/absolute/path/Example.aissproj
./venv/bin/python3.11 - <<'PY'
import os
from pathlib import Path
from core.project.project_manager import load_project
from core.project.project_context import project_segments_to_editor

project_path = Path(os.environ["PROJECT"])
lazy = load_project(str(project_path), hydrate_text_assets=False)
lazy_segments = project_segments_to_editor(lazy, include_analysis_candidates=False)
eager = load_project(str(project_path), hydrate_text_assets=True)
eager_segments = project_segments_to_editor(eager, include_analysis_candidates=False)

print("lazy_first", lazy_segments[0].get("text", "") if lazy_segments else "")
print("eager_first", eager_segments[0].get("text", "") if eager_segments else "")
print("has_hot_cache", "_hot_open_subtitle_segments_cache" in lazy)
PY
```

Pass:

- lazy/eager first text가 모두 모바일 저장 결과와 같다.

Known current risk:

- lazy는 stale `_hot_open_subtitle_segments_cache`를 보여주고 eager만 새
  `final.srt`를 보여줄 수 있다. 이 경우 데스크탑 실제 UI reopen이 어떤 path를
  쓰는지 확인해야 하며, 다음 구현 항목에서 모바일 저장 시 JSON cache 또는
  desktop-compatible project save를 갱신해야 한다.

## Desktop App Manual Reopen Check

1. 데스크탑 AI Subtitle Studio를 실행한다.
2. 모바일 저장 후의 `.aissproj`를 연다.
3. subtitle editor 첫 화면에서 수정한 row text가 보이는지 확인한다.
4. timeline subtitle segment text도 같은 row text인지 확인한다.
5. STT1/STT2 preview/reference lane이 사라지지 않았는지 확인한다.
6. playhead를 수정 row 근처로 이동해서 overlay, editor row, segment track이
   같은 frame 기준으로 동기화되는지 확인한다.
7. desktop에서 다시 Save를 한 번 실행한다.
8. desktop 저장 후에도 `stt1.srt` / `stt2.srt`가 보존되는지 hash를 재확인한다.

Pass:

- editor row, timeline segment, video overlay가 같은 수정 text를 보인다.
- `final.srt`만 모바일 수정분을 반영한다.
- STT reference lanes가 유지된다.
- desktop save 후 `.aissproj`가 깨지지 않고 다시 열린다.

Fail:

- editor row와 timeline segment text가 서로 다르다.
- desktop reopen에서 ghost segment 또는 stale STT2 row가 보인다.
- STT reference lanes가 빈 상태인데 파일은 존재한다.
- desktop save가 `stt1.srt` / `stt2.srt`를 원치 않게 rewrite한다.

## Pass / Warn / Fail Matrix

Pass:

- 모바일 저장 후 `final.srt` hash만 바뀐다.
- desktop static reopen에서 `hydrate_text_assets=True`와 `hydrate_text_assets=False`
  모두 수정된 final text를 보여준다.
- desktop app reopen에서 editor row, timeline segment, video overlay가 같은 수정
  text를 보여준다.
- `stt1.srt` / `stt2.srt` hash가 모바일 저장 전과 desktop 재저장 후 모두 같다.

Warn:

- `hydrate_text_assets=True`는 수정된 `final.srt`를 보여주지만,
  `hydrate_text_assets=False` 또는 desktop app hot-open path가 stale
  `_hot_open_subtitle_segments_cache`를 보여준다.
- 이 경우 모바일 `final.srt` only save는 데이터 보존 관점에서는 통과하지만,
  desktop reopen UX 호환은 완료로 보지 않는다. 다음 구현에서 project JSON cache
  또는 desktop-compatible save metadata를 갱신해야 한다.

Fail:

- `final.srt`에 모바일 수정 text가 없다.
- `stt1.srt` / `stt2.srt`가 모바일 저장 과정에서 rewrite된다.
- desktop이 asset path를 찾지 못해 `.aissproj` 또는 sidecar `final.srt`를 열지
  못한다.
- desktop timeline/editor/overlay 중 하나라도 다른 subtitle row를 표시한다.

## Completion Gate For Phase 6 Compatibility

이 체크리스트 문서 작성만으로 full `.aissproj` compatibility가 완료되는 것은
아니다. Phase 6 compatibility를 완료 처리하려면 아래 증거가 필요하다.

- fixture 기반 unit test: mobile final-only save preserves STT references.
- desktop static check: `hydrate_text_assets=True`로 수정 `final.srt`가 복원된다.
- hot-open cache check: lazy/eager reopen 결과가 일치하거나, stale cache를
  방지하는 mobile JSON update가 구현되어 있다.
- desktop app manual reopen snapshot 또는 자동화 로그.
- `.aissproj` project JSON full save compatibility gap이 남아 있으면 Known Limits와
  roadmap에 남긴다.

## Current Status

- Done: mobile can import desktop `.aissproj`, edit `final.srt`, preserve
  STT1/STT2 reference snapshots, and write only editable `final.srt`.
- Done: unit coverage verifies final-only save and STT file preservation.
- Not done: mobile does not yet rewrite desktop project JSON cache, recovery
  checkpoint, or full `asset_storage` metadata after edit.
- Not done: desktop app manual reopen proof has not been captured for a
  mobile-saved real project in this batch.
