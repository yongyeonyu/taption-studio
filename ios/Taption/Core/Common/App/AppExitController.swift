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
/// `openSceneSessions` must be ONE consistent snapshot: session and activation
/// state are captured pairwise because the UIKit collections are unordered and
/// two separate reads could disagree about ordering.
@MainActor
protocol AppExitSceneSessionSurface {
    associatedtype SceneSession
    var openSceneSessions: [(session: SceneSession, activationState: UIScene.ActivationState)] { get }
    func requestDestruction(of sessions: [SceneSession], restoring retainedSession: SceneSession)
}

extension UIApplication: AppExitSceneSessionSurface {
    var openSceneSessions: [(session: UISceneSession, activationState: UIScene.ActivationState)] {
        let connectedSnapshot = connectedScenes.map { scene in
            (session: scene.session, activationState: scene.activationState)
        }
        let connectedIdentifiers = Set(
            connectedSnapshot.map { $0.session.persistentIdentifier }
        )
        let detachedSnapshot: [(session: UISceneSession, activationState: UIScene.ActivationState)] =
            openSessions.compactMap { session in
                guard !connectedIdentifiers.contains(session.persistentIdentifier) else {
                    return nil
                }
                return (
                    session: session,
                    activationState: UIScene.ActivationState.unattached
                )
            }
        return connectedSnapshot + detachedSnapshot
    }

    func requestDestruction(of sessions: [UISceneSession], restoring retainedSession: UISceneSession) {
        #if DEBUG
        AppExitUITestProbeState.lastDestructionError = nil
        #endif
        Task { @MainActor in
            for session in sessions where self.containsSceneSession(session) {
                guard await self.activateSceneSessionIfNeeded(session) else { continue }
                try? await Task.sleep(nanoseconds: 100_000_000)
                self.requestConnectedSceneDestruction(of: session)
                guard await self.waitForSceneSessionDestruction(session) else { continue }
            }
            self.restoreSceneSessionIfNeeded(retainedSession)
        }
    }

    private func activateSceneSessionIfNeeded(_ session: UISceneSession) async -> Bool {
        if connectedScenes.contains(where: { scene in
            scene.session.persistentIdentifier == session.persistentIdentifier
                && scene.activationState == .foregroundActive
        }) {
            return true
        }
        requestSceneSessionActivation(
            session,
            userActivity: nil,
            options: nil,
            errorHandler: { error in
                #if DEBUG
                AppExitUITestProbeState.lastDestructionError = error.localizedDescription
                #endif
            }
        )
        for _ in 0..<30 {
            if connectedScenes.contains(where: { scene in
                scene.session.persistentIdentifier == session.persistentIdentifier
                    && scene.activationState == .foregroundActive
            }) {
                return true
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #if DEBUG
        AppExitUITestProbeState.lastDestructionError = "scene_activation_timeout"
        #endif
        return false
    }

    private func requestConnectedSceneDestruction(of session: UISceneSession) {
        requestSceneSessionDestruction(
            session,
            options: nil,
            errorHandler: { error in
                #if DEBUG
                AppExitUITestProbeState.lastDestructionError = error.localizedDescription
                #endif
            }
        )
    }

    private func waitForSceneSessionDestruction(_ session: UISceneSession) async -> Bool {
        for _ in 0..<30 {
            if !containsSceneSession(session) {
                return true
            }
            try? await Task.sleep(nanoseconds: 100_000_000)
        }
        #if DEBUG
        AppExitUITestProbeState.lastDestructionError = "scene_destruction_timeout"
        #endif
        return false
    }

    private func restoreSceneSessionIfNeeded(_ session: UISceneSession) {
        guard containsSceneSession(session) else { return }
        guard !connectedScenes.contains(where: { scene in
            scene.session.persistentIdentifier == session.persistentIdentifier
                && scene.activationState == .foregroundActive
        }) else { return }
        requestSceneSessionActivation(
            session,
            userActivity: nil,
            options: nil,
            errorHandler: { error in
                #if DEBUG
                AppExitUITestProbeState.lastDestructionError = error.localizedDescription
                #endif
            }
        )
    }

    private func containsSceneSession(_ session: UISceneSession) -> Bool {
        let identifier = session.persistentIdentifier
        return openSessions.contains(where: { $0.persistentIdentifier == identifier })
            || connectedScenes.contains(where: {
                $0.session.persistentIdentifier == identifier
            })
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

    /// Requests destruction of every open scene session except the
    /// retained (foreground) one and returns how many destruction requests
    /// were issued.
    @MainActor
    @discardableResult
    static func requestHomeExit<Surface: AppExitSceneSessionSurface>(via surface: Surface) -> Int {
        let snapshot = surface.openSceneSessions
        #if DEBUG
        AppExitUITestProbeState.lastSnapshotCount = snapshot.count
        #endif
        let retainedIndex = AppExitScenePartitionPolicy.retainedSceneIndex(
            activationStates: snapshot.map(\.activationState)
        )
        guard let retainedIndex else { return 0 }
        let sessionsToDestroy = snapshot.enumerated().compactMap { index, entry in
            index == retainedIndex ? nil : entry.session
        }
        if !sessionsToDestroy.isEmpty {
            surface.requestDestruction(
                of: sessionsToDestroy,
                restoring: snapshot[retainedIndex].session
            )
        }
        let requestedCount = sessionsToDestroy.count
        #if DEBUG
        AppExitUITestProbeState.lastRequestedDestructionCount = requestedCount
        #endif
        return requestedCount
    }
}

#if DEBUG
@MainActor
enum AppExitUITestProbeState {
    static var lastSnapshotCount = 0
    static var lastRequestedDestructionCount = 0
    static var lastDestructionError: String?
}
#endif
