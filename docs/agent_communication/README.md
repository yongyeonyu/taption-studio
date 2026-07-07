# Agent Communication Pack

이 폴더는 Taption 앱 기능과 직접 관련 없는 agent 통신 레이어를 한곳에 모아
둔 참고 패키지다. Jammini/Antigravity 라우팅과 크피디(Claude Code) 로컬
delegate 라우팅을 함께 관리한다.

## Contents

- `scripts/`: Antigravity/Jammini conversation routing, Claude Code/KPD delegation, watchdog CLI.
- `sentinel/`: root workspace physical handoff index, role briefs, handoff files.
- `ios-sentinel/`: older iOS-local sentinel handoff channel kept for reference.
- `cooperation.md`: Dex/Jammini collaboration contract.
- `jammini_history.md`: compact latest collaboration history.
- historical `jammini_history_complete.md` / `jammini_history_old.md` ledgers
  live under `../archive_legacy/history_ledgers_20260628/`.
- `runtime/`: ignored local watchdog state/log output.

## Current Entry Points

```bash
docs/agent_communication/scripts/dex_agent_status.sh
docs/agent_communication/scripts/jammini_watchdog.sh --status
docs/agent_communication/scripts/jammini_delegate.sh --bootstrap --dry-run
docs/agent_communication/scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
docs/agent_communication/scripts/cpd_delegate.sh --status
docs/agent_communication/scripts/cpd_delegate.sh --probe
docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "changed files" --request "false confidence risk만 검토"
```

Dex-managed Codex helper threads use app-level tools, not shell commands:

```text
codex_app.send_message_to_thread(threadId: <worker-thread-id>, prompt: <packet>)
codex_app.read_thread(threadId: <worker-thread-id>, turnLimit: 8)
```

See `DEX_AGENT_ROUTING.md` for worker thread ids, the packet template, and the
official send/receive loop.

Legacy wrappers remain under `ios/Scripts/` so older repo automation can keep
working, but the source files live here.

## KPD / Claude Code Route

크피디는 Claude Code CLI를 로컬 worker로 실행한다. 기본 실행 파일 탐색 순서는
`CLAUDE_CODE_BIN`, `PATH`의 `claude`, `$HOME/.local/bin/claude`다.

`cpd_delegate.sh`는 Claude Code에 prompt를 stdin으로 전달하고 JSON result를
받은 뒤, 결과 본문을 물리 handoff 파일로 저장한다. Claude Code에는 기본적으로
`Read,Grep,Glob`만 허용하고 `Bash,Edit,Write`는 막아 둔다. 즉 크피디는 파일을
직접 수정하지 않고, 덱스 wrapper가 결과를 회수한다.

## Handoff Contract

Jammini and KPD support output should be written under:

```text
docs/agent_communication/sentinel/handoffs/*.md
```

The index file is:

```text
docs/agent_communication/sentinel/handoff.md
```

Keep the active index compact. Historical packet files and the pre-compaction
full index are archived under:

```text
docs/archive_legacy/handoff_packets_20260628/
```
