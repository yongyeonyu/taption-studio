import Foundation
import UIKit

@MainActor
protocol AppExitRequesting {
    func requestAppExit()
}

struct SystemAppExitRequester: AppExitRequesting {
    func requestAppExit() {
        AppExitController.requestHomeExit()
    }
}

/// Scene-session surface consumed by `AppExitController`, abstracted so the
/// destruction fan-out is unit-testable without `UIApplication`.
@MainActor
protocol AppExitSceneSessionSurface {
    associatedtype SceneSession
    var connectedSceneSessions: [SceneSession] { get }
    func requestDestruction(of session: SceneSession)
}

extension UIApplication: AppExitSceneSessionSurface {
    var connectedSceneSessions: [UISceneSession] {
        connectedScenes.map(\.session)
    }

    func requestDestruction(of session: UISceneSession) {
        requestSceneSessionDestruction(session, options: nil, errorHandler: nil)
    }
}

enum AppExitController {
    /// Exit = go Home. Requests destruction of every connected scene session
    /// (not just the foreground one) and leaves process lifetime to iOS.
    /// Forcing termination here (`exit()`) violates the HIG, is an App Review
    /// risk, and races multi-scene teardown so a second scene (e.g. the
    /// encoder window) survives as a leftover window beside the home screen.
    @MainActor
    static func requestHomeExit() {
        requestHomeExit(via: UIApplication.shared)
    }

    @MainActor
    @discardableResult
    static func requestHomeExit<Surface: AppExitSceneSessionSurface>(via surface: Surface) -> Int {
        let sessions = surface.connectedSceneSessions
        for session in sessions {
            surface.requestDestruction(of: session)
        }
        return sessions.count
    }
}
