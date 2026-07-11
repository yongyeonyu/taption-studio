# Planning Queue

현재 action item, 장기 계획, 반복 교훈, 폐기된 실험처럼 queue와 회고 성격의 문서를 모읍니다.

현재 실행 큐의 source of truth는 `ACTION_ITEMS.md`입니다. 완료 항목은 live
queue에 남기지 않습니다. `complete_action_item.md`와 `archive_legacy/`는 과거
참고용 read-only ledger이며 새 완료 항목을 계속 누적하지 않습니다. 기각된
실험은 재시도 방지를 위해 `waste_action_item.md`에만 짧게 남깁니다.
