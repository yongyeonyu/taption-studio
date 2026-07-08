# Old Documents Archive

- 이 폴더는 현재 live 개발/릴리즈 truth에서 내려온 오래된 개발 문서를 보관한다.
- 여기 있는 문서는 기본적으로 historical context 전용이며, active 구현/검증/릴리즈 판단의 1차 source of truth가 아니다.
- 새 채팅이나 새 작업에서는 `AGENTS.md`, `docs/planning_queue/ACTION_ITEMS.md`, `docs/README.md`, 현재 owner file을 먼저 보고, 이 폴더는 정말 필요할 때만 마지막 순위로 참고한다.

## 포함 대상

- 오래된 release prep 초안
- 과거 App Store / privacy / marketing draft
- 이전 queue wording, 오래된 request memo, legacy codemap
- 최신 문서로 통합되고 역할이 끝난 보조 브리프
- current repo truth와 어긋나는 legacy architecture / feature registry / project state 문서
- `root_docs_20260628/`: 루트와 `ios/` 루트에 남아 있던 `implementation_plan.md`, `ORIGINAL_REQUEST.md` 계열 파일을 보존 이동한 묶음. 현재 작업 기준으로는 active source가 아니다.
- `root_docs_20260708/`: 오래된 새 채팅 프롬프트 등 현재 AGENTS bootstrap으로
  대체된 workflow snapshot 문서.
- `agent_communication_20260708/`: 현재 수동 KPD/AGENTS 계약으로 대체된
  Dex routing, Jammini history, old cooperation contract, iOS sentinel, and
  fixed review-agent role cards.
- `live_doc_full_snapshots_20260628/`: `test_result.md`, `jammini_history.md`,
  `MOBILE_RELEASE_ROADMAP.md`, `Whisper_STT.md`, `optimize.md`,
  `NLE_GOAL_PROTOCOL.md`, `NLE_EXECUTION_PROTOCOL.md`, `lesson_n_learned.md`,
  `HANDOFF.md`, `cooperation.md`의 긴 원본 보관본. 현재 active 경로에는
  축약본만 남긴다.
- `nle_checkpoints_20260628/`: active audit/evidence가 직접 요구하지 않는
  과거 NLE checkpoint 문서.
- `nle_checkpoints_20260708/`: active `docs/nle_engine/`에서 내려온 2026-06
  NLE checkpoint subset.
- `release_notes_before_v01_00_19_20260628/`: `01.00.19` 이전 release notes.
- `history_ledgers_20260628/`: 오래된 완료 큐와 Jammini history ledgers.
- `handoff_packets_20260628/`: 오래된 Jammini physical handoff packet과
  compact 전 전체 handoff index. Active channel에는 최신/직접 참조 packet만
  남긴다.
- `handoff_packets_20260708/`: 2026-06-28부터 2026-07-07까지의 KPD/Jammini/
  review handoff packet. Active channel에는 2026-07-08 current handoff만
  남긴다.
- `whisper_checkpoints_20260628/`: compact `docs/speech_stt/Whisper_STT.md`와
  `docs/planning_queue/ACTION_ITEMS.md`로 흡수된 과거 `WHISPER_C*` checkpoint.

## 사용 규칙

- 여기 문서의 설명이 현재 코드/테스트/active docs와 충돌하면 항상 현재 코드와 active docs가 우선이다.
- 여기 문서를 다시 활성 source로 되돌릴 때는 owner 승인과 active docs 반영을 같이 수행한다.
