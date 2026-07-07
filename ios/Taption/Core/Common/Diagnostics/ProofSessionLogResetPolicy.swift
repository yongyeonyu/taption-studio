import Foundation

/// NLE render-engine overhaul — CPU/render proof unblock.
///
/// The connected-iPad CPU/render p95 proof was BLOCKED because the
/// app-container automation logs accumulate across sessions
/// (`latest.jsonl` ~36 MB, `input.jsonl` ~183 MB) and the CoreDevice
/// file copy times out. This policy lets a proof run start each log fresh so
/// the session's file stays small and copies cleanly — WITHOUT changing the
/// log schema (analyzers parse it identically).
///
/// Launch-frozen, default OFF: normal runs keep accumulating logs exactly as
/// before. Set `AISS_PROOF_SESSION_LOG_RESET=1` for a proof session to
/// truncate the automation logs once at launch (session-scoped).
nonisolated enum ProofSessionLogResetPolicy {
    nonisolated static let isEnabled: Bool = {
        guard let rawValue = getenv("AISS_PROOF_SESSION_LOG_RESET") else {
            return false
        }
        switch String(cString: rawValue).lowercased() {
        case "1", "true", "yes", "on":
            return true
        default:
            return false
        }
    }()

    /// Truncates `url` to empty once when the proof-session reset flag is on.
    /// No-op (and never throws) otherwise, so it is safe to call from a
    /// diagnostics logger initializer.
    nonisolated static func truncateIfEnabled(_ url: URL) {
        guard isEnabled else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? Data().write(to: url, options: .atomic)
    }
}
