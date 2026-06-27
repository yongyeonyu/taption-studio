DEX_REVIEW_READY
역할: 한결
범위: latest iPad log review after boundary-drag keyboard preservation patch
읽은 파일:
- ios/Reports/Automation/20260621-181120-4CEC6BE9-E528-52A1-AB94-654A6CDA7E5E-input.jsonl
결론:
- 최신 패치는 자막 경계 드래그 중에 발생하는 일시적인 text view blur 및 keyboard hide 이벤트를 `is_boundary_drag_active = true` 와 `blur_preserved_boundary_drag` 및 `keyboard_hide_prevented = true` 분기를 통해 완전히 억제하여 편집 모드가 중간에 끊어지는 teardown 현상을 성공적으로 방어함.
- 다만, 드래그가 완전히 종료된 이후(`is_boundary_drag_active = false` 및 `keyboard_preservation_reason = ""` 공백)에도, 키보드가 실제로 사라진 시점(height = 0)에 여전히 `keyboard_hide_prevented = true` 와 `did_hide_preserved` 로 떨어지는 로직 결함이 발견되어, 드래그 종료 후 키보드를 완전히 내렸을 때 편집 세션이 정상적으로 해제(teardown/dismiss)되지 않고 교착 상태에 머무르는 잔존 이슈가 있음.
findings:
1. **패치 검증 증거 (Success Path)**:
   - 드래그 시작 시점(seq=1274): `boundary_drag_keyboard_preservation_began` 이 정확하게 트리거되어 `is_boundary_drag_active=True` 로 세팅됨.
   - 일시적 focus blur 발생 시점(seq=1283): `blur_preserved_boundary_drag` 단계로 포커스 이탈을 가드함.
   - 일시적 keyboard hide 발생 시점(seq=1286, 1250): `keyboard_hide_prevented=True` 와 `will_hide_preserved` / `did_hide_preserved` 흐름을 타면서, 드래그 도중에 키보드가 물리적으로 닫히거나 edit mode가 해제되는 현상을 안전하게 방어 완료.
2. **잔존 문제점 (Remaining Defect)**:
   - 드래그 종료 시점(seq=1258): `subtitle_boundary_drag` 의 `finished_state_isolated` 및 `boundary_drag_keyboard_preservation_end_scheduled` 가 실행되어 드래그가 종료되었음.
   - 드래그 종료 이후 시점(seq=1332, 1420): `is_boundary_drag_active=False` 이고 `keyboard_preservation_reason`도 빈 상태임에도 불구하고, 실제 키보드가 완전히 내려갔을 때(`keyboard_height=0`) `keyboard_hide_prevented=True`로 분류되어 `did_hide_preserved` 처리됨.
   - 이는 드래그 해제 후 사용자가 explicit hide를 눌러 키보드를 완전히 닫았을 때, 편집 모드가 `.normal` 로 복귀(teardown)되지 않는 오작동(stuck in edit mode)을 유발함.
defer:
- review-only 계약에 따라 물리적인 가드 보강 코드 수정은 진행하지 않으며, 분석 결과만 덱스에게 handoff함.
덱스 확인 포인트:
- 드래그가 끝난 직후 `is_boundary_drag_active`가 `false`로 리셋된 뒤에 호출되는 `dismissEditingForKeyboardFrameHideIfNeeded()` 내부 조건문이, 드래그 상태가 이미 끝났는데도 stale한 preservation 조건(예: scheduler delay 혹은 keyboard retention residual state)에 묶여 dismiss를 방해하고 있지 않은지 덱스에서 코드 검증 필요.
