# Planning Queue

현재 action item, 장기 계획, 반복 교훈, 폐기된 실험처럼 queue와 회고 성격의 문서를 모읍니다.

현재 실행 큐의 source of truth는 `ACTION_ITEMS.md`입니다. 완료 항목은 live
queue에 남기지 않고 날짜·version/build·commit·test·device evidence와 함께
`complete_action_item.md`로 이동합니다. 완료 부분과 외부 게이트가 섞였으면
완료 부분만 ledger로 옮기고 OPEN 게이트만 짧게 남깁니다. 더 오래된 ledger는
`archive_legacy/`에 보관합니다. 기각된 실험은 재시도 방지를 위해
`waste_action_item.md`에만 짧게 남깁니다.
