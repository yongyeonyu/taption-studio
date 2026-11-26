import SwiftUI

/// JAM1125A01 (owner 2026-11-27): a timeline subtitle segment with the typing
/// effect shows a typewriter icon at its top-left corner. A tap opens the same
/// settings popup as the editor's speaker popup. Icon-only; its meaning is in
/// the accessibility label.
struct SubtitleTypingEffectTimelineBadge: View {
    let segmentID: UUID
    let isInteractive: Bool
    @State private var isSettingsPresented = false
    @Environment(\.subtitleTypingEffect) private var subtitleTypingEffect
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization

    var body: some View {
        Button {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) { isSettingsPresented = true }
        } label: {
            Image(systemName: "keyboard")
                .font(.system(size: SubtitleTypingEffectTimelineBadgeMetrics.glyphSize, weight: .semibold))
                .foregroundStyle(editorInterfaceSettings.palette.typingEffectTextAccent)
                .padding(SubtitleTypingEffectTimelineBadgeMetrics.inset)
                .frame(
                    width: SubtitleTypingEffectTimelineBadgeMetrics.hitSize,
                    height: SubtitleTypingEffectTimelineBadgeMetrics.hitSize,
                    alignment: .topLeading
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(isInteractive)
        .accessibilityLabel(appUILocalization.text(AppUIStrings.segmentContextMenuTypingEffectTitle))
        .accessibilityIdentifier("button.timeline_segment.typing_effect")
        .taptionPopupMenu(
            title: appUILocalization.text(AppUIStrings.segmentContextMenuTypingEffectTitle),
            systemImage: "keyboard",
            isPresented: $isSettingsPresented,
            identifier: "typing_effect_settings_menu"
        ) {
            SubtitleTypingEffectSettingsMenuContent(
                isEnabled: subtitleTypingEffect.contains(segmentID),
                speed: subtitleTypingEffect.speed,
                onAction: { action in
                    NotificationCenter.default.post(
                        name: SubtitleTypingEffectCommandNotification.name,
                        object: nil,
                        userInfo: SubtitleTypingEffectCommandNotification.userInfo(
                            segmentID: segmentID,
                            action: action
                        )
                    )
                }
            )
        }
    }
}

nonisolated enum SubtitleTypingEffectTimelineBadgeMetrics {
    static let glyphSize: CGFloat = 12
    static let inset: CGFloat = 4
    static let hitSize: CGFloat = 28
    /// Narrower segments keep their pixels for the caption text.
    static let minimumBlockWidth: CGFloat = 40

    static func showsBadge(hasTypingEffect: Bool, blockWidth: CGFloat) -> Bool {
        hasTypingEffect && blockWidth >= minimumBlockWidth
    }
}

/// The timeline segment cannot reach the view model through the track's
/// callback signature, so its typing-effect commands travel over a typed
/// notification that `ContentView` applies (same pattern as
/// `SubtitleRowSpeakerAssignmentNotification`).
nonisolated enum SubtitleTypingEffectCommandNotification {
    static let name = Notification.Name("taption.subtitle_typing_effect_command")
    static let segmentIDKey = "segment_id"
    static let commandKey = "command"
    static let speedKey = "speed"

    enum Command: Equatable {
        case setEnabled(Bool)
        case setSpeed(Double)
    }

    struct Payload: Equatable {
        let segmentID: UUID
        let command: Command
    }

    static func userInfo(segmentID: UUID, action: SubtitleEditorRowContextAction) -> [String: Any] {
        var userInfo: [String: Any] = [segmentIDKey: segmentID]
        switch action {
        case .addTypingEffect:
            userInfo[commandKey] = "add"
        case .removeTypingEffect:
            userInfo[commandKey] = "remove"
        case .setTypingEffectSpeed(let preset):
            userInfo[commandKey] = "speed"
            userInfo[speedKey] = preset.speed
        default:
            break
        }
        return userInfo
    }

    static func payload(from userInfo: [AnyHashable: Any]?) -> Payload? {
        guard let userInfo,
              let segmentID = userInfo[segmentIDKey] as? UUID,
              let command = userInfo[commandKey] as? String else {
            return nil
        }
        switch command {
        case "add":
            return Payload(segmentID: segmentID, command: .setEnabled(true))
        case "remove":
            return Payload(segmentID: segmentID, command: .setEnabled(false))
        case "speed":
            guard let speed = userInfo[speedKey] as? Double else { return nil }
            return Payload(segmentID: segmentID, command: .setSpeed(speed))
        default:
            return nil
        }
    }
}
