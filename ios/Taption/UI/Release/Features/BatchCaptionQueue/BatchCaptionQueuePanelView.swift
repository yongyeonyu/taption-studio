import SwiftUI
import TaptionThemeKit
import TaptionCoreEngine

struct BatchCaptionQueuePanelView: View {
    @ObservedObject var coordinator: BatchCaptionQueueCoordinator
    var collapsedHeight: CGFloat = TaptionControlMetrics.minimumTouchTargetHeight
    var availableHeight: CGFloat? = nil
    var availableWidth: CGFloat? = nil
    var isPortraitMode = false
    var cutExportIsRunning = false
    var cutExportProgress: Double = 0
    var onCancelCutExport: () -> Void = {}
    var outputIsRunning = false
    var outputProgress: Double = 0
    var onCancelOutput: () -> Void = {}

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var removalScope: QueueRemovalScope?
    @State private var extensionSheetRequestID: UUID?
    @State private var presentedMessage: QueuePanelMessage?

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private var usesNarrowViewport: Bool {
        (availableWidth ?? .infinity) < (isPortraitMode ? 600 : 300)
    }
    private var minimumExpandedContentWidth: CGFloat {
        isPortraitMode ? 600 - BatchCaptionQueuePanelMetrics.contentPadding * 2 : 300
    }
    private var expandedViewportHeight: CGFloat? {
        availableHeight.map {
            max(0, $0 - BatchCaptionQueuePanelMetrics.contentPadding * 2)
        }
    }

    var body: some View {
        batchQueueContent
            .onAppear { FinalierAnalytics.screen(.batch_caption) }
    }

    private var batchQueueContent: some View {
        Group {
            if coordinator.isCollapsed {
                collapsedHeader
            } else if usesNarrowViewport {
                ScrollView(.horizontal) {
                    expandedContent.frame(
                        width: minimumExpandedContentWidth,
                        height: expandedViewportHeight,
                        alignment: .topLeading
                    )
                }
                .defaultScrollAnchor(.topLeading, for: .alignment)
            } else {
                expandedContent
            }
        }
        .padding(.horizontal, BatchCaptionQueuePanelMetrics.contentPadding)
        .padding(.vertical, coordinator.isCollapsed ? 0 : BatchCaptionQueuePanelMetrics.contentPadding)
        .frame(height: coordinator.isCollapsed ? collapsedHeight : nil)
        .frame(maxHeight: coordinator.isCollapsed ? nil : .infinity, alignment: .top)
        .modifier(BatchCaptionQueueSurfaceChrome(palette: palette))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.batch_caption_queue")
        .onChange(of: coordinator.job.id) { _, _ in
            coordinator.outputRun.resetSelection()
            coordinator.isOutputMenuPresented = false
        }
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
        .taptionConfirmationMenu(
            appUILocalization.text(removalScope == .all ? BatchCaptionQueueStrings.removeAll : BatchCaptionQueueStrings.removeCompleted),
            isPresented: Binding(get: { removalScope != nil }, set: { if !$0 { removalScope = nil } }),
            titleVisibility: .visible,
            presenting: removalScope
        ) { scope in
            Button(appUILocalization.text(scope == .all ? BatchCaptionQueueStrings.removeAll : BatchCaptionQueueStrings.removeCompleted), role: .destructive) {
                if scope == .all {
                    if cutExportIsRunning { onCancelCutExport() }
                    coordinator.removeAll()
                } else {
                    coordinator.removeCompleted()
                }
            }
            .accessibilityIdentifier("button.batch_caption_queue.removal.confirm")
            Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {}
                .accessibilityIdentifier("button.batch_caption_queue.removal.cancel")
        } message: { scope in
            Text(appUILocalization.text(scope == .all ? BatchCaptionQueueStrings.removeAllMessage : BatchCaptionQueueStrings.removeCompletedMessage))
        }
        .sheet(isPresented: $coordinator.isExtensionSelectionPresented, onDismiss: {
            let requestID = extensionSheetRequestID
            extensionSheetRequestID = nil
            if let requestID {
                Task { await coordinator.finishExtensionSelection(requestID) }
            }
        }) {
            if let request = coordinator.pendingExtensionSelection {
                BatchCaptionQueueExtensionSelectionView(request: request, onConfirm: { choices in
                    coordinator.selectExtensions(request.id, choices: choices)
                }, onCancel: {
                    coordinator.cancelExtensionSelection(request.id)
                })
                .id(request.id)
                .onAppear { extensionSheetRequestID = request.id }
            }
        }
        .taptionPopupMenu(
            title: presentedMessage?.title ?? "",
            systemImage: "info.circle",
            isPresented: Binding(
                get: { presentedMessage != nil },
                set: { if !$0 { presentedMessage = nil } }
            ),
            identifier: "batch_caption_queue.message",
            anchorsToSource: false
        ) {
            if let message = presentedMessage {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                ScrollView(.vertical) {
                    Text(message.message)
                        .batchCaptionQueueTextStyle(.body, palette: palette)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 220)
                TaptionPopupCommandRow(
                    title: appUILocalization.text(AppUIStrings.commonOKTitle),
                    systemImage: "checkmark"
                ) {
                    presentedMessage = nil
                }
                .accessibilityIdentifier("button.batch_caption_queue.message_close")
            }
            }
        }
    }

    private var outputDestinationMenu: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.actionSpacing) {
            Text(appUILocalization.text(BatchCaptionQueueStrings.queueOutputNotice))
                .batchCaptionQueueTextStyle(.metadata, palette: palette)
                .fixedSize(horizontal: false, vertical: true)
            if case .destination(.video) = coordinator.outputRun.phase {
                TaptionPopupCommandRow(title: appUILocalization.text(BatchCaptionQueueStrings.exportToPhotos),
                    systemImage: "photo") { coordinator.outputRun.choose(.photos) }
                    .accessibilityIdentifier("button.batch_caption_queue.output.photos")
            }
            TaptionPopupCommandRow(title: appUILocalization.text(BatchCaptionQueueStrings.exportToFolder),
                systemImage: "folder") { coordinator.outputRun.choose(.files) }
                .accessibilityIdentifier("button.batch_caption_queue.output.folder")
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: BatchCaptionQueuePanelMetrics.sectionSpacing) {
            header
            actionControls
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: BatchCaptionQueuePanelMetrics.sectionSpacing) {
                    LazyVStack(spacing: BatchCaptionQueuePanelMetrics.cardSpacing) {
                        // QUEL-001: iterate the items directly. The previous
                        // `Array(job.items.enumerated())` allocated a new array
                        // of tuples on every body evaluation just to feed the
                        // move-button disable state, and forced SwiftUI to
                        // diff by `.element.id`. Items are already
                        // Identifiable, so identity is stable and no per-body
                        // allocation is needed.
                        ForEach(coordinator.job.items) { item in
                            // Q5 = A: a value-diffed row. Every input the row
                            // draws from is passed as a value so `==` can skip
                            // rows whose own inputs did not change; the
                            // closures only dispatch live coordinator calls.
                            BatchCaptionQueueRow(
                                item: item,
                                isFirst: item.id == coordinator.job.items.first?.id,
                                isLast: item.id == coordinator.job.items.last?.id,
                                isPortraitMode: isPortraitMode,
                                palette: palette,
                                localization: appUILocalization,
                                canOpen: canOpenFromRow(item),
                                canEditQueue: coordinator.canEditQueue,
                                canRemove: coordinator.canRemove(item),
                                failureMessage: failureMessage(for: item),
                                onOpen: { coordinator.onOpenItem(item) },
                                onRestart: { coordinator.onRestartItem(item) },
                                onMoveUp: { coordinator.move(item.id, by: -1) },
                                onMoveDown: { coordinator.move(item.id, by: 1) },
                                onRemove: { coordinator.remove(item.id) },
                                onPresentMessage: { message in
                                    presentedMessage = QueuePanelMessage(
                                        title: item.displayName,
                                        message: message
                                    )
                                }
                            )
                        }
                    }
                    if let message = coordinator.message, !message.isEmpty {
                        Text(appUILocalization.text(message))
                            .batchCaptionQueueTextStyle(.metadata, palette: palette)
                            .foregroundStyle(palette.destructiveAccent)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("text.batch_caption_queue.message")
                    }
                }
                .padding(BatchCaptionQueuePanelMetrics.listPadding)
            }
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight, maxHeight: .infinity)
            .background(palette.controlIslandSubtleFill)
            .clipShape(RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius, style: .continuous))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("list.batch_caption_queue.items")
            destinationControls
        }
    }

    /// The hidden panel keeps the same overall progress the expanded header
    /// shows while work is running or system-paused (QUE018).
    var showsCollapsedProgress: Bool {
        coordinator.totalCount > 0
            && (coordinator.isRunning || coordinator.isStopping || coordinator.job.phase == .paused)
    }

    @ViewBuilder
    private var collapsedProgress: some View {
        if showsCollapsedProgress {
            Text(overallProgressText)
                .batchCaptionQueueTextStyle(.metadata, palette: palette)
                .lineLimit(1)
                .accessibilityIdentifier("text.batch_caption_queue.overall_progress.collapsed")
            ProgressView(value: coordinator.overallProgress)
                .tint(palette.controlAccentA)
                .frame(minWidth: 48, idealWidth: 120, maxWidth: 160)
                .frame(height: TaptionDesignMetrics.microSpacing)
                .accessibilityIdentifier("progress.batch_caption_queue.overall.collapsed")
        }
    }

    private var overallProgressText: String {
        appUILocalization.text(BatchCaptionQueueStrings.overallProgressTemplate,
            replacements: ["{completed}": String(coordinator.successfulCount + coordinator.failedCount),
                "{total}": String(coordinator.totalCount),
                "{percent}": String(Int((coordinator.overallProgress * 100).rounded()))])
    }

    @ViewBuilder
    private var collapsedHeader: some View {
        if isPortraitMode {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.title))
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    .foregroundStyle(palette.controlIslandPrimaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                collapsedProgress
                Text(queueCountText)
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.count")
                collapsedCancelButton
                collapseButton
            }
        } else {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                // One row: the 44 pt collapsed bar centers the title where the
                // expanded header (panel padding + title row) places it.
                HStack(alignment: .firstTextBaseline, spacing: TaptionPopupMetrics.actionSpacing) {
                    Text(appUILocalization.text(BatchCaptionQueueStrings.title))
                        .batchCaptionQueueTextStyle(.title, palette: palette)
                        .lineLimit(1)
                    Text(queueCountText)
                        .batchCaptionQueueTextStyle(.metadata, palette: palette)
                        .lineLimit(1)
                        .accessibilityIdentifier("text.batch_caption_queue.count")
                }
                Spacer(minLength: 0)
                collapsedProgress
                collapsedCancelButton
                collapseButton
            }
        }
    }

    /// Same action as the expanded "Cancel": ends the work and dismisses the panel.
    private var collapsedCancelButton: some View {
        actionButton(AppUIStrings.commonCancelTitle, symbol: "stop.fill", id: "stop.collapsed", destructive: true) {
            coordinator.stop()
        }
    }

    @ViewBuilder
    private var header: some View {
        if isPortraitMode {
            portraitHeader
        } else {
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
                        replacements: ["{completed}": String(coordinator.successfulCount + coordinator.failedCount),
                            "{total}": String(coordinator.totalCount),
                            "{percent}": String(Int((coordinator.overallProgress * 100).rounded()))]))
                        .batchCaptionQueueTextStyle(.metadata, palette: palette)
                        .lineLimit(1)
                        .accessibilityIdentifier("text.batch_caption_queue.overall_progress")
                    ProgressView(value: coordinator.overallProgress)
                        .tint(palette.controlAccentA)
                        .frame(height: TaptionDesignMetrics.microSpacing)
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
    }

    private var portraitHeader: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                if let message = coordinator.message, !message.isEmpty {
                    rowAction(message, symbol: "exclamationmark.bubble", id: "message", destructive: true) {
                        presentedMessage = QueuePanelMessage(
                            title: appUILocalization.text(BatchCaptionQueueStrings.title),
                            message: appUILocalization.text(message)
                        )
                    }
                }
                Text(appUILocalization.text(BatchCaptionQueueStrings.title))
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    .foregroundStyle(palette.controlIslandPrimaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(appUILocalization.text(BatchCaptionQueueStrings.overallProgressTemplate,
                    replacements: ["{completed}": String(coordinator.successfulCount + coordinator.failedCount),
                        "{total}": String(coordinator.totalCount),
                        "{percent}": String(Int((coordinator.overallProgress * 100).rounded()))]))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.overall_progress")
                Text(queueStatus)
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.status")
                Text(queueCountText)
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.count")
                collapseButton
            }
            ProgressView(value: coordinator.overallProgress)
                .tint(palette.controlAccentA)
                .frame(height: TaptionDesignMetrics.microSpacing)
                .accessibilityIdentifier("progress.batch_caption_queue.overall")
        }
    }

    private var queueCountText: String {
        appUILocalization.text(BatchCaptionQueueStrings.collapsedTitleTemplate,
            replacements: ["{count}": String(coordinator.job.items.count)])
    }

    private var collapseButton: some View {
        Button {
            coordinator.isCollapsed.toggle()
        } label: {
            Image(systemName: coordinator.isCollapsed ? "chevron.down" : "chevron.up")
        }
        .buttonStyle(BatchCaptionQueueSpecialButtonStyle(palette: palette, isIconOnly: true))
        .accessibilityLabel(appUILocalization.text(BatchCaptionQueueStrings.title))
        .accessibilityValue(coordinator.isCollapsed
            ? appUILocalization.text(key: "uxd.c2.queue.state.collapsed", source: "Collapsed")
            : appUILocalization.text(key: "uxd.c2.queue.state.expanded", source: "Expanded"))
        .accessibilityHint(coordinator.isCollapsed
            ? appUILocalization.text(key: "uxd.c2.queue.expand.hint", source: "Expands the queue.")
            : appUILocalization.text(key: "uxd.c2.queue.collapse.hint", source: "Collapses the queue."))
        .accessibilityIdentifier("button.batch_caption_queue.toggle")
    }

    private func canOpenFromRow(_ item: BatchCaptionQueueItem) -> Bool {
        item.canOpen || (item.phase == .ready && coordinator.canEditQueue)
    }

    @ViewBuilder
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
                        coordinator.requestStart()
                    }
                } else {
                    actionButton(BatchCaptionQueueStrings.start, symbol: "play.fill", id: "start", prominent: true) {
                        coordinator.requestStart()
                    }
                    .disabled(!coordinator.canStartWithOutput)
                }
                actionButton(BatchCaptionQueueStrings.removeCompleted, symbol: "trash", id: "clear", destructive: true) {
                    AutomationLogger.shared.log("queue_completed_removal_menu_requested")
                    removalScope = .completed
                }
                .disabled(!coordinator.canRemoveCompleted)
                actionButton(BatchCaptionQueueStrings.removeAll, symbol: "trash.fill", id: "remove_all", destructive: true) {
                    removalScope = .all
                }
                .disabled(!coordinator.canRemoveAll)
                actionButton(AppUIStrings.commonCancelTitle, symbol: "stop.fill", id: "stop", destructive: true) {
                    coordinator.stop()
                }
                if coordinator.job.failedCount > 0, !coordinator.isDocumentLocked {
                    actionButton(BatchCaptionQueueStrings.retryFailed, symbol: "arrow.clockwise", id: "retry_failed") {
                        coordinator.requestStart(retryFailed: true)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: TaptionButtonFamily.popupPrimary.metrics.minimumHitHeight)

        if cutExportIsRunning {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.exporting))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.cut_export.progress")
                ProgressView(value: min(1, max(0, cutExportProgress)))
                    .tint(palette.controlAccentA)
                    .accessibilityIdentifier("progress.batch_caption_queue.cut_export")
                actionButton(AppUIStrings.commonCancelTitle, symbol: "xmark", id: "cut_export.cancel",
                             action: onCancelCutExport)
            }
        }
        if outputIsRunning {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.exporting))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                ProgressView(value: min(1, max(0, outputProgress)))
                    .tint(palette.controlAccentA)
                    .accessibilityIdentifier("progress.batch_caption_queue.output")
                actionButton(AppUIStrings.commonCancelTitle, symbol: "xmark", id: "output.cancel",
                             action: onCancelOutput)
            }
        }
    }

    private var destinationControls: some View {
        ScrollView(.horizontal) {
            HStack(spacing: TaptionDesignMetrics.microSpacing) {
                outputButton(.subtitleVideo, symbol: "captions.bubble", id: "output.subtitle_video")
                outputButton(.burnedVideo, symbol: "film", id: "output.burned_video")
                outputButton(.cutVideo, symbol: "scissors", id: "cut_export")
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: TaptionButtonFamily.popupPrimary.metrics.minimumHitHeight)
        .taptionPopupMenu(
            title: appUILocalization.text(coordinator.outputRun.destinationTitle),
            systemImage: "square.and.arrow.down",
            isPresented: Binding(get: { coordinator.isOutputMenuPresented }, set: { presented in
                coordinator.isOutputMenuPresented = presented
                if !presented {
                    let previous = coordinator.outputRun.phase
                    Task { @MainActor in
                        // A row command may advance the preflight in this callback.
                        if !coordinator.isOutputMenuPresented, coordinator.outputRun.phase == previous,
                           (coordinator.outputRun.isChoosingDestination || coordinator.outputRun.isChoosingCaptionSource) {
                            coordinator.outputRun.cancel()
                        }
                    }
                }
            }), identifier: "batch_caption_queue.output",
            anchorsToSource: false
        ) {
            if coordinator.outputRun.isChoosingCaptionSource {
                SubtitleVideoCaptionChoiceMenu(isQueue: true,
                    choose: coordinator.outputRun.chooseCaptions, cancel: coordinator.outputRun.cancel)
            } else {
                outputDestinationMenu
            }
        }
    }

    private func outputButton(_ video: BatchCaptionQueueRunCoordinator.Video, symbol: String, id: String) -> some View {
        let selected = coordinator.outputRun.selectedVideos.contains(video)
        return actionButton(video.title, symbol: symbol, id: id, compact: true, filled: selected) {
            coordinator.outputRun.toggle(video)
        }
        .disabled(coordinator.outputRun.isActive || (!coordinator.canEditQueue && !coordinator.canResume)
            || cutExportIsRunning || outputIsRunning)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(appUILocalization.text(selected ? BatchCaptionQueueStrings.outputSelected
            : BatchCaptionQueueStrings.outputNotSelected))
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
        compact: Bool = false,
        filled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        return Button(action: action) {
            Label(appUILocalization.text(source), systemImage: symbol)
                .labelStyle(.titleOnly)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(BatchCaptionQueueSpecialButtonStyle(
            palette: palette, prominent: prominent, destructive: destructive, compact: compact, filled: filled
        ))
        .accessibilityIdentifier("button.batch_caption_queue.\(id)")
    }

    private func rowAction(
        _ source: String,
        symbol: String,
        id: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        // Q5 = A: one implementation, shared with `BatchCaptionQueueRow`.
        BatchCaptionQueueRowAction(
            source: source,
            symbol: symbol,
            id: id,
            destructive: destructive,
            palette: palette,
            localization: appUILocalization,
            action: action
        )
    }

    private func failureMessage(for item: BatchCaptionQueueItem) -> String? {
        item.failureDetail?.text(localization: appUILocalization) ?? item.error
    }

    private func formatFPS(_ fps: Double) -> String {
        PackagedBatchCaptionQueueMediaFormatting.fps(fps)
    }

    private struct QueuePanelMessage: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    private enum QueueRemovalScope: Equatable { case completed, all }

}



private struct BatchCaptionQueueExtensionSelectionView: View {
    let request: BatchCaptionQueueCoordinator.ExtensionSelection
    let onConfirm: ([String: String]) -> Void
    let onCancel: () -> Void
    @State private var choices: [String: String] = [:]
    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }

    private var commonExtensions: [String] {
        guard request.conflicts.count > 1, let first = request.conflicts.first else { return [] }
        let common = request.conflicts.dropFirst().reduce(Set(first.options.filter { $0.selectedCount > 0 }.map(\.fileExtension))) { values, conflict in
            values.intersection(conflict.options.filter { $0.selectedCount > 0 }.map(\.fileExtension))
        }
        return first.options.map(\.fileExtension).filter { common.contains($0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
            Text(appUILocalization.text(BatchCaptionQueueStrings.extensionTitle))
                .batchCaptionQueueTextStyle(.title, palette: palette)
            Text(appUILocalization.text(BatchCaptionQueueStrings.extensionMessage))
                .batchCaptionQueueTextStyle(.body, palette: palette)
                .fixedSize(horizontal: false, vertical: true)
            if !commonExtensions.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                        ForEach(commonExtensions, id: \.self) { fileExtension in
                            Button(appUILocalization.text(BatchCaptionQueueStrings.extensionSelectAllTemplate,
                                replacements: ["{extension}": "." + fileExtension.uppercased()])) {
                                choices = Dictionary(uniqueKeysWithValues: request.conflicts.map { ($0.id, fileExtension) })
                            }
                            .buttonStyle(BatchCaptionQueueSpecialButtonStyle(palette: palette))
                            .accessibilityIdentifier("button.batch_caption_queue.extensions.all.\(fileExtension)")
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: TaptionPopupMetrics.sectionSpacing) {
                    ForEach(request.conflicts) { conflict in
                        VStack(alignment: .leading, spacing: TaptionPopupMetrics.actionSpacing) {
                            Text(conflict.displayName)
                                .batchCaptionQueueTextStyle(.body, palette: palette)
                                .lineLimit(2)
                                .textSelection(.enabled)
                            ForEach(conflict.options) { option in
                                extensionButton(option, conflict: conflict)
                            }
                        }
                    }
                }
            }
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Button(appUILocalization.text(AppUIStrings.commonCancelTitle), action: onCancel)
                    .buttonStyle(BatchCaptionQueueSpecialButtonStyle(palette: palette))
                    .accessibilityIdentifier("button.batch_caption_queue.extensions.cancel")
                Spacer(minLength: 0)
                Button(appUILocalization.text(BatchCaptionQueueStrings.add)) { onConfirm(choices) }
                    .buttonStyle(BatchCaptionQueueSpecialButtonStyle(palette: palette, prominent: true))
                    .disabled(!request.conflicts.allSatisfy { choices[$0.id] != nil })
                    .accessibilityIdentifier("button.batch_caption_queue.extensions.confirm")
            }
        }
        .padding(BatchCaptionQueuePanelMetrics.contentPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.controlIslandBackground)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(palette.controlIslandBackground)
        .accessibilityIdentifier("dialog.batch_caption_queue.extensions")
    }

    private func extensionButton(
        _ option: BatchCaptionQueueSourceResolver.ExtensionOption,
        conflict: BatchCaptionQueueSourceResolver.ExtensionConflict
    ) -> some View {
        let isSelected = choices[conflict.id] == option.fileExtension
        let extensionLabel = "." + option.fileExtension.uppercased()
        return Button { choices[conflict.id] = option.fileExtension } label: {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(extensionLabel)
                Text(appUILocalization.text(BatchCaptionQueueStrings.extensionCountsTemplate,
                    replacements: ["{selected}": String(option.selectedCount), "{queued}": String(option.queuedCount)]))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(2)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(BatchCaptionQueueSpecialButtonStyle(palette: palette, prominent: isSelected))
        .disabled(option.selectedCount == 0)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("button.batch_caption_queue.extension.\(conflict.id).\(option.fileExtension)")
    }
}

/// UXD015H C26: the filename block is itself the Open target. It stays an
/// accessibility container so the individual identifiers inside it
/// (`text.batch_caption_queue.filename.*`, status, media info) remain addressable.
private struct QueueRowOpenTarget: ViewModifier {
    let isEnabled: Bool
    let hint: String
    let action: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .contentShape(Rectangle())
                .onTapGesture(perform: action)
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(hint)
        } else {
            content
        }
    }
}

/// Queue-local geometry; shared theme tokens continue to own fonts and chrome.
enum BatchCaptionQueuePanelMetrics {
    /// UXD015H B3: content text follows the shared scale (name 14 semibold,
    /// metadata 11); nothing is reduced below 11 pt and the former +3 pt panel
    /// padding (16 + 3 = 19) is back on the 16 pt page margin.
    static let cardNameFontSize = TaptionTypographyMetrics.panelTitleFontSize
    static let cardMetadataFontSize = TaptionTypographyMetrics.metadataFontSize
    static let contentPadding = TaptionPopupMetrics.contentPadding
    static let sectionSpacing = TaptionPopupMetrics.rowSpacing
    static let cardSpacing = TaptionDesignMetrics.microSpacing
    static let listPadding = TaptionPopupMetrics.rowSpacing
    static let rowVerticalPadding = TaptionDesignMetrics.microSpacing
    static let rowHeight = TaptionControlMetrics.minimumTouchTargetHeight
    static let iconVisibleSize = TaptionButtonFamily.compactStep.metrics.visibleHeight
        - TaptionDesignMetrics.microSpacing * 2
    static let iconFontSize = TaptionPopupMetrics.actionFontSize
    static let minimumListHeight = rowHeight * 3 + cardSpacing * 2 + listPadding * 2
    static let minimumExpandedHeight = contentPadding * 2
        + max(TaptionControlMetrics.minimumTouchTargetHeight, TaptionButtonFamily.compactStep.metrics.minimumHitHeight)
        + TaptionDesignMetrics.microSpacing * 2
        + TaptionButtonFamily.popupPrimary.metrics.minimumHitHeight * 2
        + sectionSpacing * 3 + minimumListHeight

    static func textFont(_ role: TaptionPopupTextRole) -> Font {
        switch role {
        case .title:
            return .system(size: TaptionPopupMetrics.titleFontSize, weight: .semibold)
        case .body:
            return .system(size: TaptionPopupMetrics.bodyFontSize)
        case .metadata:
            return .system(size: TaptionPopupMetrics.metadataFontSize)
        case .action, .primaryAction, .destructive, .disabled:
            return TaptionButtonFamily.listRowAction.metrics.font()
        }
    }
}

private extension View {
    func batchCaptionQueueTextStyle(_ role: TaptionPopupTextRole, palette: EditorChromePalette) -> some View {
        let ink: Color
        switch role {
        case .metadata: ink = palette.controlIslandPrimaryText.opacity(0.72)
        case .disabled: ink = palette.controlIslandMutedText
        case .destructive: ink = palette.destructiveAccent
        case .primaryAction: ink = palette.controlAccentA
        case .title, .body, .action: ink = palette.controlIslandPrimaryText
        }
        return font(BatchCaptionQueuePanelMetrics.textFont(role))
            .foregroundStyle(ink)
    }
}

/// The queue is a peer of the Special control island, rather than a modal card.
private struct BatchCaptionQueueSurfaceChrome: ViewModifier {
    let palette: EditorChromePalette

    func body(content: Content) -> some View {
        content
            .background(palette.controlIslandBackground)
            .clipShape(RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: TrackpadSpecialTouchAreaStyle.cardCornerRadius, style: .continuous)
                    .stroke(
                        palette.controlIslandDivider.opacity(TimelineTrackpadSurfaceLayout.specialAreaStrokeOpacity),
                        lineWidth: TaptionDesignMetrics.standardBorderWidth
                    )
            }
    }
}

/// Match Special's flat cells and pressed accent, keeping the shared touch target.
private struct BatchCaptionQueueSpecialButtonStyle: ButtonStyle {
    let palette: EditorChromePalette
    var isIconOnly = false
    var prominent = false
    var destructive = false
    var compact = false
    var filled = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let metrics = TaptionButtonFamily.touchWidgetAction.metrics
        let accent = destructive ? palette.destructiveAccent : palette.controlAccentA
        let ink = isEnabled && filled ? palette.controlIslandBackground : isEnabled
            ? (prominent || configuration.isPressed ? accent : palette.controlIslandPrimaryText)
            : palette.controlIslandMutedText.opacity(0.42)
        configuration.label
            .font(.system(
                size: isIconOnly ? BatchCaptionQueuePanelMetrics.iconFontSize : metrics.fontSize,
                weight: metrics.fontWeight
            ))
            .foregroundStyle(destructive && isEnabled ? palette.destructiveAccent : ink)
            .padding(.horizontal, isIconOnly ? 0 : (compact ? TaptionDesignMetrics.microSpacing : TaptionPopupMetrics.actionSpacing))
            .frame(
                minWidth: isIconOnly ? BatchCaptionQueuePanelMetrics.iconVisibleSize : nil,
                maxWidth: isIconOnly ? BatchCaptionQueuePanelMetrics.iconVisibleSize : nil
            )
            .frame(height: isIconOnly ? BatchCaptionQueuePanelMetrics.iconVisibleSize : metrics.visibleHeight)
            .taptionSpecialControlCellChrome(
                palette: palette, accent: accent, backgroundFill: filled ? accent : palette.controlIslandBackground,
                isPressed: configuration.isPressed
            )
            .frame(minWidth: metrics.minimumHitWidth, minHeight: metrics.minimumHitHeight)
            .contentShape(Rectangle())
    }
}

// MARK: - Q5 = A: value-diffed queue row

/// One queue row as a standalone `Equatable` view.
///
/// It used to be `itemRow(_:isFirst:isLast:)`, a method on
/// `BatchCaptionQueuePanelView`. Every row therefore re-ran its whole body
/// whenever *any* observed coordinator state changed — a 40-row queue rebuilt
/// 40 bodies to move one item, because the panel's body is what SwiftUI diffs.
/// Making the row a value type lets SwiftUI skip the rows whose own inputs did
/// not change, which only holds if `==` covers every input that changes what the
/// row draws. Two rules keep that true:
///
/// 1. Everything the body reads is a stored property — including `localization`
///    and `palette`, which the parent reads from the environment. Reading them
///    through `@Environment` here would be a bug: environment values are
///    invisible to `==`, so a language or theme change could be skipped and the
///    row would keep its old strings and colors.
/// 2. The action closures are stored but deliberately NOT compared. They are
///    dispatchers that read live coordinator state when tapped; every piece of
///    state that changes the row's *appearance* is one of the compared fields
///    above them.
private struct BatchCaptionQueueRow: View, Equatable {
    let item: BatchCaptionQueueItem
    let isFirst: Bool
    let isLast: Bool
    let isPortraitMode: Bool
    let palette: EditorChromePalette
    let localization: AppUILocalization
    let canOpen: Bool
    let canEditQueue: Bool
    let canRemove: Bool
    /// Already-resolved text: a localized failure detail, or a raw key that the
    /// localization pass leaves unchanged. `nil` means the row shows no error.
    let failureMessage: String?

    let onOpen: () -> Void
    let onRestart: () -> Void
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onRemove: () -> Void
    /// The row hands back the message to present; the panel owns the sheet.
    let onPresentMessage: (String) -> Void

    static func == (lhs: BatchCaptionQueueRow, rhs: BatchCaptionQueueRow) -> Bool {
        lhs.item == rhs.item
            && lhs.isFirst == rhs.isFirst
            && lhs.isLast == rhs.isLast
            && lhs.isPortraitMode == rhs.isPortraitMode
            && lhs.palette == rhs.palette
            && lhs.localization == rhs.localization
            && lhs.canOpen == rhs.canOpen
            && lhs.canEditQueue == rhs.canEditQueue
            && lhs.canRemove == rhs.canRemove
            && lhs.failureMessage == rhs.failureMessage
    }

    private var actionSpacing: CGFloat {
        isPortraitMode ? TaptionDesignMetrics.microSpacing : TaptionPopupMetrics.actionSpacing
    }

    var body: some View {
        HStack(alignment: .center, spacing: actionSpacing) {
            if canOpen {
                rowAction(
                    BatchCaptionQueueStrings.openTitle,
                    symbol: "arrow.up.right.square",
                    id: "open.\(item.id)",
                    action: onOpen
                )
            } else if let error = failureMessage, !error.isEmpty {
                rowAction(error, symbol: "exclamationmark.circle", id: "error.\(item.id)", destructive: true) {
                    onPresentMessage(localization.text(error))
                }
            }
            Group {
                if isPortraitMode {
                    portraitItemDetails
                } else {
                    landscapeItemDetails
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(QueueRowOpenTarget(
                isEnabled: canOpen,
                hint: localization.text(key: "uxd.c2.queue.open.hint", source: "Opens this video in the editor."),
                action: onOpen
            ))
            HStack(spacing: actionSpacing) {
                if item.canOpen, canEditQueue {
                    rowAction(
                        BatchCaptionQueueStrings.restartSelected,
                        symbol: "arrow.clockwise",
                        id: "restart.\(item.id)",
                        action: onRestart
                    )
                }
                if canEditQueue {
                    rowAction(
                        BatchCaptionQueueStrings.moveUp,
                        symbol: "arrow.up",
                        id: "move_up.\(item.id)",
                        action: onMoveUp
                    )
                    .disabled(isFirst)
                    rowAction(
                        BatchCaptionQueueStrings.moveDown,
                        symbol: "arrow.down",
                        id: "move_down.\(item.id)",
                        action: onMoveDown
                    )
                    .disabled(isLast)
                }
                if canRemove {
                    rowAction(
                        BatchCaptionQueueStrings.remove,
                        symbol: "minus.circle",
                        id: "remove.\(item.id)",
                        destructive: true,
                        action: onRemove
                    )
                }
            }
        }
        .padding(.horizontal, BatchCaptionQueuePanelMetrics.listPadding)
        .padding(.vertical, BatchCaptionQueuePanelMetrics.rowVerticalPadding)
        .frame(minHeight: BatchCaptionQueuePanelMetrics.rowHeight)
        .background(palette.controlIslandBackground)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.controlIslandDivider.opacity(0.32))
                .frame(height: TaptionDesignMetrics.standardBorderWidth / 2)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("row.batch_caption_queue.\(item.id)")
    }

    private var landscapeItemDetails: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            HStack(spacing: TaptionDesignMetrics.microSpacing) {
                Text(item.displayName)
                    .font(.system(size: BatchCaptionQueuePanelMetrics.cardNameFontSize, weight: .semibold))
                    .foregroundStyle(filenameColor)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("text.batch_caption_queue.filename.\(item.id)")
                Spacer(minLength: 0)
                Text(localization.text(item.phase.title))
                    .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                    .foregroundStyle(
                        item.phase == .failed
                            ? palette.destructiveAccent
                            : palette.controlIslandPrimaryText.opacity(0.72)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("text.batch_caption_queue.item_status.\(item.id)")
            }

            HStack(spacing: TaptionDesignMetrics.microSpacing) {
                if item.media.width > 0 || item.media.height > 0 || item.media.duration > 0 {
                    Text(localization.text(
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
                        .accessibilityLabel(
                            "\(localization.text(BatchCaptionQueueStrings.duration)): \(formatDuration(item.media.duration))"
                        )
                }
            }
            .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
            .foregroundStyle(palette.controlIslandPrimaryText.opacity(0.72))
            if let error = failureMessage, !error.isEmpty {
                Text(localization.text(error))
                    .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                    .foregroundStyle(palette.destructiveAccent)
                    .lineLimit(1)
            }
        }
    }

    private var portraitItemDetails: some View {
        VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(item.displayName)
                    .font(.system(size: BatchCaptionQueuePanelMetrics.cardNameFontSize, weight: .semibold))
                    .foregroundStyle(filenameColor)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .layoutPriority(1)
                    .accessibilityLabel(item.displayName)
                    .accessibilityIdentifier("text.batch_caption_queue.filename.\(item.id)")
                Text(localization.text(item.phase.title))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .foregroundStyle(
                        item.phase == .failed
                            ? palette.destructiveAccent
                            : palette.controlIslandPrimaryText.opacity(0.72)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityIdentifier("text.batch_caption_queue.item_status.\(item.id)")
            }
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                if item.media.width > 0 || item.media.height > 0 || item.media.duration > 0 {
                    Text(localization.text(
                        BatchCaptionQueueStrings.infoTemplate,
                        replacements: [
                            "{width}": item.media.width > 0 ? "\(item.media.width)" : "–",
                            "{height}": item.media.height > 0 ? "\(item.media.height)" : "–",
                            "{fps}": item.media.fps > 0 ? formatFPS(item.media.fps) : "–"
                        ]
                    ))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.media_info.\(item.id)")
                }
                if item.media.duration > 0 {
                    Spacer(minLength: 0)
                    Label(formatDuration(item.media.duration), systemImage: "clock")
                        .batchCaptionQueueTextStyle(.metadata, palette: palette)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .accessibilityLabel(
                            "\(localization.text(BatchCaptionQueueStrings.duration)): \(formatDuration(item.media.duration))"
                        )
                }
            }
            if item.canOpen, let error = failureMessage, !error.isEmpty {
                rowAction(error, symbol: "exclamationmark.circle", id: "error.\(item.id)", destructive: true) {
                    onPresentMessage(localization.text(error))
                }
            }
        }
    }

    private var filenameColor: Color {
        if item.phase == .failed { return palette.queueFailedFilename }
        if item.phase == .ready { return palette.controlIslandPrimaryText }
        if item.phase == .noSpeech || item.isNoSpeech { return palette.queueNoSpeechFilename }
        if item.phase == .completed { return palette.queueCompletedFilename }
        return palette.controlIslandPrimaryText
    }

    private func rowAction(
        _ source: String,
        symbol: String,
        id: String,
        destructive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        BatchCaptionQueueRowAction(
            source: source,
            symbol: symbol,
            id: id,
            destructive: destructive,
            palette: palette,
            localization: localization,
            action: action
        )
    }

    private func formatDuration(_ seconds: Double) -> String {
        PackagedBatchCaptionQueueMediaFormatting.duration(seconds)
    }

    private func formatFPS(_ fps: Double) -> String {
        PackagedBatchCaptionQueueMediaFormatting.fps(fps)
    }
}

/// One icon-only row action. Extracted so the panel header, the portrait header
/// and `BatchCaptionQueueRow` share a single set of modifiers instead of three
/// copies that can drift apart.
private struct BatchCaptionQueueRowAction: View {
    let source: String
    let symbol: String
    let id: String
    var destructive: Bool = false
    let palette: EditorChromePalette
    let localization: AppUILocalization
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(BatchCaptionQueueSpecialButtonStyle(
            palette: palette, isIconOnly: true, destructive: destructive
        ))
        .accessibilityLabel(localization.text(source))
        .accessibilityIdentifier("button.batch_caption_queue.\(id)")
    }
}
