import SwiftUI

#if DEBUG
import TaptionEditorTestSupport

typealias TestConsoleAutorunAction =
    TaptionEditorTestSupport.TestConsoleAutorunAction
typealias TestConsoleAutorunSeam =
    TaptionEditorTestSupport.TestConsoleAutorunSeam
#endif

/// Presents the real test console only for an explicitly requested internal
/// Debug launch. Parsing and marker contracts live in the test-support package;
/// this file owns only the SwiftUI presentation adapter.
struct TestConsoleAutorunModifier: ViewModifier {
    let channel: AppChannel

    #if DEBUG
    @State private var isPresented = false
    @State private var requestedFlagValue: String?
    @State private var didEvaluate = false

    func body(content: Content) -> some View {
        content
            .onAppear { evaluateOnce() }
            .sheet(isPresented: $isPresented) {
                TestConsoleRootView(autorunFlagValue: requestedFlagValue)
            }
    }

    private func evaluateOnce() {
        guard !didEvaluate else { return }
        didEvaluate = true
        let rawValue = ProcessInfo.processInfo.environment[
            TestConsoleAutorunSeam.requestEnvironmentKey
        ]
        let action = TestConsoleAutorunSeam.resolvedAction(
            forFlagValue: rawValue,
            isInternalBuild: channel == .internalBuild
        )
        guard action.presentsConsole, let rawValue, !rawValue.isEmpty else { return }
        requestedFlagValue = rawValue
        isPresented = true
    }
    #else
    func body(content: Content) -> some View {
        content
    }
    #endif
}
