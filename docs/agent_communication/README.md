# Jamini Communication Pack

이 폴더는 Taption 앱 기능과 직접 관련 없는 잼민이/Jammini 통신 레이어를
한곳에 모아 둔 참고 패키지다. 다른 프로젝트에서 잼민이 통신 구조를 옮겨갈
때 이 폴더를 우선 보면 된다.

## Contents

- `scripts/`: Antigravity/Jammini conversation routing, delegation, watchdog CLI.
- `sentinel/`: root workspace physical handoff index, role briefs, handoff files.
- `ios-sentinel/`: older iOS-local sentinel handoff channel kept for reference.
- `cooperation.md`: Dex/Jammini collaboration contract.
- `jammini_history.md`: compact latest collaboration history.
- historical `jammini_history_complete.md` / `jammini_history_old.md` ledgers
  live under `../archive_legacy/history_ledgers_20260628/`.
- `runtime/`: ignored local watchdog state/log output.

## Current Entry Points

```bash
docs/agent_communication/scripts/jammini_watchdog.sh --status
docs/agent_communication/scripts/jammini_delegate.sh --bootstrap --dry-run
docs/agent_communication/scripts/jammini_delegate.sh --role 서린 --scope "changed files" --request "false confidence risk만 검토"
```

Legacy wrappers remain under `ios/Scripts/` so older repo automation can keep
working, but the source files live here.

## Handoff Contract

Jammini support output should be written under:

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
