import Foundation
import Testing
import UIKit
@testable import Taption

@MainActor
private final class FakeSceneSessionSurface: AppExitSceneSessionSurface {
    struct Session: Equatable {
        let id: Int
    }

    var scenes: [(session: Session, activationState: UIScene.ActivationState)] = []
    private(set) var destructionRequests: [Session] = []
    private(set) var restorationRequests: [Session] = []

    var openSceneSessions: [(session: Session, activationState: UIScene.ActivationState)] {
        scenes
    }

    func requestDestruction(of sessions: [Session], restoring retainedSession: Session) {
        destructionRequests.append(contentsOf: sessions)
        restorationRequests.append(retainedSession)
    }
}

// Owner decision (2026-07-16, option A): Exit = destroy every SECONDARY scene
// session and keep the scene hosting the exit tap on the app's own home
// screen. iOS offers no public API that moves the app out of the foreground.
struct AppExitControllerTests {
    @Test @MainActor func homeExitKeepsTheForegroundSceneAndDestroysSecondaries() {
        let surface = FakeSceneSessionSurface()
        surface.scenes = [
            (session: .init(id: 0), activationState: .unattached),
            (session: .init(id: 1), activationState: .foregroundActive),
            (session: .init(id: 2), activationState: .unattached)
        ]

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 2)
        #expect(surface.destructionRequests == [.init(id: 0), .init(id: 2)])
        #expect(surface.restorationRequests == [.init(id: 1)])
    }

    @Test @MainActor func homeExitWithSingleForegroundSceneDestroysNothing() {
        // iPhone shape (the v289 FAIL scenario): with only the hosting scene
        // connected, exit must not tear down the scene the user is looking
        // at — the app simply stays on its own home screen.
        let surface = FakeSceneSessionSurface()
        surface.scenes = [(session: .init(id: 0), activationState: .foregroundActive)]

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 0)
        #expect(surface.destructionRequests.isEmpty)
        #expect(surface.restorationRequests.isEmpty)
    }

    @Test @MainActor func homeExitRetainsForegroundInactiveWhenNoActiveScene() {
        let surface = FakeSceneSessionSurface()
        surface.scenes = [
            (session: .init(id: 0), activationState: .background),
            (session: .init(id: 1), activationState: .foregroundInactive)
        ]

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 1)
        #expect(surface.destructionRequests == [.init(id: 0)])
        #expect(surface.restorationRequests == [.init(id: 1)])
    }

    @Test @MainActor func homeExitNeverDestroysEveryScene() {
        // Defensive shape: no foreground scene at all — the first scene is
        // retained so exit can never leave the app with zero scenes.
        let surface = FakeSceneSessionSurface()
        surface.scenes = [
            (session: .init(id: 0), activationState: .background),
            (session: .init(id: 1), activationState: .background)
        ]

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 1)
        #expect(surface.destructionRequests == [.init(id: 1)])
        #expect(surface.restorationRequests == [.init(id: 0)])
    }

    @Test @MainActor func homeExitWithoutConnectedScenesRequestsNothing() {
        let surface = FakeSceneSessionSurface()

        let requestedCount = AppExitController.requestHomeExit(via: surface)

        #expect(requestedCount == 0)
        #expect(surface.destructionRequests.isEmpty)
        #expect(surface.restorationRequests.isEmpty)
    }
}
