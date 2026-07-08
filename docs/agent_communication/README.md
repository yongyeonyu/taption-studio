# Agent Communication Pack

이 폴더는 Taption 앱 기능과 직접 관련 없는 agent 통신 레이어를 한곳에 모아
둔 참고 패키지다. 현재 운영은 대표님이 KPD 채팅 결과를 수동으로 전달하는
경로가 기준이며, Jammini/Antigravity와 로컬 delegate 스크립트는 historical
reference 또는 명시 요청 시 read-only 참고용으로만 본다.

## Contents

- `scripts/`: historical Antigravity/Jammini routing, KPD delegation, watchdog CLI.
- `sentinel/`: compact current handoff index, role briefs, current handoff files.
- archived agent docs: old iOS sentinel channel, Dex routing, Jammini history,
  role cards, and the old cooperation contract now live under
  `../archive_legacy/agent_communication_20260708/`.
- historical full ledgers live under `../archive_legacy/history_ledgers_20260628/`.
- `runtime/`: ignored local watchdog state/log output.

## Historical Script Entry Points

```bash
docs/agent_communication/scripts/dex_agent_status.sh
docs/agent_communication/scripts/jammini_watchdog.sh --status
docs/agent_communication/scripts/jammini_delegate.sh --bootstrap --dry-run
docs/agent_communication/scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
docs/agent_communication/scripts/cpd_delegate.sh --status
docs/agent_communication/scripts/cpd_delegate.sh --probe
docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "changed files" --request "false confidence risk만 검토"
```

새 채팅 bootstrap이나 기본 작업에서는 위 명령을 실행하지 않는다. KPD 협업은
대표님이 별도 KPD 채팅에 프롬프트를 붙여넣고 결과를 다시 전달하는 수동 경로로
진행한다.

Legacy wrappers remain under `ios/Scripts/` so older repo automation can keep
working, but the source files live here. Do not use them for startup/bootstrap
unless 대표님 explicitly asks for a read-only status or probe.

## KPD / Claude Code Route

현재 KPD 협업은 대표님이 별도 KPD 채팅에 프롬프트를 붙여넣고 결과를 다시
전달하는 수동 경로가 기준이다. `cpd_delegate.sh` 기반 로컬 worker 경로는
historical/reference이며 기본 작업에서 실행하지 않는다.

## Handoff Contract

Current KPD handoff packets may stay under:

```text
docs/agent_communication/sentinel/handoffs/*.md
```

The index file is:

```text
docs/agent_communication/sentinel/handoff.md
```

Keep the active index compact. Historical packet files and pre-compaction
indexes are archived under:

```text
docs/archive_legacy/handoff_packets_20260628/
docs/archive_legacy/handoff_packets_20260708/
```
