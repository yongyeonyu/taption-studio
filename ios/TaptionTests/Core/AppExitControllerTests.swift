import Foundation
import Testing
@testable import Taption

@MainActor
private final class FakeSceneSessionSurface: AppExitSceneSessionSurface {
    struct Session: Equatable {
        let id: Int
    }

    var sessions: [Session]
    private(set) var destructionRequests: [Session] = []

    init(sessionCount: Int) {
        sessions = (0..<sessionCount).map(Session.init)
    }

    var connectedSceneSessions: [Session] { sessions }

    func requestDestruction(of session: Session) {
        destructionRequests.append(session)
    }
}

struct AppExitControllerTests {
    @Test @MainActor func homeExitRequestsDestructionOfEveryConnectedSession() {
        let surface = FakeSceneSessionSurface(sessionCount: 3)

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 3)
        #expect(surface.destructionRequests == surface.sessions)
    }

    @Test @MainActor func homeExitCoversBackgroundScenesBeyondTheForegroundOne() {
        // Multi-scene regression shape: a foreground editor scene plus a
        // second (encoder/export) scene must BOTH receive destruction
        // requests — the old implementation destroyed only the foreground
        // scene and force-killed the process.
        let surface = FakeSceneSessionSurface(sessionCount: 2)

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 2)
        #expect(surface.destructionRequests.count == surface.sessions.count)
    }

    @Test @MainActor func homeExitWithoutConnectedScenesRequestsNothing() {
        let surface = FakeSceneSessionSurface(sessionCount: 0)

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 0)
        #expect(surface.destructionRequests.isEmpty)
    }
}
