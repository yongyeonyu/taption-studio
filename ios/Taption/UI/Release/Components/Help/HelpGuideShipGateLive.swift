import UIKit

/// Binds the pure ship gate to the running app: the asset catalog, the shortcut
/// catalog, the gesture spec catalog and the localization tables.
extension HelpGuideShipGateContext {
    nonisolated static func live(bundle: Bundle = .main) -> HelpGuideShipGateContext {
        let shortcutIDs = Set(
            KeyboardShortcutCatalog.helpSections().flatMap(\.entries).map(\.id)
        )
        return HelpGuideShipGateContext(
            imageExists: { UIImage(named: $0, in: bundle, compatibleWith: nil) != nil },
            knownShortcutIDs: shortcutIDs,
            gestureSpecExists: { HelpGestureSpecCatalog.spec(for: $0) != nil },
            copy: { language, key in
                let text = AppUILocalization(language: language).text(key: key, source: "")
                return text.isEmpty || text == key ? nil : text
            }
        )
    }
}

extension HelpGuideShipGate {
    /// The bundled guide, or `nil` when this build refuses it (public channel
    /// with an unfinished step). Help then keeps the previous layout.
    nonisolated static func shippableBundledManifest(
        channel: AppChannel = AppEnvironment.current.channel
    ) -> HelpGuideManifest? {
        presentableManifest(
            HelpGuideManifestLoader.bundled,
            channel: channel,
            context: .live()
        )
    }
}
