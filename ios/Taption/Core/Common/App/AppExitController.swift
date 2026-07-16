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
/// secondary-scene cleanup is unit-testable without `UIApplication`.
/// `connectedSceneSessions` must be ONE consistent snapshot: session and
/// activation state are captured pairwise because
/// `UIApplication.connectedScenes` is an unordered `Set` and two separate
/// reads could disagree about ordering.
@MainActor
protocol AppExitSceneSessionSurface {
    associatedtype SceneSession
    var connectedSceneSessions: [(session: SceneSession, activationState: UIScene.ActivationState)] { get }
    func requestDestruction(of session: SceneSession)
}

extension UIApplication: AppExitSceneSessionSurface {
    var connectedSceneSessions: [(session: UISceneSession, activationState: UIScene.ActivationState)] {
        connectedScenes.map { scene in
            (session: scene.session, activationState: scene.activationState)
        }
    }

    func requestDestruction(of session: UISceneSession) {
        requestSceneSessionDestruction(session, options: nil, errorHandler: nil)
    }
}

/// Which scene survives an app exit: the one hosting the user's exit tap.
enum AppExitScenePartitionPolicy {
    /// Index of the scene to retain. Prefers the foreground-active scene,
    /// then foreground-inactive; if nothing is foreground (defensive — the
    /// exit tap should always come from a foreground scene) the first scene
    /// is retained so exit can never destroy every scene.
    nonisolated static func retainedSceneIndex(
        activationStates: [UIScene.ActivationState]
    ) -> Int? {
        activationStates.firstIndex(of: .foregroundActive)
            ?? activationStates.firstIndex(of: .foregroundInactive)
            ?? (activationStates.isEmpty ? nil : 0)
    }
}

enum AppExitController {
    /// Owner decision (2026-07-16, option A): Exit means "clean up every
    /// secondary scene and stay on the app's own home screen". iOS has no
    /// public API that moves an app out of the foreground — v289 device
    /// evidence showed that destroying the last scene session leaves the app
    /// on screen — so the hosting scene is retained and returning to the iOS
    /// Home Screen stays a user gesture. `Darwin.exit` and private suspend
    /// selectors remain banned (HIG / App Review risk).
    @MainActor
    static func requestHomeExit() {
        requestHomeExit(via: UIApplication.shared)
    }

    /// Requests destruction of every connected scene session except the
    /// retained (foreground) one and returns how many destruction requests
    /// were issued.
    @MainActor
    @discardableResult
    static func requestHomeExit<Surface: AppExitSceneSessionSurface>(via surface: Surface) -> Int {
        let snapshot = surface.connectedSceneSessions
        let retainedIndex = AppExitScenePartitionPolicy.retainedSceneIndex(
            activationStates: snapshot.map(\.activationState)
        )
        var requestedCount = 0
        for (index, entry) in snapshot.enumerated() where index != retainedIndex {
            surface.requestDestruction(of: entry.session)
            requestedCount += 1
        }
        return requestedCount
    }
}
