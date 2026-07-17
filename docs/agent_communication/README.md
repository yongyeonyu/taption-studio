# Agent Communication Pack

이 폴더는 Taption 앱 기능과 직접 관련 없는 agent 통신 레이어를 한곳에 모아
둔 패키지다. 대표님의 `2026-07-17` 지시로 KPD 통신은 recurring heartbeat와
Git outbox poller를 종료하고 repo-local script one-shot으로 완전 전환했다.
역할 재정의 후 KPD는 코드 수정·머지·브랜치·버전·main commit/push를 담당하고,
Dex는 다운로드·컴파일·테스트·기기 검증과 결과 회신을 담당한다. Jammini/Antigravity는
계속 휴직 상태다.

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
docs/agent_communication/scripts/cpd_delegate.sh --role 크피디 --scope "changed files" --request "false confidence risk만 검토" --file "path/to/file"
docs/agent_communication/scripts/cpd_delegate.sh --probe  # explicit connectivity diagnostic only
```

KPD 통신은 아래 순서로 한 번만 실행한다.

1. `dex_agent_status.sh`로 Git/KPD CLI/latest handoff 상태 확인.
2. `cpd_delegate.sh --role ... --scope ... --request ... [--file ...]` 실행.
3. stdout이 가리키는 KPD handoff packet을 검토.
4. Dex가 지정된 버전을 다운로드·컴파일·테스트·기기 검증하고 결과를 회신.

새 채팅에서 임의 bootstrap, heartbeat, outbox poller, watcher를 만들지 않는다.
`--probe`도 대표님 요청이나 실제 통신 장애 진단이 있을 때만 one-shot으로 실행한다.

Legacy wrappers remain under `ios/Scripts/` so older repo automation can keep
working, but the source files live here.

## KPD / Claude Code Route

`cpd_delegate.sh`는 Claude Code CLI를 KPD 구현·통합 delegate로 one-shot 실행한다.
KPD는 요청 범위 안에서 `Read,Grep,Glob,Bash,Edit,Write`를 사용할 수 있고,
결과는 지정된 handoff에 남긴다. Dex는 KPD가 지정한 버전을 다운로드·컴파일·
테스트·기기 검증하고 결과를 회신한다.

KPD 호출은 각 요청마다 명시적으로 종료되는 one-shot이다. KPD와 Dex 어느 쪽도
recurring timer, background watcher, idle ping, Git branch outbox polling을
통신 수단으로 사용하지 않는다.

## Handoff Contract

Current KPD handoff packets may stay under:

```text
docs/agent_communication/sentinel/handoffs/*.md
```

The index file is:

```text
docs/agent_communication/sentinel/handoff.md
```

`docs/handoff/kpd_outbox.md`, `dex_outbox.md`, `kpd_heartbeat.md`,
`dex_heartbeat.md`, `kpd_dex_channel.md`는 전환 전 기록을 보존하는 legacy
read-only surface다. 새 요청, 응답, ACK, 활동 판정에 사용하지 않는다.

Keep the active index compact. Historical packet files and pre-compaction
indexes are archived under:

```text
docs/archive_legacy/handoff_packets_20260628/
docs/archive_legacy/handoff_packets_20260708/
```
