import Foundation

public enum TestConsoleRunStatus: String, Equatable, Sendable {
    case completed
    case failed
    case aborted
    case blocked
}

public enum TestConsoleRunRequest {
    public static func runID(plan: BetaDeviceTestPlan, now: Date) -> String {
        "console-\(plan.rawValue)-\(BetaDeviceTestRunStore.compactUTCTimestamp(from: now))"
    }

    public static func environment(
        plan: BetaDeviceTestPlan,
        runID: String,
        extraEnvironment: [String: String],
        processEnvironment: [String: String]
    ) -> [String: String] {
        var environment = processEnvironment
        for (key, value) in extraEnvironment {
            environment[key] = value
        }
        environment["TAPTION_BETA_DEVICE_TEST_PLAN"] = plan.rawValue
        environment["TAPTION_BETA_DEVICE_TEST_DIRECTORY"] =
            "\(BetaDeviceTestPlanRequestChannel.runDirectoryRootRelativePath)/\(runID)"
        environment["TAPTION_BETA_DEVICE_TEST"] = "1"
        return environment
    }

    public static func status(
        from status: BetaDeviceTestRunStore.Outcome.Status
    ) -> TestConsoleRunStatus {
        switch status {
        case .completed:
            .completed
        case .failed:
            .failed
        case .aborted:
            .aborted
        }
    }
}
