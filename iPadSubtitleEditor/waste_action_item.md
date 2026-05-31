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
