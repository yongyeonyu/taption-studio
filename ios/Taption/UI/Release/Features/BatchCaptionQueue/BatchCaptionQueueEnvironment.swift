import SwiftUI

struct BatchCaptionQueueCutExportPresentation {
    var isRunning = false
    var progress: Double = 0
    var cancel: () -> Void = {}
    var outputIsRunning = false
    var outputProgress: Double = 0
    var outputCancel: () -> Void = {}
}
private struct BatchCaptionQueueCutExportPresentationKey: EnvironmentKey {
    static let defaultValue = BatchCaptionQueueCutExportPresentation()
}

private struct BatchCaptionQueueCoordinatorKey: EnvironmentKey {
    static let defaultValue: BatchCaptionQueueCoordinator? = nil
}
private struct BatchCaptionQueueDocumentLockedKey: EnvironmentKey { static let defaultValue = false }
private struct BatchCaptionQueueModeKey: EnvironmentKey { static let defaultValue = false }
private struct BatchCaptionQueueRunningKey: EnvironmentKey { static let defaultValue = false }
private struct BatchCaptionQueueCanStartKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    var batchCaptionQueueCutExportPresentation: BatchCaptionQueueCutExportPresentation {
        get { self[BatchCaptionQueueCutExportPresentationKey.self] }
        set { self[BatchCaptionQueueCutExportPresentationKey.self] = newValue }
    }
    var batchCaptionQueueCoordinator: BatchCaptionQueueCoordinator? {
        get { self[BatchCaptionQueueCoordinatorKey.self] }
        set { self[BatchCaptionQueueCoordinatorKey.self] = newValue }
    }
    var batchCaptionQueueDocumentLocked: Bool {
        get { self[BatchCaptionQueueDocumentLockedKey.self] }
        set { self[BatchCaptionQueueDocumentLockedKey.self] = newValue }
    }
    var batchCaptionQueueMode: Bool {
        get { self[BatchCaptionQueueModeKey.self] }
        set { self[BatchCaptionQueueModeKey.self] = newValue }
    }
    var batchCaptionQueueRunning: Bool {
        get { self[BatchCaptionQueueRunningKey.self] }
        set { self[BatchCaptionQueueRunningKey.self] = newValue }
    }
    var batchCaptionQueueCanStart: Bool {
        get { self[BatchCaptionQueueCanStartKey.self] }
        set { self[BatchCaptionQueueCanStartKey.self] = newValue }
    }
}
