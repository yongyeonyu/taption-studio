//
//  TaptionTestsApp.swift
//  Taption Tests  (com.taption.tests)
//
//  KPD-151 slices ③+⑦ — the unified in-app test console.
//

import SwiftUI

#if DEBUG
import TaptionEditorTestSupport
#endif

// MARK: - @main collision safety (READ THIS before wiring the target)
//
// This file lives in `ios/TaptionTestsApp/`, which is OUTSIDE the main Taption
// target's synced root (`ios/Taption/`). It therefore never auto-joins the main
// app target, so its `@main` can never collide with `TaptionApp`'s `@main` in
// the shipping build. That is the primary guarantee.
//
// As defense in depth, the `@main` below is additionally gated behind the
// `TAPTION_TESTS_APP` compilation condition. Dex sets this ONLY on the new
// `com.taption.tests` target (SWIFT_ACTIVE_COMPILATION_CONDITIONS). Consequences:
//   * If this file is ever mistakenly compiled into the main app target, the
//     `@main` is inert — no second entry point, the app build stays safe.
//   * The console target MUST define `TAPTION_TESTS_APP`, and MUST exclude the
//     app's own `TaptionApp.swift` from its sources, so exactly one `@main`
//     (this one) exists in the console module. If the flag is missing the
//     console fails to link with "no main" — a loud, correct build error rather
//     than a silent wrong behavior. See README_DEX_TARGET_SETUP.md.

#if TAPTION_TESTS_APP

@main
struct TaptionTestsApp: App {
    init() {
        #if DEBUG
        if ProcessInfo.processInfo.environment["TAPTION_XCUI_EDITOR_HOST"] == "1" {
            AutomationLogger.shared.log(
                "diagnostic_session_started",
                fields: [
                    "version": .string(AppVersion.bundleShortVersion),
                    "build": .string(AppVersion.bundleBuildNumber),
                    "host": .string("taption_tests_editor")
                ]
            )
            AutomationLogger.shared.flush()
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            rootView
        }
    }

    @ViewBuilder
    private var rootView: some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["TAPTION_XCUI_EDITOR_HOST"] == "1" {
            ContentView()
        } else {
            // Full console. The DEBUG-only beta device-test runner types only
            // exist in a DEBUG build, which is also where the app channel
            // resolves to `.internalBuild`, so the console can run.
            // KPD-219: honor TAPTION_TEST_CONSOLE_AUTORUN so the standalone
            // "Taption Tests" app (Option 2) runs unattended from
            // run_all_taption_tests.sh — the ContentView-root autorun modifier
            // is not on this app's launch path, so the flag is read here.
            TestConsoleRootView(
                autorunFlagValue: ProcessInfo.processInfo
                    .environment[TestConsoleAutorunSeam.requestEnvironmentKey]
            )
        }
        #else
        // A Release build of this target has no runner types to call.
        TestConsoleUnavailableReleaseView()
        #endif
    }
}

#if !DEBUG
/// Non-DEBUG fallback so the target still builds in Release config, but makes it
/// unmistakable the console needs a DEBUG build. (The DEBUG path uses the richer
/// `TestConsoleUnavailableView` in TestConsoleView.swift.)
struct TestConsoleUnavailableReleaseView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "hammer")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text("Taption Tests requires a DEBUG build")
                .font(.headline)
            Text("Rebuild the com.taption.tests target in the Debug configuration to use the console.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
    }
}
#endif

#endif
