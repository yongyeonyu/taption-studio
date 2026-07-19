import Foundation

extension ContentViewModel {
    var surfaceMode: ProductSurfaceMode {
        productManager.surfaceMode
    }

    func toggleAdminMode() {
        guard appEnvironment.supportsInternalBuildControls else { return }
        let nextMode = !(AppEnvironment.adminModeOverride ?? false)
        AppEnvironment.adminModeOverride = nextMode
        statusMessage = nextMode ? "Admin Mode Enabled" : "Admin Mode Disabled"
    }
}
