# waste_action_item.md

다시 반복하지 않을 아이디어나 잘못된 검증법만 남긴다.

## 폐기 규칙
- 새 근거가 없으면 같은 실험을 반복하지 않는다
- 폐기 이유가 UX인지, 품질인지, 증거 부족인지 짧게 적는다

## Discarded

### `keyboard_layout_only_snapshot_as_keyboard_proof`
- 결과: 실제 소프트 키보드 증거가 아니었다
- 결론: 폐기

### `single_keyboard_context_for_all_edit_modes`
- 결과: subtitle editor와 timeline inline edit의 요구 UX가 달랐다
- 결론: 폐기

### `simulator_drag_only_as_touch_widget_truth`
- 결과: simulator drag만으로는 touch-widget 손맛과 edge behavior를 확정하기 어려웠다
- 결론: 폐기
- 대체: focused tests + longer fixture + 필요 시 connected iPad proof

### `visible_text_view_only_keyboard_hide`
- 결과: 편집 row가 화면 밖이거나 remount 중이면 visible `UITextView`가 없어도 edit session target은 살아 있을 수 있었다
- 결론: 폐기
- 대체: explicit keyboard hide는 `EditorMode.editing` session target과 pending hide intent 기준으로 처리

### `synchronous_focus_restore_during_playback`
- 결과: 재생 중 자막 경계마다 text focus를 즉시 복구하면 keyboard flicker와 playback hitch가 재발할 수 있었다
- 결론: 폐기
- 대체: 재생 중에는 inline text focus acquisition을 막고, 정지 시점에 deferred restoration만 허용

### `testflight_valid_as_behavior_proof`
- 결과: TestFlight `VALID`와 iPad install/launch 성공은 배포 가능성 증거일 뿐, edit-mode UX 재현 해결 증거가 아니었다
- 결론: 폐기
- 대체: keyboard/popup/playback 회귀는 최신 iPad automation/input log와 사용자 artifact를 source of truth로 판단
