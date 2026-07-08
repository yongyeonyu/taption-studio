# Dex Agent Routing

이 문서는 덱스가 크피디와 Codex 보조 1/2/3을 주고받을 때 쓰는
정식 라우팅 규칙이다. UI에 직접 타이핑하는 화면 조작은 보조 수단이며,
source of truth는 아래 채널과 회수 산출물이다.

## Channel Map

| 대상 | 보내기 | 회수 | source of truth |
| --- | --- | --- | --- |
| 크피디(KPD) | `docs/agent_communication/scripts/cpd_delegate.sh` | `docs/agent_communication/sentinel/handoffs/*.md` | 물리 handoff 파일 + Dex 판정 |
| 보조 개발 채팅1 | `codex_app.send_message_to_thread` | `codex_app.read_thread` | thread 응답 + branch/worktree proof |
| 보조 개발 채팅2 | `codex_app.send_message_to_thread` | `codex_app.read_thread` | thread 응답 + branch/worktree proof |
| 보조 개발 채팅3 | `codex_app.send_message_to_thread` | `codex_app.read_thread` | thread 응답 + branch/worktree proof |
| 화면 확인 | Chronicle/screen check | 현재 화면 snapshot | 보조 컨텍스트 only |

Codex app thread tools are not shell commands. Shell scripts may print the
thread ids and status checklist, but Dex must use the app tool call to send or
read Codex worker messages.

## Thread IDs

| 이름 | thread id |
| --- | --- |
| Root integration | `019f3344-fd33-7af2-87e6-2ac8d4eec0b7` |
| Action-item intake | `019f37a6-0064-7c30-bba8-96b003c42d72` |
| 보조 개발 채팅1 | `019f3489-ba76-7c53-8feb-1084f2e33c5f` |
| 보조 개발 채팅2 | `019f3738-cb43-7b43-a899-4530b889c3d5` |
| 보조 개발 채팅3 | `019f376a-328e-7d11-98d2-d63453af7e09` |

## Standard Loop

1. Check workspace safety first.

```bash
git status --short --branch
docs/agent_communication/scripts/dex_agent_status.sh
```

2. Send bounded work only through the official channel.

KPD:

```bash
docs/agent_communication/scripts/cpd_delegate.sh \
  --role 크피디 \
  --scope "narrow scope" \
  --request "bounded support request"
```

Codex workers:

```text
codex_app.send_message_to_thread(threadId: <worker-thread-id>, prompt: <bounded packet>)
```

3. Collect through official return paths.

KPD:

```bash
ls -t docs/agent_communication/sentinel/handoffs/*.md | head
sed -n '1,220p' docs/agent_communication/sentinel/handoffs/<handoff>.md
```

Codex workers:

```text
codex_app.read_thread(threadId: <worker-thread-id>, turnLimit: 8)
```

4. Dex classifies every returned packet before adopting it.

Allowed verdicts:

- `채택`
- `수정채택`
- `보류`
- `폐기`

No delegate output is complete just because it exists. It is complete only after
Dex reviews it against current code, current queue, and proof boundaries.

## Packet Template

```text
DEX_WORK_PACKET
Owner: Dex
Target: <KPD|보조1|보조2|보조3>
Action item: <ACTION_ITEMS item id/title>
Scope:
- Files allowed:
- Files forbidden:
- Branch/worktree:
Request:
- <bounded task>
Proof required:
- <read-only review|focused test|generic build|device log gate>
Return:
- concise conclusion first
- touched/read files
- branch/commit if any
- proof commands/results
- remaining risk
```

## Safety Rules

- Preserve unrelated dirty changes.
- Do not use `git add -A`; stage exact files only.
- Do not let a helper thread merge, push, release, or close an item.
- Do not treat screen inspection as source of truth. It can explain what is on
  the user desktop, but the durable result must be a thread read, handoff file,
  log, branch, commit, or proof artifact.
- If the root worktree is dirty or behind, use an isolated worktree for source
  work and keep root coordination commits exact-file staged.
- KPD lane branches are advisory until Dex integrates them.
- Codex worker branch pushes are advisory until Dex reviews them.

## Status Script

`docs/agent_communication/scripts/dex_agent_status.sh` is read-only. It reports:

- root git status
- CPD/KPD route status
- known Codex worker thread ids
- latest sentinel handoffs
- handoff index pointer
- local Chronicle screen freshness if available

It intentionally does not send Codex worker prompts because `codex_app` tool
calls are app-level actions, not shell commands.
