import SwiftUI

private struct EditorInterfaceSettingsEnvironmentKey: EnvironmentKey {
    static let defaultValue = EditorInterfaceSettings.factoryDefault
}

extension EnvironmentValues {
    var editorInterfaceSettings: EditorInterfaceSettings {
        get { self[EditorInterfaceSettingsEnvironmentKey.self] }
        set { self[EditorInterfaceSettingsEnvironmentKey.self] = newValue }
    }
}
