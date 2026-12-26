import SwiftUI

/// Leaf status-message observer for `EditorCanvasView`'s phone toast channel.
/// Observes `EditorStatusMessageStore` without invalidating `EditorCanvasView`.
struct EditorPhoneStatusToastBridge: ViewModifier {
    @ObservedObject var statusMessageStore: EditorStatusMessageStore
    let statusMessageOverride: String?
    let onMessageChanged: (String) -> Void

    private var effectiveMessage: String {
        statusMessageOverride ?? statusMessageStore.statusMessage
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: effectiveMessage) { _, message in
                onMessageChanged(message)
            }
    }
}

/// Leaf status-message observer for `BottomMenuStatusLogView`.
struct BottomMenuStatusStoreObserver: ViewModifier {
    let statusMessageStore: EditorStatusMessageStore?
    let statusMessageOverride: String?
    let onMessageChanged: (String) -> Void

    func body(content: Content) -> some View {
        if let statusMessageStore {
            content.modifier(
                BottomMenuStatusStoreObservedBody(
                    store: statusMessageStore,
                    overrideMessage: statusMessageOverride,
                    onMessageChanged: onMessageChanged
                )
            )
        } else {
            content
        }
    }
}

private struct BottomMenuStatusStoreObservedBody: ViewModifier {
    @ObservedObject var store: EditorStatusMessageStore
    let overrideMessage: String?
    let onMessageChanged: (String) -> Void

    private var effectiveMessage: String {
        overrideMessage ?? store.statusMessage
    }

    func body(content: Content) -> some View {
        content
            .onChange(of: effectiveMessage) { _, message in
                onMessageChanged(message)
            }
    }
}

/// Leaf lint-findings observer wrapping `SubtitleEditorPanelView`.
/// Re-evaluates only the subtitle editor panel when async lint completes.
struct SubtitleEditorLintObservedBridge<Content: View>: View {
    @ObservedObject var lintStore: EditorSubtitleLintStore
    @ViewBuilder let content: ([UUID: [SubtitleLintFinding]]) -> Content

    var body: some View {
        content(lintStore.findings)
    }
}
