import XCTest
@testable import Taption

final class TimelineDiagnosticsLogThrottleTests: XCTestCase {
    func testThrottleLogsFirstSampleAndIdentityChangesImmediately() {
        var throttle = TimelineDiagnosticsLogThrottle(minimumInterval: 1.0)

        XCTAssertTrue(throttle.shouldLog(role: "representative", identitySignature: "a", geometrySignature: "x", now: 10.0))
        XCTAssertFalse(throttle.shouldLog(role: "representative", identitySignature: "a", geometrySignature: "y", now: 10.2))
        XCTAssertTrue(throttle.shouldLog(role: "representative", identitySignature: "b", geometrySignature: "z", now: 10.3))
    }

    func testThrottleLogsGeometryChangesAfterInterval() {
        var throttle = TimelineDiagnosticsLogThrottle(minimumInterval: 1.0)

        XCTAssertTrue(throttle.shouldLog(role: "moving_arrow", identitySignature: "a", geometrySignature: "x", now: 20.0))
        XCTAssertFalse(throttle.shouldLog(role: "moving_arrow", identitySignature: "a", geometrySignature: "y", now: 20.9))
        XCTAssertTrue(throttle.shouldLog(role: "moving_arrow", identitySignature: "a", geometrySignature: "y", now: 21.0))
        XCTAssertFalse(throttle.shouldLog(role: "moving_arrow", identitySignature: "a", geometrySignature: "y", now: 22.5))
    }
}
