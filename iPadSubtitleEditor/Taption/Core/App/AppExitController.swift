import Darwin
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

enum AppExitController {
    @MainActor
    static func requestHomeExit() {
        let application = UIApplication.shared
        let foregroundScene = application.connectedScenes.first { scene in
            scene.activationState == .foregroundActive || scene.activationState == .foregroundInactive
        }

        if let sceneSession = foregroundScene?.session {
            application.requestSceneSessionDestruction(sceneSession, options: nil) { _ in
                terminateProcess()
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            terminateProcess()
        }
    }

    private static func terminateProcess() {
        Darwin.exit(EXIT_SUCCESS)
    }
}
