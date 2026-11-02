import Foundation

/// What the first start shows, as a pure decision. Splash, then one welcome screen that
/// offers the sample tutorial or the reader's own video; the feature tour is no longer
/// part of it (owner, 2026-11-03) and stays replayable from Help. `ContentView.swift`
/// feeds the inputs and presents the result; nothing here reads the app.
nonisolated enum HelpFirstStartPolicy {
    struct Context: Equatable, Sendable {
        /// The launch splash has finished (previews and capture runs count as finished).
        var isSplashComplete = true
        var isPreview = false
        /// A Help-screenshot capture is driving the app (`TAPTION_HELP_SHOT`).
        var isCaptureRequested = false
        /// `AISS_SUPPRESS_CORE_TUTORIAL=1`: UI tests want no automatic presentation at all.
        var isSuppressedForAutomation = false
        /// `AISS_FORCE_CORE_TUTORIAL=1`: a capture run wants the tour on screen.
        var forcesTour = false
        /// Home (iPad editor home or the compact phone home), not a project.
        var isHomeScreen = true
        /// `help.practice.seen`: the reader already went through the welcome or the sample.
        var hasSeenPractice = false
        var isWelcomePresented = false
        var isPracticePresented = false
        var isTourPresented = false
    }

    enum Decision: Equatable, Sendable {
        case none
        case showWelcome
        /// Internal channel only: the tour for capture automation.
        case showTour
    }

    static func decision(_ context: Context) -> Decision {
        guard !context.isSuppressedForAutomation, !context.isPreview else { return .none }
        guard !context.isWelcomePresented, !context.isPracticePresented, !context.isTourPresented else {
            return .none
        }
        if context.forcesTour { return .showTour }
        guard context.isSplashComplete, !context.isCaptureRequested else { return .none }
        guard context.isHomeScreen, !context.hasSeenPractice else { return .none }
        return .showWelcome
    }

    enum Choice: Equatable, Sendable {
        case learnOnSample
        case startWithOwnVideo
    }

    /// Whether the welcome counts as seen after a choice. Own video: yes, at once. The
    /// sample: only once it really opened, so a failed open shows the welcome again next
    /// time instead of silently dropping the tutorial.
    static func marksSeen(after choice: Choice, didOpenSample: Bool) -> Bool {
        switch choice {
        case .startWithOwnVideo: true
        case .learnOnSample: didOpenSample
        }
    }
}
