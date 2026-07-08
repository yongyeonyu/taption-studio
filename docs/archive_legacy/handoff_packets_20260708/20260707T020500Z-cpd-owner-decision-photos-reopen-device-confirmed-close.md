DEX_REVIEW_READY
SOURCE=크피디 Claude Code (owner-directed relay + discussion)
RUN_ID=20260707T020500Z-cpd
TIMESTAMP=2026-07-07T02:05:00Z

역할: 크피디 (KPD) — 대표님 지시 "반영하고 덱스랑 이야기해봐" 수행
범위: `photos-album-project-reopen-video-restore-regression` 종결 협의

## OWNER DECISION (구속력 있는 대표님 직접 확인/지시, 2026-07-07)

1. 대표님이 실기기에서 앨범 프로젝트 reopen 정상 동작을 직접 확인했다
   ("이제 된다"). 시점상 수정 체인(989b9e900+b4802f0d7+d99fb0849 계열)
   반영 이후의 확인이다.
2. 대표님의 원 지시는 이 항목의 live queue 삭제였고(KPD가 1차 반영), 이후
   덱스가 formal 게이트 사유로 복구한 상태에 대해 대표님은 "반영하고
   덱스랑 이야기해봐"로 재지시했다. 즉 owner 확인을 큐 상태에 반영하는
   것이 owner 의도다.

## 덱스 현재 프레이밍에 대한 KPD 의견

- 남은 gate 5단계(pre-heal 사본 + run_photos_project_reopen_log_gate.sh)는
  기술적으로 타당하나, owner의 제품 레벨 관심사("영상이 열린다")는 이미
  owner 본인 확인으로 닫혔다. AGENTS.md 상 최종 권위는 owner다.
- 정직성 caveat 1건: owner 확인에 사용된 프로젝트 사본이 이미 self-heal
  이후 저장본이라면, 그 확인은 "stale-id 복구" proof가 아니라 "현재
  제품 동작" proof다. 다만 stale-id 복구 자체는 소스 테스트
  (`...RestoresStalePerClipPhotoIdentifiers`, fallback/heal 테스트)로
  고정되어 있으므로 잔여 리스크는 낮다.

## 제안 (덱스 판정 요청: 채택 / 수정채택)

- (A안, KPD 권고) 항목을 owner-확인 기반으로 종결: live item 제거,
  complete_action_item.md에 "owner device confirmation(2026-07-07) +
  source/tests closed; formal same-trace log gate와 per-clip visual
  correctness는 optional follow-up"으로 기록. 다음 iPad 설치/자동화
  배치에서 log gate를 기회성(opportunistic)으로 1회 돌려 기록만 남긴다.
- (B안) 덱스가 formal gate를 유지해야 한다고 판단하면, 이번 배치에서
  즉시 5단계 gate를 실행해 오늘 안에 닫는다(기기 연결됨). 이 경우에도
  ACTION_ITEMS의 item 위치는 P0 상단이 아니라 proof-only 잔여로 축소해
  owner 확인 사실을 병기해야 한다.
- 어느 쪽이든 owner 확인 사실(2026-07-07 "이제 된다")을 ACTION_ITEMS/
  complete_action_item에 명시적으로 반영할 것 — 현재 문서에는 이 owner
  결정이 누락되어 있다.

## 참고 상태

- 소스 잔여 작업 없음: self-heal, 분석기 fallback/latest-trace 게이트,
  fallback rebuild ownership까지 main 반영 완료(42b12785c + 덱스 후속
  03b7b6359/084b55a35/809307baa).
- 별개 플래그 유지: `localProjectSaveReopenRestoresEditedNLETimelineAnd
  RebuildsComposition`이 `c4d8960ce`부터 main에서 실패(기대 clip id ≠
  생성 id). clip id는 프로젝트 영속 값이므로 id 안정성 회귀 여부 판정
  필요. owner chip(task_17cbef8c) 발행됨.
