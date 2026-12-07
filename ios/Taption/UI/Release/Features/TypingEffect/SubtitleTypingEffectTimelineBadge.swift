import SwiftUI

/// JAM1125A01 (owner 2026-11-27): a timeline subtitle segment with the typing
/// effect shows a typewriter icon above its left boundary handle. A tap opens the same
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
                .padding(.leading, SubtitleTypingEffectTimelineBadgeMetrics.leadingInset)
                .padding(.top, SubtitleTypingEffectTimelineBadgeMetrics.topInset)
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

/// One visible line for `SubtitleTypingEffectTimelineBadgeLayer`: the content
/// X of the block's visual start and its visual width.
nonisolated struct SubtitleTypingEffectTimelineBadgeBlock: Identifiable, Equatable {
    let id: UUID
    let x: CGFloat
    let width: CGFloat
}

/// TYPEFX1128 (owner 2026-11-28, 378 at 17 % zoom): below the editing zoom
/// the subtitle lane builds no SwiftUI block view. Its fills and text come
/// from the vector scene, so the block-owned badge never existed there. This
/// layer draws the same badge for every visible line with the effect that
/// has no block view of its own.
struct SubtitleTypingEffectTimelineBadgeLayer: View {
    let blocks: [SubtitleTypingEffectTimelineBadgeBlock]
    let blockTopY: CGFloat
    let isInteractive: Bool
    @Environment(\.subtitleTypingEffect) private var subtitleTypingEffect

    var body: some View {
        ForEach(blocks.filter {
            SubtitleTypingEffectTimelineBadgeMetrics.showsBadge(
                hasTypingEffect: subtitleTypingEffect.contains($0.id),
                blockWidth: $0.width
            )
        }) { block in
            SubtitleTypingEffectTimelineBadge(segmentID: block.id, isInteractive: isInteractive)
                .position(SubtitleTypingEffectTimelineBadgeMetrics.badgeCenter(
                    blockX: block.x, blockTopY: blockTopY
                ))
        }
    }
}

nonisolated enum SubtitleTypingEffectTimelineBadgeMetrics {
    /// SEGPRO1205 (owner 2026-12-05: "왼쪽 화살표 부분 위에 넣어줘", "크기에
    /// 맞춰서"): the icon sits in the left handle's column, directly above the
    /// handle bar, and is as wide as that bar. The bar is the leading
    /// `boundaryHandleBarWidthRatio` of the 24 pt handle box, which starts
    /// `leadingInset` (the handle's interior inset) from the segment edge and
    /// is vertically centred, so the icon clears it at every segment height.
    static let glyphSize: CGFloat = 9
    static let leadingInset: CGFloat = 3
    static let topInset: CGFloat = 5
    static let hitSize: CGFloat = 28
    /// Narrower segments keep their pixels for the caption text.
    static let minimumBlockWidth: CGFloat = 40

    static func showsBadge(hasTypingEffect: Bool, blockWidth: CGFloat) -> Bool {
        hasTypingEffect && blockWidth >= minimumBlockWidth
    }

    /// The visible lines that get their badge from the badge layer: every one
    /// that has no interactive block view (which draws its own badge).
    static func blocksWithoutView(
        visible: some Sequence<(UUID, CGFloat, CGFloat)>,
        interactiveIDs: Set<UUID>
    ) -> [SubtitleTypingEffectTimelineBadgeBlock] {
        visible.compactMap { id, x, width in
            interactiveIDs.contains(id)
                ? nil
                : SubtitleTypingEffectTimelineBadgeBlock(id: id, x: x, width: width)
        }
    }

    /// Owner 2026-11-28: the icon stays at the segment's own top-left
    /// corner; it does not follow the playhead or the visible edge.
    static func badgeCenter(blockX: CGFloat, blockTopY: CGFloat) -> CGPoint {
        CGPoint(x: blockX + hitSize / 2, y: blockTopY + hitSize / 2)
    }

    /// TYPEFX1128: the subtitle lane's retained page is re-hosted only when
    /// its content identity changes. The badge depends on which lines carry
    /// the effect (not on the speed), so those ids are part of the identity.
    static func retainedContentInvalidationID(
        _ settings: SubtitleTypingEffectSettings
    ) -> AnyHashable {
        AnyHashable(settings.lineIDs)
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
