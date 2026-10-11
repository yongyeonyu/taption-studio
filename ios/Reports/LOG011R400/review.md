# LOG011R400 review

Three independent read-only Luna reviews covered keyboard/caret/popup ownership, diagnostic ordering/privacy/document history, and JSON-backed shortcut Help/localization.

- Confirmed and fixed: InteractionDiagnosticsLogger checked its 1-second interval only when another event arrived. A final batch below the 8-record threshold could stay buffered while the app was idle. One lock-owned deadline now drains it on the serial writer queue; generation invalidates an old cancelled callback.
- New diagnostics record control-key phases, selection/marked UTF-16 ranges, focus and synchronization status, text-change outcomes, source revisions and undo/redo focus. Body strings and printable key codes are never added. Existing async writers, size caps and gesture sampling remain.
- No-op and missing-target edits have an empty mutation ID; a successful changed revision links to the existing presentation publication event. No history schema was changed.
- Final read-only concurrency review found no confirmed race or lock inversion. The concurrent log/flush test checks ordered unique records but is not a deterministic scheduler-race proof; sparse-tail and discard tests independently exercise the deadline.
- Follow-up keyboard review found a locked-input bypass: direct Shift+Enter checked only UITextView.isEditable, while the parent lock lived in the delegate. The native view now receives the same lock on make/update and rejects direct soft breaks without losing focus. A mounted lock/unlock/relock test passed.
- Initial keyboard review found no confirmed pre-existing behavior defect in the scoped F2/Enter/Shift+Enter/Esc/Shift-arrows/caret paths. Help catalog keys and shipped languages are present. A hypothetical missing/corrupt full catalog was not treated as a reproduced blank-copy regression or expanded into unrelated UI changes.

## Evidence

Source unit tests: focused-r2.xcresult; exact 79 requested selectors executed and passed, none failed/skipped/missing. This includes 7 new tests and the relevant existing input/model/privacy checks. Simulator/runtime, candidate build/install and physical observation are recorded separately in result.md.
