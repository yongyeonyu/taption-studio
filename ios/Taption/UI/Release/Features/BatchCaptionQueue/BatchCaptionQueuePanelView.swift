import SwiftUI
import TaptionThemeKit

struct BatchCaptionQueuePanelView: View {
    @ObservedObject var coordinator: BatchCaptionQueueCoordinator
    var collapsedHeight: CGFloat = TaptionControlMetrics.minimumTouchTargetHeight
    var availableHeight: CGFloat? = nil
    var availableWidth: CGFloat? = nil

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var confirmsClear = false
    @State private var presentedMessage: QueuePanelMessage?

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private var usesNarrowViewport: Bool { (availableWidth ?? .infinity) < 300 }
    private var usesShortViewport: Bool {
        (availableHeight ?? .infinity) < BatchCaptionQueuePanelMetrics.minimumExpandedHeight
    }
    private var expandedViewportHeight: CGFloat? {
        availableHeight.map {
            max(0, $0 - BatchCaptionQueuePanelMetrics.contentPadding * 2)
        }
    }

    var body: some View {
        Group {
            if coordinator.isCollapsed {
                collapsedHeader
            } else if usesNarrowViewport {
                ScrollView([.horizontal, .vertical]) {
                    expandedContent.frame(
                        width: 300,
                        height: usesShortViewport ? nil : expandedViewportHeight,
                        alignment: .topLeading
                    )
                }
                .defaultScrollAnchor(.topLeading, for: .alignment)
            } else if usesShortViewport {
                ScrollView(.vertical) { expandedContent }
                    .defaultScrollAnchor(.top, for: .alignment)
            } else {
                expandedContent
            }
        }
        .padding(.horizontal, BatchCaptionQueuePanelMetrics.contentPadding)
        .padding(.vertical, coordinator.isCollapsed ? 0 : BatchCaptionQueuePanelMetrics.contentPadding)
        .frame(height: coordinator.isCollapsed ? collapsedHeight : nil)
        .frame(maxHeight: coordinator.isCollapsed ? nil : .infinity, alignment: .top)
        .taptionMainScreenPopupChrome(palette: palette)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.batch_caption_queue")
        .alert(
            appUILocalization.text(BatchCaptionQueueStrings.duplicateTitle),
            isPresented: $coordinator.isDuplicateConfirmationPresented,
            presenting: coordinator.pendingDuplicateAddition
        ) { request in
            Button(appUILocalization.text(BatchCaptionQueueStrings.excludeDuplicates)) {
                coordinator.resolveDuplicateAddition(request.id, includeDuplicates: false)
            }
            .accessibilityIdentifier("button.batch_caption_queue.duplicates.exclude")
            Button(appUILocalization.text(BatchCaptionQueueStrings.includeDuplicates)) {
                coordinator.resolveDuplicateAddition(request.id, includeDuplicates: true)
            }
            .accessibilityIdentifier("button.batch_caption_queue.duplicates.include")
            Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {
                coordinator.cancelDuplicateAddition()
            }
            .accessibilityIdentifier("button.batch_caption_queue.duplicates.cancel")
        } message: { request in
            Text(appUILocalization.text(BatchCaptionQueueStrings.duplicateMessageTemplate,
                replacements: ["{count}": String(request.duplicateNames.count),
                    "{filenames}": request.duplicateNames.joined(separator: "\n")]))
        }
        .confirmationDialog(
            appUILocalization.text(BatchCaptionQueueStrings.removeCompleted),
            isPresented: $confirmsClear,
            titleVisibility: .visible
        ) {
            Button(appUILocalization.text(BatchCaptionQueueStrings.removeCompleted), role: .destructive) {
                coordinator.removeCompleted()
            }
            Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {}
        } message: {
            Text(appUILocalization.text(BatchCaptionQueueStrings.removeCompletedMessage))
        }
        .popover(item: $presentedMessage) { message in
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                Text(message.title)
                    .batchCaptionQueueTextStyle(.title, palette: palette)
                    .lineLimit(2)
                ScrollView(.vertical) {
                    Text(message.message)
                        .batchCaptionQueueTextStyle(.body, palette: palette)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 220)
                actionButton(AppUIStrings.commonOKTitle, symbol: "checkmark", id: "message_close") {
                    presentedMessage = nil
                }
            }
            .padding(BatchCaptionQueuePanelMetrics.contentPadding)
            .frame(width: TaptionPopupMetrics.standardCardWidth)
            .taptionMainScreenPopupChrome(palette: palette)
            .presentationCompactAdaptation(.popover)
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            header
            actionControls
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    LazyVStack(spacing: TaptionPopupMetrics.rowSpacing) {
                        ForEach(Array(coordinator.job.items.enumerated()), id: \.element.id) { index, item in
                            itemRow(item, index: index)
                        }
                    }
                    if let message = coordinator.message, !message.isEmpty {
                        Text(appUILocalization.text(message))
                            .batchCaptionQueueTextStyle(.metadata, palette: palette)
                            .foregroundStyle(palette.destructiveAccent)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("text.batch_caption_queue.message")
                    }
                    destinationControls
                }
                .padding(BatchCaptionQueuePanelMetrics.additionalPadding)
            }
            .frame(minHeight: BatchCaptionQueuePanelMetrics.minimumListHeight, maxHeight: .infinity)
            .frame(height: usesShortViewport ? BatchCaptionQueuePanelMetrics.minimumListHeight : nil)
            .taptionMainScreenPopupSectionChrome(palette: palette)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("list.batch_caption_queue.items")
        }
    }

    private var collapsedHeader: some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.title))
                    .batchCaptionQueueTextStyle(.title, palette: palette)
                    .lineLimit(1)
                Text(appUILocalization.text(BatchCaptionQueueStrings.collapsedTitleTemplate,
                    replacements: ["{count}": String(coordinator.job.items.count)]))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.count")
            }
            Spacer(minLength: 0)
            collapseButton
        }
    }

    private var header: some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            if let message = coordinator.message, !message.isEmpty {
                rowAction(message, symbol: "exclamationmark.bubble", id: "message", destructive: true) {
                    presentedMessage = QueuePanelMessage(
                        title: appUILocalization.text(BatchCaptionQueueStrings.title),
                        message: appUILocalization.text(message)
                    )
                }
            }
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.title))
                    .batchCaptionQueueTextStyle(.title, palette: palette)
                    .lineLimit(1)
                Text(appUILocalization.text(BatchCaptionQueueStrings.overallProgressTemplate,
                    replacements: ["{completed}": String(coordinator.job.successfulCount + coordinator.job.failedCount),
                        "{total}": String(coordinator.job.allItems.count),
                        "{percent}": String(Int((coordinator.overallProgress * 100).rounded()))]))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.overall_progress")
                ProgressView(value: coordinator.overallProgress)
                    .tint(palette.accentPrimary)
                    .accessibilityIdentifier("progress.batch_caption_queue.overall")
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: TaptionDesignMetrics.microSpacing) {
                Text(queueStatus)
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(2)
                    .accessibilityIdentifier("text.batch_caption_queue.status")
                Text(appUILocalization.text(BatchCaptionQueueStrings.collapsedTitleTemplate,
                    replacements: ["{count}": String(coordinator.job.items.count)]))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.count")
            }
            collapseButton
        }
    }

    private var collapseButton: some View {
        Button {
            coordinator.isCollapsed.toggle()
        } label: {
            Image(systemName: coordinator.isCollapsed ? "chevron.down" : "chevron.up")
                .foregroundStyle(TaptionPopupTextRole.action.color(palette: palette))
                .modifier(BatchCaptionQueueButtonBox(
                    family: .compactStep,
                    fill: palette.subtleControlFill,
                    border: palette.chromeOutline(0.22)
                ))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appUILocalization.text(BatchCaptionQueueStrings.title))
        .accessibilityIdentifier("button.batch_caption_queue.toggle")
    }

    private func itemRow(_ item: BatchCaptionQueueItem, index: Int) -> some View {
        HStack(alignment: .center, spacing: TaptionPopupMetrics.actionSpacing) {
            if item.canOpen || (item.phase == .ready && coordinator.canEditQueue) {
                rowAction(BatchCaptionQueueStrings.openTitle, symbol: "arrow.up.right.square", id: "open.\(item.id)") {
                    coordinator.onOpenItem(item)
                }
            } else if let error = item.error, !error.isEmpty {
                rowAction(error, symbol: "exclamationmark.circle", id: "error.\(item.id)", destructive: true) {
                    presentedMessage = QueuePanelMessage(title: item.displayName, message: appUILocalization.text(error))
                }
            }
            VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                HStack(spacing: TaptionDesignMetrics.microSpacing) {
                    Text(item.displayName)
                        .font(.system(size: BatchCaptionQueuePanelMetrics.cardNameFontSize))
                        .foregroundStyle(TaptionPopupTextRole.body.color(palette: palette))
                        .lineLimit(1)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("text.batch_caption_queue.filename.\(item.id)")
                    Spacer(minLength: 0)
                    Text(appUILocalization.text(item.phase.title))
                        .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                        .foregroundStyle(item.phase == .failed ? palette.destructiveAccent : palette.secondaryText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityIdentifier("text.batch_caption_queue.item_status.\(item.id)")
                }

                HStack(spacing: TaptionDesignMetrics.microSpacing) {
                    if item.media.width > 0 || item.media.height > 0 || item.media.duration > 0 {
                        Text(appUILocalization.text(
                            BatchCaptionQueueStrings.infoTemplate,
                            replacements: [
                                "{width}": item.media.width > 0 ? "\(item.media.width)" : "–",
                                "{height}": item.media.height > 0 ? "\(item.media.height)" : "–",
                                "{fps}": item.media.fps > 0 ? formatFPS(item.media.fps) : "–"
                            ]
                        ))
                        .lineLimit(1)
                        .accessibilityIdentifier("text.batch_caption_queue.media_info.\(item.id)")
                    }
                    if item.media.duration > 0 {
                        Spacer(minLength: 0)
                        Label(formatDuration(item.media.duration), systemImage: "clock")
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .accessibilityLabel("\(appUILocalization.text(BatchCaptionQueueStrings.duration)): \(formatDuration(item.media.duration))")
                    }
                }
                .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                .foregroundStyle(TaptionPopupTextRole.metadata.color(palette: palette))
                if let error = item.error, !error.isEmpty {
                    Text(appUILocalization.text(error))
                    .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                    .foregroundStyle(palette.destructiveAccent)
                    .lineLimit(1)
                }

            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                if coordinator.canEditQueue {
                        rowAction(BatchCaptionQueueStrings.moveUp, symbol: "arrow.up", id: "move_up.\(item.id)") {
                            coordinator.move(item.id, by: -1)
                        }
                        .disabled(index == 0)
                        rowAction(BatchCaptionQueueStrings.moveDown, symbol: "arrow.down", id: "move_down.\(item.id)") {
                            coordinator.move(item.id, by: 1)
                        }
                        .disabled(index == coordinator.job.items.count - 1)
                }
                if coordinator.canRemove(item) {
                        rowAction(BatchCaptionQueueStrings.remove, symbol: "minus.circle", id: "remove.\(item.id)", destructive: true) {
                            coordinator.remove(item.id)
                        }
                }
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
        .taptionMainScreenPopupSectionChrome(palette: palette)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.batch_caption_queue.\(item.id)")
    }

    private var actionControls: some View {
        ScrollView(.horizontal) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                    actionButton(BatchCaptionQueueStrings.add, symbol: "plus", id: "add") {
                        coordinator.isSourceMenuPresented = true
                    }
                    .disabled(!coordinator.canEditQueue)
                if coordinator.isRunning {
                    actionButton(BatchCaptionQueueStrings.pause, symbol: "pause.fill", id: "pause") {
                        coordinator.pause()
                    }
                } else if coordinator.canResume {
                    actionButton(BatchCaptionQueueStrings.resume, symbol: "play.fill", id: "resume", prominent: true) {
                        coordinator.onStart()
                    }
                } else {
                    actionButton(BatchCaptionQueueStrings.start, symbol: "play.fill", id: "start", prominent: true) {
                        coordinator.onStart()
                    }
                    .disabled(!coordinator.canStart)
                }
                actionButton(BatchCaptionQueueStrings.removeCompleted, symbol: "trash", id: "clear", destructive: true) {
                    confirmsClear = true
                }
                .disabled(!coordinator.canRemoveCompleted)
                actionButton(AppUIStrings.commonCancelTitle, symbol: "stop.fill", id: "stop", destructive: true) {
                    coordinator.stop()
                }
                .disabled(!coordinator.isRunning && coordinator.job.phase != .paused)
                if coordinator.job.failedCount > 0, !coordinator.isDocumentLocked {
                    actionButton(BatchCaptionQueueStrings.retryFailed, symbol: "arrow.clockwise", id: "retry_failed") {
                        coordinator.start(retryFailed: true)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: TaptionButtonFamily.popupPrimary.metrics.minimumHitHeight)
    }

    private var destinationControls: some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            actionButton(BatchCaptionQueueStrings.photosOutputFolder, symbol: "folder", id: "photos_output_folder") {
                coordinator.pickerPurpose = .photosOutput
            }
            .disabled(coordinator.isDocumentLocked)
            actionButton(BatchCaptionQueueStrings.grantFolder, symbol: "folder.badge.plus", id: "grant_folder") {
                coordinator.pickerPurpose = .grantFolder
            }
            .disabled(coordinator.isDocumentLocked)
        }
    }

    private var queueStatus: String {
        let source: String
        switch coordinator.job.phase {
        case .draft: source = BatchCaptionQueueStrings.ready
        case .running: source = coordinator.activeItemID.flatMap { id in
            coordinator.job.items.first(where: { $0.id == id })?.phase.title
        } ?? BatchCaptionQueueStrings.analyzing
        case .paused: source = BatchCaptionQueueStrings.paused
        case .stopped: source = BatchCaptionQueueStrings.stopped
        case .completed: source = coordinator.job.failedCount > 0
            ? BatchCaptionQueueStrings.finishedWithFailures
            : BatchCaptionQueueStrings.completed
        }
        return appUILocalization.text(source)
    }

    private func actionButton(
        _ source: String,
        symbol: String,
        id: String,
        prominent: Bool = false,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        let family: TaptionButtonFamily = prominent ? .popupPrimary : .popupSecondary
        let role: TaptionPopupTextRole = prominent ? .primaryAction : (destructive ? .destructive : .action)
        return Button(action: action) {
            Label(appUILocalization.text(source), systemImage: symbol)
                .labelStyle(.titleOnly)
                .foregroundStyle(role.color(palette: palette))
                .modifier(BatchCaptionQueueButtonBox(
                    family: family,
                    expandsWidth: true,
                    fill: prominent ? palette.accentPrimaryStrongFill : palette.subtleControlFill,
                    border: palette.chromeOutline(prominent ? 0.16 : 0.22)
                ))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("button.batch_caption_queue.\(id)")
    }

    private func rowAction(
        _ source: String,
        symbol: String,
        id: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .foregroundStyle(
                    (destructive ? TaptionPopupTextRole.destructive : .action).color(palette: palette)
                )
                .modifier(BatchCaptionQueueButtonBox(
                    family: .compactStep,
                    fill: palette.subtleControlFill,
                    border: palette.chromeOutline(0.22)
                ))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(appUILocalization.text(source))
        .accessibilityIdentifier("button.batch_caption_queue.\(id)")
    }

    private func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3_600
        let minutes = (total % 3_600) / 60
        let remainder = total % 60
        if hours > 0 { return String(format: "%d:%02d:%02d", hours, minutes, remainder) }
        return String(format: "%d:%02d", minutes, remainder)
    }

    private func formatFPS(_ fps: Double) -> String {
        fps.rounded() == fps ? String(Int(fps)) : String(format: "%.2f", fps)
    }

    private struct QueuePanelMessage: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }
}

/// Queue-local geometry; shared theme tokens continue to own fonts and chrome.
private enum BatchCaptionQueuePanelMetrics {
    static let cardNameFontSize: CGFloat = 10
    static let cardMetadataFontSize: CGFloat = 8
    static let fontReduction: CGFloat = 2
    static let additionalPadding: CGFloat = 3
    static let contentPadding = TaptionPopupMetrics.contentPadding + additionalPadding
    static let minimumListHeight = TaptionControlMetrics.minimumTouchTargetHeight * 3
        + TaptionPopupMetrics.rowSpacing * 2 + additionalPadding * 2
    static let minimumExpandedHeight = contentPadding * 2
        + max(TaptionControlMetrics.minimumTouchTargetHeight, TaptionButtonFamily.compactStep.metrics.minimumHitHeight)
        + TaptionButtonFamily.popupPrimary.metrics.minimumHitHeight
        + TaptionPopupMetrics.sectionSpacing * 2 + minimumListHeight

    static func textFont(_ role: TaptionPopupTextRole) -> Font {
        switch role {
        case .title:
            return .system(size: TaptionPopupMetrics.titleFontSize - fontReduction, weight: .semibold)
        case .body:
            return .system(size: TaptionPopupMetrics.bodyFontSize - fontReduction)
        case .metadata:
            return .system(size: TaptionPopupMetrics.metadataFontSize - fontReduction)
        case .action, .primaryAction, .destructive, .disabled:
            return TaptionButtonFamily.listRowAction.metrics.font()
        }
    }
}

private extension View {
    func batchCaptionQueueTextStyle(_ role: TaptionPopupTextRole, palette: EditorChromePalette) -> some View {
        font(BatchCaptionQueuePanelMetrics.textFont(role))
            .foregroundStyle(role.color(palette: palette))
    }
}

/// Resolve queue controls through the same app button adapters as other popups.
private struct BatchCaptionQueueButtonBox: ViewModifier {
    let family: TaptionButtonFamily
    var expandsWidth = false
    let fill: Color
    let border: Color

    func body(content: Content) -> some View {
        content
            .taptionButtonFamilyBox(family, expandsWidth: expandsWidth)
            .frame(minWidth: family.metrics.minimumHitWidth)
            .background(fill)
            .taptionSoftControlChrome(border: border)
            .taptionButtonFamilyHitTarget(family)
    }
}
