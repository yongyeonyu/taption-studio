import SwiftUI

extension EnvironmentValues {
    /// True once the logo has played. It still covers the screen until the
    /// first-start card has appeared behind it. Views outside the launch gate
    /// (previews, tests) never see a logo.
    @Entry var isLaunchSplashComplete = true
    /// A document the system opened before the editor existed.
    @Entry var launchDocumentInbox: LaunchDocumentInbox?
}

/// Holds documents opened at launch until the editor can take them.
@MainActor
final class LaunchDocumentInbox {
    private var pending: [URL] = []

    func receive(_ url: URL) { pending.append(url) }

    func takeAll() -> [URL] {
        defer { pending = [] }
        return pending
    }
}

/// Order of a launch: the logo is drawn first, the editor is built behind it,
/// and the logo leaves only after it has played and the editor exists.
struct LaunchSplashSequence: Equatable {
    private(set) var isContentMounted: Bool
    private(set) var isSplashVisible: Bool
    private(set) var isSplashComplete: Bool

    init(showsSplash: Bool) {
        isContentMounted = !showsSplash
        isSplashVisible = showsSplash
        isSplashComplete = !showsSplash
    }

    mutating func splashStarted() { isContentMounted = true }

    /// The logo has played but still covers the screen.
    mutating func splashPlayed() {
        isContentMounted = true
        isSplashComplete = true
    }

    mutating func splashFinished() {
        splashPlayed()
        isSplashVisible = false
    }
}

struct LaunchSplashGate<Content: View>: View {
    @ViewBuilder let content: () -> Content

    /// Skipped while a Help-screenshot scenario drives the app: its marker is
    /// published from the editor and must not be read under the logo (DEX-176).
    @State private var sequence = LaunchSplashSequence(
        showsSplash: ProcessInfo.processInfo.environment["TAPTION_HELP_SHOT"] == nil
    )
    @State private var inbox = LaunchDocumentInbox()

    var body: some View {
        ZStack {
            if sequence.isContentMounted {
                content()
                    .environment(\.isLaunchSplashComplete, sequence.isSplashComplete)
                    .environment(\.launchDocumentInbox, inbox)
            } else {
                Color.clear.onOpenURL { inbox.receive($0) }
            }
            if sequence.isSplashVisible {
                TaptionLaunchSplashView(
                    onStarted: { sequence.splashStarted() },
                    onPlayed: { sequence.splashPlayed() },
                    onFinished: { sequence.splashFinished() }
                )
                .zIndex(1)
            }
        }
    }
}
