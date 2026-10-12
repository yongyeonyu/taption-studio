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
    @State private var isCutExportScopeMenuPresented = false
    @State private var isOutputMenuPresented = false
    @State private var outputScope: CollectionQueueOutputCoordinator.Scope?
    @State private var outputKind: CollectionQueueOutputCoordinator.Kind?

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
            Button(appUILocalization.text(AppUIStrings.commonCancelTitle), role: .cancel) {}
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
            .modifier(BatchCaptionQueueSurfaceChrome(palette: palette))
            .presentationCompactAdaptation(.popover)
        }
        .popover(isPresented: $isCutExportScopeMenuPresented) {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.actionSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.cutExportNotice))
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("text.batch_caption_queue.cut_export.notice")
                actionButton(BatchCaptionQueueStrings.individualCutVideos,
                             symbol: "rectangle.stack", id: "cut_export.individual") {
                    isCutExportScopeMenuPresented = false
                    coordinator.onExportCuts(.individual)
                }
                actionButton(BatchCaptionQueueStrings.combinedCutVideo,
                             symbol: "rectangle.on.rectangle", id: "cut_export.combined") {
                    isCutExportScopeMenuPresented = false
                    coordinator.onExportCuts(.combined)
                }
                actionButton(BatchCaptionQueueStrings.individualAndCombined,
                             symbol: "square.stack.3d.up", id: "cut_export.both") {
                    isCutExportScopeMenuPresented = false
                    coordinator.onExportCuts(.both)
                }
            }
            .padding(BatchCaptionQueuePanelMetrics.contentPadding)
            .frame(width: TaptionPopupMetrics.standardCardWidth)
            .modifier(BatchCaptionQueueSurfaceChrome(palette: palette))
            .presentationCompactAdaptation(.popover)
        }
        .popover(isPresented: $isOutputMenuPresented) {
            VStack(alignment: .leading, spacing: TaptionPopupMetrics.actionSpacing) {
                if let outputScope, let outputKind {
                    if outputKind == .burnedVideo {
                        Text(appUILocalization.text(BatchCaptionQueueStrings.burnedVideoNotice))
                            .batchCaptionQueueTextStyle(.metadata, palette: palette)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if outputKind != .srt {
                        actionButton(BatchCaptionQueueStrings.exportToPhotos,
                                     symbol: "photo", id: "output.photos") {
                            chooseOutput(scope: outputScope, kind: outputKind, destination: .photos)
                        }
                    }
                    actionButton(BatchCaptionQueueStrings.exportToFolder,
                                 symbol: "folder", id: "output.folder") {
                        chooseOutput(scope: outputScope, kind: outputKind, destination: .files)
                    }
                    actionButton(BatchCaptionQueueStrings.back,
                                 symbol: "chevron.left", id: "output.back_kind") {
                        self.outputKind = nil
                    }
                } else if outputScope != nil {
                    actionButton(BatchCaptionQueueStrings.subtitleVideoOutput,
                                 symbol: "captions.bubble", id: "output.subtitle_video") {
                        outputKind = .subtitleVideo
                    }
                    actionButton(BatchCaptionQueueStrings.burnedVideoOutput,
                                 symbol: "film", id: "output.burned_video") {
                        outputKind = .burnedVideo
                    }
                    actionButton(BatchCaptionQueueStrings.srtOutput,
                                 symbol: "text.document", id: "output.srt") {
                        outputKind = .srt
                    }
                    actionButton(BatchCaptionQueueStrings.back,
                                 symbol: "chevron.left", id: "output.back_scope") {
                        self.outputScope = nil
                    }
                } else {
                    actionButton(BatchCaptionQueueStrings.individualOutput,
                                 symbol: "rectangle.stack", id: "output.individual") {
                        outputScope = .individual
                    }
                    actionButton(BatchCaptionQueueStrings.combinedOutput,
                                 symbol: "rectangle.on.rectangle", id: "output.combined") {
                        outputScope = .combined
                    }
                }
            }
            .padding(BatchCaptionQueuePanelMetrics.contentPadding)
            .frame(width: TaptionPopupMetrics.standardCardWidth)
            .modifier(BatchCaptionQueueSurfaceChrome(palette: palette))
            .presentationCompactAdaptation(.popover)
        }
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: BatchCaptionQueuePanelMetrics.sectionSpacing) {
            header
            actionControls
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: BatchCaptionQueuePanelMetrics.sectionSpacing) {
                    LazyVStack(spacing: BatchCaptionQueuePanelMetrics.cardSpacing) {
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

    @ViewBuilder
    private var collapsedHeader: some View {
        if isPortraitMode {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                Text(appUILocalization.text(BatchCaptionQueueStrings.title))
                    .font(.system(size: TaptionTypographyMetrics.panelTitleFontSize, weight: .semibold))
                    .foregroundStyle(palette.controlIslandPrimaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text(queueCountText)
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .accessibilityIdentifier("text.batch_caption_queue.count")
                collapseButton
            }
        } else {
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
        .accessibilityIdentifier("button.batch_caption_queue.toggle")
    }

    private func filenameColor(for item: BatchCaptionQueueItem) -> Color {
        if item.phase == .failed { return palette.queueFailedFilename }
        if item.phase == .ready { return palette.controlIslandPrimaryText }
        if item.phase == .noSpeech || item.isNoSpeech { return palette.queueNoSpeechFilename }
        if item.phase == .completed { return palette.queueCompletedFilename }
        return palette.controlIslandPrimaryText
    }

    private func itemRow(_ item: BatchCaptionQueueItem, index: Int) -> some View {
        HStack(alignment: .center, spacing: isPortraitMode ? TaptionDesignMetrics.microSpacing : TaptionPopupMetrics.actionSpacing) {
            if item.canOpen || (item.phase == .ready && coordinator.canEditQueue) {
                rowAction(BatchCaptionQueueStrings.openTitle, symbol: "arrow.up.right.square", id: "open.\(item.id)") {
                    coordinator.onOpenItem(item)
                }
            } else if let error = item.error, !error.isEmpty {
                rowAction(error, symbol: "exclamationmark.circle", id: "error.\(item.id)", destructive: true) {
                    presentedMessage = QueuePanelMessage(title: item.displayName, message: appUILocalization.text(error))
                }
            }
            Group {
                if isPortraitMode {
                    portraitItemDetails(item)
                } else {
                    VStack(alignment: .leading, spacing: TaptionDesignMetrics.microSpacing) {
                        HStack(spacing: TaptionDesignMetrics.microSpacing) {
                            Text(item.displayName)
                                .font(.system(size: BatchCaptionQueuePanelMetrics.cardNameFontSize))
                                .foregroundStyle(filenameColor(for: item))
                                .lineLimit(1)
                                .textSelection(.enabled)
                                .accessibilityIdentifier("text.batch_caption_queue.filename.\(item.id)")
                            Spacer(minLength: 0)
                            Text(appUILocalization.text(item.phase.title))
                                .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                                .foregroundStyle(item.phase == .failed ? palette.destructiveAccent : palette.controlIslandPrimaryText.opacity(0.72))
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
                        .foregroundStyle(palette.controlIslandPrimaryText.opacity(0.72))
                        if let error = item.error, !error.isEmpty {
                            Text(appUILocalization.text(error))
                            .font(.system(size: BatchCaptionQueuePanelMetrics.cardMetadataFontSize))
                            .foregroundStyle(palette.destructiveAccent)
                            .lineLimit(1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: isPortraitMode ? TaptionDesignMetrics.microSpacing : TaptionPopupMetrics.actionSpacing) {
                if item.canOpen, coordinator.canEditQueue {
                    rowAction(BatchCaptionQueueStrings.restartSelected, symbol: "arrow.clockwise", id: "restart.\(item.id)") {
                        coordinator.onRestartItem(item)
                    }
                }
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

    private func portraitItemDetails(_ item: BatchCaptionQueueItem) -> some View {
        HStack(spacing: TaptionPopupMetrics.actionSpacing) {
            Text(item.displayName)
                .font(.system(size: TaptionPopupMetrics.bodyFontSize - BatchCaptionQueuePanelMetrics.fontReduction))
                .foregroundStyle(filenameColor(for: item))
                .lineLimit(1)
                .truncationMode(.middle)
                .minimumScaleFactor(0.85)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutPriority(1)
                .accessibilityLabel(item.displayName)
                .accessibilityIdentifier("text.batch_caption_queue.filename.\(item.id)")
            Text(appUILocalization.text(item.phase.title))
                .batchCaptionQueueTextStyle(.metadata, palette: palette)
                .foregroundStyle(item.phase == .failed ? palette.destructiveAccent : palette.controlIslandPrimaryText.opacity(0.72))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("text.batch_caption_queue.item_status.\(item.id)")
            if item.media.width > 0 || item.media.height > 0 || item.media.duration > 0 {
                Text(appUILocalization.text(
                    BatchCaptionQueueStrings.infoTemplate,
                    replacements: [
                        "{width}": item.media.width > 0 ? "\(item.media.width)" : "–",
                        "{height}": item.media.height > 0 ? "\(item.media.height)" : "–",
                        "{fps}": item.media.fps > 0 ? formatFPS(item.media.fps) : "–"
                    ]
                ))
                .batchCaptionQueueTextStyle(.metadata, palette: palette)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityIdentifier("text.batch_caption_queue.media_info.\(item.id)")
            }
            if item.media.duration > 0 {
                Label(formatDuration(item.media.duration), systemImage: "clock")
                    .batchCaptionQueueTextStyle(.metadata, palette: palette)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("\(appUILocalization.text(BatchCaptionQueueStrings.duration)): \(formatDuration(item.media.duration))")
            }
            if item.canOpen, let error = item.error, !error.isEmpty {
                rowAction(error, symbol: "exclamationmark.circle", id: "error.\(item.id)", destructive: true) {
                    presentedMessage = QueuePanelMessage(title: item.displayName, message: appUILocalization.text(error))
                }
            }
        }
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
                    .disabled(!coordinator.canStart)
                }
                actionButton(BatchCaptionQueueStrings.removeCompleted, symbol: "trash", id: "clear", destructive: true) {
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

    @ViewBuilder
    private var destinationControls: some View {
        ScrollView(.horizontal) {
            HStack(spacing: TaptionPopupMetrics.actionSpacing) {
                actionButton(BatchCaptionQueueStrings.collectionFolder, symbol: "folder.badge.gearshape", id: "collection_folder") {
                    coordinator.pickerPurpose = .collectionFolder
                }
                .disabled(!coordinator.canChooseCollectionFolder)
                actionButton(BatchCaptionQueueStrings.photosOutputFolder, symbol: "folder", id: "photos_output_folder") {
                    coordinator.pickerPurpose = .photosOutput
                }
                .disabled(coordinator.isDocumentLocked)
                actionButton(BatchCaptionQueueStrings.grantFolder, symbol: "folder.badge.plus", id: "grant_folder") {
                    coordinator.pickerPurpose = .grantFolder
                }
                .disabled(coordinator.isDocumentLocked)
                actionButton(BatchCaptionQueueStrings.cutExport, symbol: "scissors", id: "cut_export") {
                    isCutExportScopeMenuPresented = true
                }
                .disabled(!coordinator.canEditQueue || !hasCompletedVisibleItems || outputIsRunning)
                actionButton(BatchCaptionQueueStrings.output, symbol: "square.and.arrow.up", id: "output") {
                    outputScope = nil
                    outputKind = nil
                    isOutputMenuPresented = true
                }
                .disabled(!coordinator.canEditQueue || !hasCompletedVisibleItems || cutExportIsRunning || outputIsRunning)
            }
        }
        .scrollIndicators(.hidden)
        .frame(height: TaptionButtonFamily.popupPrimary.metrics.minimumHitHeight)
    }

    private var hasCompletedVisibleItems: Bool {
        coordinator.job.items.contains { $0.phase.isSuccessful }
    }

    private func chooseOutput(scope: CollectionQueueOutputCoordinator.Scope,
                              kind: CollectionQueueOutputCoordinator.Kind,
                              destination: CollectionQueueOutputCoordinator.Destination) {
        isOutputMenuPresented = false
        outputScope = nil
        outputKind = nil
        coordinator.onExportOutput(.init(scope: scope, kind: kind, destination: destination))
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
        return Button(action: action) {
            Label(appUILocalization.text(source), systemImage: symbol)
                .labelStyle(.titleOnly)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(BatchCaptionQueueSpecialButtonStyle(
            palette: palette, prominent: prominent, destructive: destructive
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
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(BatchCaptionQueueSpecialButtonStyle(
            palette: palette, isIconOnly: true, destructive: destructive
        ))
        .accessibilityLabel(appUILocalization.text(source))
        .accessibilityIdentifier("button.batch_caption_queue.\(id)")
    }

    private func formatDuration(_ seconds: Double) -> String {
        PackagedBatchCaptionQueueMediaFormatting.duration(seconds)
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

/// Queue-local geometry; shared theme tokens continue to own fonts and chrome.
private enum BatchCaptionQueuePanelMetrics {
    static let cardNameFontSize: CGFloat = 10
    static let cardMetadataFontSize: CGFloat = 8
    static let fontReduction: CGFloat = 2
    static let additionalPadding: CGFloat = 3
    static let contentPadding = TaptionPopupMetrics.contentPadding + additionalPadding
    static let sectionSpacing = TaptionPopupMetrics.rowSpacing
    static let cardSpacing = TaptionDesignMetrics.microSpacing
    static let listPadding = TaptionPopupMetrics.rowSpacing
    static let rowVerticalPadding = TaptionDesignMetrics.microSpacing / 2
    static let rowHeight = TaptionControlMetrics.minimumTouchTargetHeight + rowVerticalPadding * 2
    static let iconVisibleSize = TaptionButtonFamily.compactStep.metrics.visibleHeight
        - TaptionDesignMetrics.microSpacing * 2
    static let iconFontSize = TaptionPopupMetrics.actionFontSize - fontReduction
    static let minimumListHeight = rowHeight * 3 + cardSpacing * 2 + listPadding * 2
    static let minimumExpandedHeight = contentPadding * 2
        + max(TaptionControlMetrics.minimumTouchTargetHeight, TaptionButtonFamily.compactStep.metrics.minimumHitHeight)
        + TaptionDesignMetrics.microSpacing * 2
        + TaptionButtonFamily.touchWidgetAction.metrics.minimumHitHeight
        + sectionSpacing * 2 + minimumListHeight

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
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let metrics = TaptionButtonFamily.touchWidgetAction.metrics
        let accent = destructive ? palette.destructiveAccent : palette.controlAccentA
        let ink = isEnabled
            ? (prominent || configuration.isPressed ? accent : palette.controlIslandPrimaryText)
            : palette.controlIslandMutedText.opacity(0.42)
        configuration.label
            .font(.system(
                size: isIconOnly ? BatchCaptionQueuePanelMetrics.iconFontSize : metrics.fontSize - BatchCaptionQueuePanelMetrics.fontReduction,
                weight: metrics.fontWeight
            ))
            .foregroundStyle(destructive && isEnabled ? palette.destructiveAccent : ink)
            .padding(.horizontal, isIconOnly ? 0 : TaptionPopupMetrics.actionSpacing)
            .frame(
                minWidth: isIconOnly ? BatchCaptionQueuePanelMetrics.iconVisibleSize : nil,
                maxWidth: isIconOnly ? BatchCaptionQueuePanelMetrics.iconVisibleSize : nil
            )
            .frame(height: isIconOnly ? BatchCaptionQueuePanelMetrics.iconVisibleSize : metrics.visibleHeight)
            .taptionSpecialControlCellChrome(
                palette: palette, accent: accent, backgroundFill: palette.controlIslandBackground,
                isPressed: configuration.isPressed
            )
            .frame(minWidth: metrics.minimumHitWidth, minHeight: metrics.minimumHitHeight)
            .contentShape(Rectangle())
    }
}
