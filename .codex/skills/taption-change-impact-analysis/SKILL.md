---
name: taption-change-impact-analysis
description: Analyze Taption code-change scope and regression risk before implementation, then report actual impact and evidence after implementation.
---

# Taption Change Impact Analysis

Use this skill before and after Taption product-code, script, build-setting,
persistence, performance, UI, playback, timeline, keyboard, export or codec
changes.

For docs-only work, use the shortened LOW path. Do not expand a narrow request
into a whole-repository audit.

## Required references

Read only what the task needs, in this order:

1. `AGENTS.md`
2. `docs/project_reference/term_mapping.md` when the user term needs mapping
3. `docs/project_reference/CODEMAP.md`
4. `docs/workflow_operations/CHANGE_IMPACT_ANALYSIS.md`
5. `docs/quality_validation/VALIDATION.md`
6. `docs/planning_queue/ACTION_ITEMS.md` only when the request belongs to the live queue

Do not read archive history before identifying the current owner.

## Before implementation

1. State the problem, user-visible change, completion condition and explicit
   non-goals.
2. Find the closest owner in `CODEMAP.md`.
3. Search the relevant symbol definition and all references with `rg`.
4. Trace direct callers, callees, shared state, callbacks, notifications,
   bindings, tasks and persistence seams.
5. Find the directly related tests, mocks, fixtures and available device proof.
6. Classify the change:
   - `LOW`: local text/docs/constant or isolated behavior with no shared data flow.
   - `MEDIUM`: existing state, file handling, multi-file UI or owner seam changes.
   - `HIGH`: persistence, frame timing, export geometry, keyboard responder,
     concurrency/background work, codec route, shared state or data integrity.
7. Choose the smallest validation radius that can prove the changed owner and
   its direct seams.
8. Emit the required report before editing.

```text
[변경 영향도 분석]

- 작업 목적:
- 위험도: LOW / MEDIUM / HIGH
- 직접 수정 예정 파일:
- 간접 영향 모듈:
- 영향받는 실행 경로:
- 호환성 위험:
- 성능 위험:
- 데이터 또는 파일 손상 위험:
- 검증 계획:
- 변경하지 않을 영역:
```

LOW work may shorten the report. MEDIUM/HIGH work must name real files and
execution paths.

## Taption-specific gates

Apply only gates connected to the task.

- Frame/timing: preserve source FPS and exact 1-frame boundaries at
  `23.976/24/25/29.97/30/50/59.94/60fps`.
- Player/export: compare text, style, size, position, width, orientation and
  resolution mapping.
- Project persistence: separate FCPXML, latest SRT, explicit-save backup,
  settings, manifest and external source-media reference.
- Keyboard: separate software/hardware input, persistent editing, transient
  playback input, responder transfer and explicit hide.
- Timeline: separate drag preview, release commit, zoom LOD, selection, snap and
  cache invalidation.
- Performance: inspect hot-path frequency, main-thread work, task fan-out,
  cache invalidation and memory bounds.
- Device: do not replace required connected-device behavior proof with a build
  or simulator result.
- Release: report tests, generic build, archive, export, upload and Apple
  processing as separate states.

## Implementation guardrails

- Touch only the approved owner and necessary direct seams.
- Preserve unrelated dirty changes.
- Do not combine behavior changes with broad architecture cleanup.
- Do not remove fallback or compatibility behavior without a current contract.
- Do not silently ignore integrity or user-result errors.
- Best-effort diagnostic or rollback cleanup is allowed only when it cannot
  corrupt the primary result.
- Do not add unbounded logs to frame, drag, render or playback hot paths.
- Do not claim performance improvement without measurable evidence.

## After implementation

1. Compare the actual changed files with the pre-change scope.
2. Record any indirect impact discovered during implementation.
3. Run only the planned proof radius unless the user or a failure requires
   expansion.
4. Keep unit tests, build, simulator, device behavior and release state
   separate.
5. List unrun or blocked checks honestly.
6. Emit:

```text
[변경 결과]

- 실제 수정 파일:
- 핵심 변경 내용:
- 확인된 간접 영향:
- 실행한 빌드 또는 테스트:
- 검증 결과:
- 성능 영향:
- 남아 있는 위험:
- 수동 확인이 필요한 항목:
```

## Efficient search examples

```bash
rg -n "TargetSymbol" ios/Taption ios/TaptionTests ios/TaptionUITests
rg -n "NotificationName|CallbackName|BindingName" ios/Taption
git diff --name-only
git diff --check
```

Avoid `ls -R`, broad archive scans and a full-source reread when the owner path
is already known.
