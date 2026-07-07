import Foundation
import Testing
@testable import Taption

struct ProofSessionLogResetPolicyTests {
    @Test func defaultsOffInTestEnvironment() {
        // No AISS_PROOF_SESSION_LOG_RESET set in the test host => off.
        #expect(ProofSessionLogResetPolicy.isEnabled == false)
    }

    @Test func truncateIsNoOpWhenDisabled() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("proof-log-reset-\(UUID().uuidString).jsonl")
        let original = Data("{\"event\":\"x\"}\n".utf8)
        try original.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        // Flag off (default) => existing log must be left untouched.
        ProofSessionLogResetPolicy.truncateIfEnabled(url)

        let after = try Data(contentsOf: url)
        #expect(after == original)
    }
}
