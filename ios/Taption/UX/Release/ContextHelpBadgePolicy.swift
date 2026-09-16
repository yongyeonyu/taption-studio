import CoreGraphics
import Foundation

/// Owner 2026-09-16: ALL `?` badges are retired.
///
/// The 2026-07-29 three-band design (비디오 플레이어 `?` / 룰러 위젯 `?` /
/// 터치위젯 `?`) and the final 2026-09-16 single-badge design are both gone.
/// Help is now exclusively the main Help screen (하단 메뉴 › 도움말) which
/// lists every feature, animates the core ones, and speaks the device language.
///
/// This file is kept as a tombstone so that call-site greps and any lingering
/// references fail explicitly at compile time rather than silently disappearing.
/// When every reference is gone, delete this file entirely.
nonisolated enum ContextHelpBadgePolicy {

    // MARK: - Retired

    /// All `?` badges were removed on 2026-09-16. Help lives in one place only:
    /// the main Help screen. No surface needs a badge.
    nonisolated static let badgesAreRetired: Bool = true
}

/// Which help topics are reachable ONLY from a `?` badge.
///
/// Owner 2026-09-16: ALL badges are gone, so **every** topic is now on the
/// main Help screen. This policy is a pass-through.
nonisolated enum ContextHelpTopicPolicy {
    nonisolated static let contextOnlyTopicIDs: Set<String> = []

    nonisolated static func isContextOnly(topicID: String) -> Bool {
        false
    }

    /// The main Help screen's topic list: now every topic.
    nonisolated static func mainScreenTopics(_ topics: [HelpTopic]) -> [HelpTopic] {
        topics
    }
}
