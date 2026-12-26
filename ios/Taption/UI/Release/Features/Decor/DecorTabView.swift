import FinalierDecorKit
import FinalierDecorRenderKit
import SwiftUI
import UIKit

/// What the Emoticon Canvas and its menus need from the editor. Every closure commits one
/// undoable edit through `ContentViewModel+Decor`.
struct DecorTabBinding {
    let decor: DecorCoordinator
    let add: (DecorTemplate) -> Void
    let update: (String, (inout DecorItem) -> Void) -> Void
    let remove: (String) -> Void
    let duplicate: (String) -> Void
    let restack: (String, DecorTimeline.StackMove) -> Void
    let library: DecorLibraryStore
    /// False when no caption with text is under the playhead.
    let addFromSubtitle: () -> Bool
    let addDrawing: (DecorDrawing) -> Void
    var openTrackpad: (() -> Void)? = nil
    /// HWFX1213: the writing effect of a handwriting sticker.
    let setDrawingEffect: (String, DecorDrawing.Playback, Double) -> Void
}

/// Small pictures of the built-in stickers, drawn once by the same renderer
/// that draws them on the video.
@MainActor
enum DecorThumbnailCache {
    private static let cache = NSCache<NSString, UIImage>()
    static let pixelSize = CGSize(width: 320, height: 180)

    static func image(for template: DecorTemplate) -> UIImage? {
        if let cached = cache.object(forKey: template.id as NSString) { return cached }
        let keepsOwnText = template.category == DecorLibraryStore.category
        var content = template.content
        // A sticker fills its thumbnail whatever size it is on the video.
        let environment = DecorRenderEnvironment(
            canvasSize: pixelSize, framesPerSecond: 30, calmsMotion: true,
            image: { source, elapsed in
                DecorImageProvider.shared.image(for: source, elapsedFrames: elapsed, framesPerSecond: 30)
            },
            fillImage: { _ in nil })
        if !keepsOwnText, case .text(var sticker) = content {
            sticker.text = DecorBuiltInPresets.sampleText
            content = .text(sticker)
        }
        var item = DecorItem(id: template.id, startFrame: 0, endFrameExclusive: 600, content: content).normalized()
        let natural = DecorRenderer.placement(of: item, environment: environment).size
        let fit = min(0.82 / max(0.01, natural.width), 0.78 / max(0.01, natural.height))
        item.transform.scale = max(0.05, min(8, fit))
        guard let image = DecorRenderer.makeImage(
            DecorDocument(items: [item]), atFrame: 300, environment: environment)
        else { return nil }
        let result = UIImage(cgImage: image)
        cache.setObject(result, forKey: template.id as NSString)
        return result
    }
}

/// The menus of the Emoticon Canvas, shown where the subtitle editor is
/// (EMOCNV1209): the add menu, or the menu of the selected sticker. They edit
/// the project's decoration only, never captions.
struct DecorTabView: View {
    let binding: DecorTabBinding
    let panel: DecorCoordinator.EditorPanel
    @ObservedObject private var decor: DecorCoordinator
    @ObservedObject private var library: DecorLibraryStore
    @ObservedObject private var handwritingPreferences = DecorHandwritingPreferencesStore.shared
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @Environment(\.appUILocalization) private var appUILocalization
    @State private var draftText = ""
    @State private var draftTextItemID: String?
    @FocusState private var isTextFocused: Bool
    @State private var isHandwritingPresented = false
    @State private var addTab = DecorAddMenuTab.emoji
    @State private var emojiCategory = DecorEmojiPack.Category.faces
    @State private var draftSpeedIndex: Double?

    init(binding: DecorTabBinding, panel: DecorCoordinator.EditorPanel) {
        self.binding = binding
        self.panel = panel
        _decor = ObservedObject(wrappedValue: binding.decor)
        _library = ObservedObject(wrappedValue: binding.library)
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    private static let columns = [GridItem(.adaptive(minimum: 96, maximum: 140), spacing: 8)]
    private static let squareColumns = [GridItem(.adaptive(minimum: 64, maximum: 88), spacing: 8)]
    static let colorChoices = ["#FFFFFF", "#000000", "#FFD400", "#FF3B30", "#FF4FA3", "#1E6BFF", "#1FD15A"]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch panel {
            case .edit:
                if let item = decor.selectedItem {
                    selectedControls(item)
                }
            case .add:
                addControls
            }
        }
        .onChange(of: decor.selectedItemID) { _, _ in
            // REV389: the draft belongs to the sticker that was selected;
            // save it before the field shows the newly selected one.
            commitDraftText()
            syncDraftText()
        }
        .onAppear(perform: syncDraftText)
        // Back to the subtitle list removes this view; keep a pending edit.
        .onDisappear(perform: commitDraftText)
        // HWPAD1213: the handwriting pad takes the whole screen.
        .fullScreenCover(isPresented: $isHandwritingPresented) {
            DecorHandwritingSheet(
                onDone: { drawing in
                    isHandwritingPresented = false
                    binding.addDrawing(drawing)
                },
                onCancel: { isHandwritingPresented = false }
            )
        }
    }

    /// EMOCAT1213 (owner 2026-12-13): the add menu is split by tabs along its
    /// top, pinned while the content below scrolls.
    private var addControls: some View {
        LazyVStack(alignment: .leading, spacing: 14, pinnedViews: [.sectionHeaders]) {
            Section {
                addTabContent
            } header: {
                addTabBar
            }
        }
    }

    private var addTabBar: some View {
        let tabs = DecorAddMenuTab.visibleTabs(hasMyStickers: !library.templates.isEmpty)
        return HStack(spacing: 4) {
            ForEach(tabs, id: \.self) { tab in
                let isSelected = DecorAddMenuTab.resolved(addTab, among: tabs) == tab
                Button {
                    addTab = tab
                } label: {
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 17, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? palette.menuSelectionAccent : palette.chromeInk(0.7))
                        .frame(maxWidth: .infinity, minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? palette.menuSelectionAccent.opacity(0.14) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text(tab.title))
                .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier("tab.decor.add.\(tab.rawValue)")
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.chromeInk(0.06)))
        .padding(.vertical, 6)
        .background(palette.panelBackground)
    }

    @ViewBuilder
    private var addTabContent: some View {
        let tabs = DecorAddMenuTab.visibleTabs(hasMyStickers: !library.templates.isEmpty)
        switch DecorAddMenuTab.resolved(addTab, among: tabs) {
        case .text:
            HStack(spacing: 8) {
                sectionTitle(AppUIStrings.decorFromSubtitleTitle)
                Spacer(minLength: 0)
                iconButton("captions.bubble", AppUIStrings.decorFromSubtitleAccessibilityTitle, "from_subtitle") {
                    _ = binding.addFromSubtitle()
                }
            }
            grid(AppUIStrings.decorTextStickersTitle, templates: DecorBuiltInPresets.textTemplates)
        case .emoji:
            emojiCategoryBar
            grid(emojiCategory.title, templates: DecorEmojiPack.templates(in: emojiCategory), square: true)
        case .handwriting:
            Button {
                if let open = binding.openTrackpad {
                    open()
                } else {
                    isHandwritingPresented = true
                }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.black.opacity(0.55))
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.chromeInk(0.18), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                    VStack(spacing: 8) {
                        Image(systemName: "pencil.and.scribble")
                            .font(.system(size: 32, weight: .regular))
                            .foregroundStyle(palette.chromeInk(0.9))
                        Text(text(AppUIStrings.decorHandwritingTapToAddTitle))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.chromeInk(0.95))
                            .multilineTextAlignment(.center)
                        Text(text(AppUIStrings.decorHandwritingTapToAddDescription))
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(palette.chromeInk(0.68))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, minHeight: 132)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(text(AppUIStrings.decorHandwritingOpenAccessibilityTitle))
            .accessibilityIdentifier("button.decor.handwriting")
            handwritingSettingsCard
        case .shapes:
            grid(AppUIStrings.decorShapesTitle, templates: DecorBuiltInPresets.shapeTemplates)
        case .mine:
            grid(AppUIStrings.decorMyStickersTitle, templates: library.templates, removable: true)
        }
    }

    private var emojiCategoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(DecorEmojiPack.Category.allCases, id: \.self) { category in
                    let isSelected = emojiCategory == category
                    Button {
                        emojiCategory = category
                    } label: {
                        Group {
                            if let image = DecorEmojiGlyphCache.image(asset: category.glyphAsset) {
                                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
                            }
                        }
                        .frame(width: 26, height: 26)
                        .opacity(isSelected ? 1 : 0.55)
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight)
                        .background(
                            Circle().fill(isSelected ? palette.menuSelectionAccent.opacity(0.18) : .clear))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(text(category.title))
                    .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
                    .accessibilityIdentifier("button.decor.emoji_category.\(category.rawValue)")
                }
            }
        }
    }

    private func syncDraftText() {
        guard let item = decor.selectedItem, case .text(let sticker) = item.content else {
            draftTextItemID = nil
            return
        }
        draftTextItemID = item.id
        draftText = sticker.text
    }

    private func sectionTitle(_ source: String) -> some View {
        Text(text(source))
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(palette.chromeInk(0.86))
            .accessibilityAddTraits(.isHeader)
    }

    /// The tab names the group, so the grid carries no title of its own;
    /// `title` still names each sticker for VoiceOver.
    private func grid(
        _ title: String, templates: [DecorTemplate], removable: Bool = false, square: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: square ? Self.squareColumns : Self.columns, alignment: .leading, spacing: 8) {
                ForEach(Array(templates.enumerated()), id: \.element.id) { index, template in
                    Button {
                        binding.add(template)
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.black.opacity(0.55))
                            if let image = DecorThumbnailCache.image(for: template) {
                                Image(uiImage: image)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            }
                        }
                        .aspectRatio(square ? 1 : 16 / 9, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        appUILocalization.text(
                            AppUIStrings.decorAddStickerAccessibilityFormat,
                            replacements: ["{name}": text(title), "{number}": String(index + 1)]))
                    .accessibilityIdentifier("button.decor.add.\(template.id)")
                    .contextMenu {
                        if removable {
                            Button(role: .destructive) {
                                library.remove(template.id)
                            } label: {
                                Label(text(AppUIStrings.decorRemoveFromMyStickersTitle), systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func selectedControls(_ item: DecorItem) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                sectionTitle(AppUIStrings.decorSelectedTitle)
                Spacer(minLength: 0)
                iconButton("bookmark", AppUIStrings.decorSaveToMyStickersAccessibilityTitle, "save") {
                    library.add(content: item.content, animation: item.animation)
                }
                iconButton("plus.square.on.square", AppUIStrings.decorDuplicateAccessibilityTitle, "duplicate") {
                    binding.duplicate(item.id)
                }
                iconButton("square.3.layers.3d.top.filled", AppUIStrings.decorBringToFrontAccessibilityTitle, "front") {
                    binding.restack(item.id, .toFront)
                }
                iconButton("square.3.layers.3d.bottom.filled", AppUIStrings.decorSendToBackAccessibilityTitle, "back") {
                    binding.restack(item.id, .toBack)
                }
                iconButton(
                    item.isLocked ? "lock.fill" : "lock.open",
                    item.isLocked ? AppUIStrings.decorUnlockAccessibilityTitle : AppUIStrings.decorLockAccessibilityTitle,
                    "lock"
                ) {
                    binding.update(item.id) { $0.isLocked.toggle() }
                }
                iconButton("trash", AppUIStrings.decorDeleteAccessibilityTitle, "delete") {
                    binding.remove(item.id)
                }
            }
            if case .text(let sticker) = item.content {
                TextField(text(AppUIStrings.decorTextFieldPlaceholder), text: $draftText, axis: .vertical)
                    .lineLimit(1...3)
                    .textFieldStyle(.roundedBorder)
                    .focused($isTextFocused)
                    .onSubmit(commitDraftText)
                    .onChange(of: isTextFocused) { _, focused in
                        if !focused { commitDraftText() }
                    }
                    .accessibilityLabel(text(AppUIStrings.decorTextFieldPlaceholder))
                    .accessibilityIdentifier("field.decor.text")
                colorRow(selected: Self.solidHex(sticker.fill)) { hex in
                    binding.update(item.id) { item in
                        guard case .text(var sticker) = item.content else { return }
                        sticker.fill = .solid(hex)
                        item.content = .text(sticker)
                    }
                }
            }
            if case .drawing(let drawing) = item.content {
                drawingEffectRow(item, drawing)
                drawingBackdropControls(
                    style: Binding(
                        get: { drawing.backdrop?.style ?? .none },
                        set: { nextStyle in
                            binding.update(item.id) { current in
                                guard case .drawing(var d) = current.content else { return }
                                if nextStyle == .none {
                                    d.backdrop = nil
                                } else {
                                    var next = d.backdrop ?? DecorDrawing.Backdrop(style: nextStyle)
                                    next.style = nextStyle
                                    d.backdrop = next
                                }
                                current.content = .drawing(d)
                            }
                        }
                    ),
                    colorHex: drawing.backdrop?.colorHex ?? "#000000",
                    opacity: (drawing.backdrop?.opacity ?? 0.72) * 100,
                    thickness: drawing.backdrop?.thickness ?? 28,
                    onSelectColor: { hex in
                        binding.update(item.id) { current in
                            guard case .drawing(var d) = current.content, var bg = d.backdrop else { return }
                            bg.colorHex = hex
                            d.backdrop = bg
                            current.content = .drawing(d)
                        }
                    },
                    onChangeOpacity: { live, value in
                        var next = item
                        guard case .drawing(var d) = next.content, var bg = d.backdrop else { return }
                        bg.opacity = value / 100
                        d.backdrop = bg
                        next.content = .drawing(d)
                        apply(next, live: live)
                    },
                    onChangeThickness: { live, value in
                        var next = item
                        guard case .drawing(var d) = next.content, var bg = d.backdrop else { return }
                        bg.thickness = value
                        d.backdrop = bg
                        next.content = .drawing(d)
                        apply(next, live: live)
                    }
                )
                drawingSoundRow(
                    selectedID: Binding(
                        get: { drawing.soundEffectID ?? "" },
                        set: { nextID in
                            binding.update(item.id) { current in
                                guard case .drawing(var d) = current.content else { return }
                                d.soundEffectID = nextID.isEmpty ? nil : nextID
                                current.content = .drawing(d)
                            }
                        }
                    )
                )
            }
            slider(
                AppUIStrings.decorSizeTitle, value: item.transform.scale * 100, range: 10...400, id: "size"
            ) { live, value in
                var next = item
                next.transform.scale = value / 100
                apply(next, live: live)
            }
            slider(
                AppUIStrings.decorOpacityTitle, value: item.opacity * 100, range: 5...100, id: "opacity"
            ) { live, value in
                var next = item
                next.opacity = value / 100
                apply(next, live: live)
            }
            entrancePicker(item)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.chromeInk(0.06)))
    }

    /// HWFX1213: the writing effect, set the way the typing effect is: on or
    /// off, and four speeds on one slider committed once on release.
    private var handwritingSettingsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(AppUIStrings.decorHandwritingSettingsTitle)

            HStack(spacing: 10) {
                Text(text(AppUIStrings.decorHandwritingMaxColumnsTitle))
                    .font(.system(size: 13))
                    .foregroundStyle(palette.chromeInk(0.86))
                Spacer(minLength: 0)
                Text("\(handwritingPreferences.maxColumns)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.chromeInk(0.95))
                    .frame(minWidth: 24, alignment: .trailing)
                Stepper(
                    "",
                    value: $handwritingPreferences.maxColumns,
                    in: DecorHandwritingPreferencesStore.maxColumnsRange
                )
                .labelsHidden()
                .accessibilityLabel(text(AppUIStrings.decorHandwritingMaxColumnsTitle))
                .accessibilityIdentifier("stepper.decor.handwriting.max_columns")
            }

            HStack(spacing: 10) {
                Text(text(AppUIStrings.decorHandwritingMaxRowsTitle))
                    .font(.system(size: 13))
                    .foregroundStyle(palette.chromeInk(0.86))
                Spacer(minLength: 0)
                Text("\(handwritingPreferences.maxRows)")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.chromeInk(0.95))
                    .frame(minWidth: 24, alignment: .trailing)
                Stepper(
                    "",
                    value: $handwritingPreferences.maxRows,
                    in: DecorHandwritingPreferencesStore.maxRowsRange
                )
                .labelsHidden()
                .accessibilityLabel(text(AppUIStrings.decorHandwritingMaxRowsTitle))
                .accessibilityIdentifier("stepper.decor.handwriting.max_rows")
            }

            drawingBackdropControls(
                style: $handwritingPreferences.backdropStyle,
                colorHex: handwritingPreferences.backdropColorHex,
                opacity: handwritingPreferences.backdropOpacity * 100,
                thickness: handwritingPreferences.backdropThickness,
                onSelectColor: { handwritingPreferences.backdropColorHex = $0 },
                onChangeOpacity: { _, value in handwritingPreferences.backdropOpacity = value / 100 },
                onChangeThickness: { _, value in handwritingPreferences.backdropThickness = value }
            )

            drawingSoundRow(
                selectedID: Binding(
                    get: { handwritingPreferences.soundEffectID ?? "" },
                    set: { handwritingPreferences.soundEffectID = $0.isEmpty ? nil : $0 }
                )
            )
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.chromeInk(0.06))
        )
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel.decor.handwriting.settings")
    }

    @ViewBuilder
    private func drawingBackdropControls(
        style: Binding<DecorDrawing.Backdrop.Style>,
        colorHex: String,
        opacity: Double,
        thickness: Double,
        onSelectColor: @escaping (String) -> Void,
        onChangeOpacity: @escaping (_ live: Bool, _ value: Double) -> Void,
        onChangeThickness: @escaping (_ live: Bool, _ value: Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(text(AppUIStrings.decorHandwritingBackdropTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
            Picker(text(AppUIStrings.decorHandwritingBackdropTitle), selection: style) {
                Text(text(AppUIStrings.decorHandwritingBackdropNoneTitle)).tag(DecorDrawing.Backdrop.Style.none)
                Text(text(AppUIStrings.decorHandwritingBackdropOutlineTitle)).tag(DecorDrawing.Backdrop.Style.outline)
                Text(text(AppUIStrings.decorHandwritingBackdropBoxTitle)).tag(DecorDrawing.Backdrop.Style.box)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("picker.decor.handwriting.backdrop")

            if style.wrappedValue != .none {
                colorRow(selected: colorHex.uppercased(), onSelect: onSelectColor)
                slider(
                    AppUIStrings.decorOpacityTitle,
                    value: opacity,
                    range: 10...100,
                    id: "handwriting.backdrop_opacity",
                    onChange: onChangeOpacity
                )
                slider(
                    AppUIStrings.decorHandwritingBackdropThicknessTitle,
                    value: thickness,
                    range: 8...96,
                    id: "handwriting.backdrop_thickness",
                    onChange: onChangeThickness
                )
            }
        }
    }

    private func drawingSoundRow(selectedID: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(text(AppUIStrings.decorHandwritingSoundTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
            Spacer(minLength: 0)
            Picker(text(AppUIStrings.decorHandwritingSoundTitle), selection: selectedID) {
                Text(text(AppUIStrings.decorHandwritingSoundNoneTitle)).tag("")
                ForEach(DecorHandwritingSoundCatalog.all) { preset in
                    Text(text(preset.titleKey)).tag(preset.id)
                }
            }
            .pickerStyle(.menu)
            .tint(palette.menuSelectionAccent)
            .accessibilityIdentifier("picker.decor.handwriting.sound")

            Button {
                DecorHandwritingSoundPlayer.shared.preview(
                    soundEffectID: selectedID.wrappedValue.isEmpty ? nil : selectedID.wrappedValue
                )
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(
                        selectedID.wrappedValue.isEmpty ? palette.chromeInk(0.3) : palette.menuSelectionAccent
                    )
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(selectedID.wrappedValue.isEmpty)
            .accessibilityLabel(text(AppUIStrings.decorHandwritingSoundPreviewAccessibilityTitle))
            .accessibilityIdentifier("button.decor.handwriting.sound_preview")
        }
    }

    private func drawingEffectRow(_ item: DecorItem, _ drawing: DecorDrawing) -> some View {
        let isOn = drawing.playback != .none
        let storedIndex = Double(SubtitleTypingEffectSpeedSliderPolicy.index(forSpeed: drawing.speed))
        return HStack(spacing: 10) {
            Text(text(AppUIStrings.decorHandwritingEffectTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
                .frame(width: 72, alignment: .leading)
            Button {
                binding.setDrawingEffect(item.id, isOn ? .none : .asWritten, drawing.speed)
            } label: {
                Image(systemName: isOn ? "hand.draw.fill" : "hand.draw")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isOn ? palette.menuSelectionAccent : palette.chromeInk(0.9))
                    .frame(
                        width: TaptionControlMetrics.minimumTouchTargetHeight,
                        height: TaptionControlMetrics.minimumTouchTargetHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(text(AppUIStrings.decorHandwritingReplayTitle))
            .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
            .accessibilityIdentifier("button.decor.drawing_effect")
            DecorHandwritingSpeedSlider(
                index: Binding(
                    get: { draftSpeedIndex ?? storedIndex },
                    set: { draftSpeedIndex = $0 }),
                onRelease: {
                    guard let index = draftSpeedIndex else { return }
                    draftSpeedIndex = nil
                    let preset = SubtitleTypingEffectSpeedSliderPolicy.preset(atSliderValue: index)
                    binding.setDrawingEffect(item.id, .asWritten, preset.speed)
                })
                .disabled(!isOn)
                .opacity(isOn ? 1 : 0.35)
        }
    }

    /// A slider shows every step on the video and commits once on release.
    private func apply(_ item: DecorItem, live: Bool) {
        if live {
            decor.preview(item.normalized())
        } else {
            binding.update(item.id) { $0 = item }
        }
    }

    private func commitDraftText() {
        guard let id = draftTextItemID, let item = decor.document.items.first(where: { $0.id == id }),
              case .text(let sticker) = item.content else { return }
        guard let committed = Self.committedTextSticker(
            items: decor.document.items, draftItemID: id, draftText: draftText)
        else {
            draftText = sticker.text
            return
        }
        binding.update(id) { $0.content = .text(committed) }
    }

    /// The text sticker that a pending draft turns `draftItemID` into, or nil
    /// when there is nothing to commit (no such text item, an empty draft or
    /// the text it already has).
    static func committedTextSticker(
        items: [DecorItem], draftItemID: String?, draftText: String
    ) -> DecorTextSticker? {
        guard let draftItemID, let item = items.first(where: { $0.id == draftItemID }),
              case .text(var sticker) = item.content else { return nil }
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != sticker.text else { return nil }
        sticker.text = trimmed
        return sticker
    }

    static func solidHex(_ fill: DecorFill) -> String? {
        if case .solid(let hex) = fill { return hex.uppercased() }
        return nil
    }

    private func iconButton(
        _ systemName: String, _ label: String, _ id: String, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.chromeInk(0.9))
                .frame(
                    width: TaptionControlMetrics.minimumTouchTargetHeight,
                    height: TaptionControlMetrics.minimumTouchTargetHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text(label))
        .accessibilityIdentifier("button.decor.\(id)")
    }

    private func colorRow(selected: String?, onSelect: @escaping (String) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(text(AppUIStrings.decorColorTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
            Spacer(minLength: 0)
            ForEach(Self.colorChoices, id: \.self) { hex in
                Button {
                    onSelect(hex)
                } label: {
                    Circle()
                        .fill(Color(UIColor(decorHex: hex)))
                        .frame(width: 26, height: 26)
                        .overlay(
                            Circle().strokeBorder(
                                selected == hex ? palette.menuSelectionAccent : palette.chromeInk(0.35),
                                lineWidth: selected == hex ? 3 : 1))
                        .frame(
                            width: TaptionControlMetrics.minimumTouchTargetHeight,
                            height: TaptionControlMetrics.minimumTouchTargetHeight)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(text(AppUIStrings.decorColorTitle) + " " + hex)
                .accessibilityAddTraits(selected == hex ? .isSelected : [])
                .accessibilityIdentifier("button.decor.color.\(hex.dropFirst())")
            }
        }
    }

    private func slider(
        _ title: String, value: Double, range: ClosedRange<Double>, id: String,
        onChange: @escaping (_ live: Bool, _ value: Double) -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Text(text(title))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
                .frame(width: 72, alignment: .leading)
            DecorCommitSlider(value: value, range: range, onChange: onChange)
                .accessibilityLabel(text(title))
                .accessibilityIdentifier("slider.decor.\(id)")
            Text("\(Int(value.rounded()))")
                .font(.system(size: 12).monospacedDigit())
                .foregroundStyle(palette.chromeInk(0.7))
                .frame(width: 36, alignment: .trailing)
        }
    }

    static let entranceChoices: [(DecorAnimation.Entrance, String)] = [
        (.none, AppUIStrings.decorEntranceNoneTitle),
        (.fade, AppUIStrings.decorEntranceFadeTitle),
        (.pop, AppUIStrings.decorEntrancePopTitle),
        (.bounce, AppUIStrings.decorEntranceBounceTitle),
        (.stamp, AppUIStrings.decorEntranceStampTitle),
        (.slideFromBottom, AppUIStrings.decorEntranceSlideTitle),
        (.typewriter, AppUIStrings.decorEntranceTypewriterTitle),
        (.writeOn, AppUIStrings.decorEntranceWriteOnTitle),
    ]

    private func entrancePicker(_ item: DecorItem) -> some View {
        HStack(spacing: 10) {
            Text(text(AppUIStrings.decorEntranceTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
            Spacer(minLength: 0)
            Picker(
                text(AppUIStrings.decorEntranceTitle),
                selection: Binding(
                    get: { item.animation.entrance },
                    set: { entrance in
                        binding.update(item.id) { item in
                            item.animation.entrance = entrance
                            if entrance != .none, item.animation.entranceFrames < 1 {
                                item.animation.entranceFrames = 12
                            }
                            if entrance == .typewriter || entrance == .writeOn {
                                item.animation.unit = .letter
                            }
                        }
                    })
            ) {
                ForEach(Self.entranceChoices, id: \.0) { choice in
                    Text(text(choice.1)).tag(choice.0)
                }
            }
            .pickerStyle(.menu)
            .tint(palette.menuSelectionAccent)
            .accessibilityIdentifier("picker.decor.entrance")
        }
    }
}

/// A slider that reports every step as live and the last one as committed.
private struct DecorCommitSlider: View {
    let value: Double
    let range: ClosedRange<Double>
    let onChange: (_ live: Bool, _ value: Double) -> Void
    @State private var dragValue: Double?

    var body: some View {
        Slider(
            value: Binding(
                get: { dragValue ?? value },
                set: { next in
                    dragValue = next
                    onChange(true, next)
                }),
            in: range,
            onEditingChanged: { editing in
                guard !editing, let last = dragValue else { return }
                dragValue = nil
                onChange(false, last)
            })
    }
}

private extension UIColor {
    convenience init(decorHex hex: String) {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let value = UInt32(digits.prefix(6), radix: 16) ?? 0xFFFFFF
        self.init(
            red: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}
