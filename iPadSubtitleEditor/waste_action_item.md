# Waste Action Items

이 파일은 시도했지만 채택하지 않을 아이디어, 반복하면 안 되는 실험, 잘못된 검증 방식을 저장한다.

## 사용 규칙

- 새 최적화나 UX 변경을 제안하기 전에 이 파일과 `lesson_n_learned.md`를 확인한다.
- 폐기된 아이디어를 같은 조건에서 다시 구현하지 않는다.
- 다시 검토하려면 이전 결론을 뒤집을 새 근거를 먼저 적는다.
- 항목에는 가능하면 가설, 변경, 결과, 품질/UX 영향, artifact, 폐기 이유를 남긴다.

## 2026-05-25

- `keyboard_layout_only_snapshot_as_keyboard_proof`
  - 가설: 키보드 대응 레이아웃 플래그만 켜도 키보드 기능 검증 스냅샷으로 충분하다.
  - 결과: 실제 iOS 키보드는 보이지 않고, `KeyboardEditBarView`만 표시됐다.
  - UX 영향: 대표님이 "키보드 어디감"이라고 지적한 것처럼 실제 편집 모드 증거가 아니었다.
  - 결론: 폐기. 키보드 기능 검증은 실제 `TextField` focus + visible software keyboard snapshot으로만 보고한다.
  - artifact: `Reports/Snapshots/latest_timeline_inline_edit_keyboard_app.png`

- `single_keyboard_context_for_all_edit_modes`
  - 가설: 자막 에디터 편집과 타임라인 세그먼트 편집을 같은 키보드 레이아웃으로 처리해도 된다.
  - 결과: 대표님 요구는 서로 다르다. 자막 에디터는 상단 에디터 유지, 타임라인 세그먼트 편집은 waveform/segments 우선 재배치다.
  - 결론: 폐기. `subtitleEditor`와 `timeline` focus context를 분리한다.
  - artifact: `iPadSubtitleEditor/UX/Editor/EditorWidgetLayout.swift`

## Template

```text
- `candidate_name`
  - 가설:
  - 변경:
  - 결과:
  - 품질/UX 영향:
  - 결론:
  - artifact:
```
