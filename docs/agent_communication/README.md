# Agent Communication Pack

이 폴더는 Taption 앱 기능과 직접 관련 없는 agent 통신 레이어를 한곳에 모아
둔 패키지다. 대표님의 `2026-07-16` 지시로 KPD handoff 협업과 현재 Codex
작업의 3분 heartbeat 1개가 활성화됐다. KPD는 로컬 delegate를 통한 bounded
read-only support만 제공하며, Jammini/Antigravity는 계속 휴직 상태다.

## Contents

- `scripts/`: historical Antigravity/Jammini routing, KPD delegation, watchdog CLI.
- `sentinel/`: compact current handoff index, role briefs, current handoff files.
- archived agent docs: old iOS sentinel channel, Dex routing, Jammini history,
  role cards, and the old cooperation contract now live under
  `../archive_legacy/agent_communication_20260708/`.
- historical full ledgers live under `../archive_legacy/history_ledgers_20260628/`.
- `runtime/`: ignored local watchdog state/log output.

## Script Entry Points

```bash
docs/agent_communication/scripts/dex_agent_status.sh
docs/agent_communication/scripts/jammini_watchdog.sh --status
docs/agent_communication/scripts/jammini_delegate.sh --bootstrap --dry-run
docs/agent_communication/scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
docs/agent_communication/scripts/cpd_delegate.sh --status
docs/agent_communication/scripts/cpd_delegate.sh --probe
docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "changed files" --request "false confidence risk만 검토"
```

새 채팅에서 임의 bootstrap이나 watcher를 만들지 않는다. 활성 heartbeat는
기존 automation을 재사용하고, 실제 요청이 있을 때만 `cpd_delegate.sh`를
one-shot으로 실행한다.

Legacy wrappers remain under `ios/Scripts/` so older repo automation can keep
working, but the source files live here.

## KPD / Claude Code Route

`cpd_delegate.sh`는 Claude Code CLI를 KPD라는 bounded support delegate로
one-shot 실행한다. 기본 tool 권한은 `Read,Grep,Glob`이며 `Bash,Edit,Write`는
차단한다. KPD는 stdout/handoff만 반환하고 Dex가 결과를 검증·채택한다.

3분 heartbeat는 Codex 작업 automation이 handoff 상태만 확인하는 경로다.
KPD가 자체 timer나 watcher를 만들지 않으며, 변경이 없으면 repository 파일을
수정하지 않는다.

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
