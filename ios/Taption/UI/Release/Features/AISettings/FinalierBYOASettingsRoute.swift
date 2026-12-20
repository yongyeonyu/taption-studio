import Foundation
import SwiftUI

/// This route only requests presentation. It carries no credentials or commands.
enum FinalierBYOASettingsRoute {
    static func accepts(_ url: URL) -> Bool {
        url.absoluteString == "bokki-byoa-finalier://connect"
    }
}

extension EnvironmentValues {
    @Entry var finalierAISettingsRequest: Binding<UUID?> = .constant(nil)
}
