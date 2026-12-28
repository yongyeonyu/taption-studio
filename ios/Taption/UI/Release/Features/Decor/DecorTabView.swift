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
    var addBubble: () -> Bool = { false }
    var sequenceInk: (String, Bool) -> Void = { _, _ in }
}

/// Small pictures of the built-in stickers, drawn once by the same renderer
/// that draws them on the video.
@MainActor
enum DecorThumbnailCache {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 96
        cache.totalCostLimit = 16 * 1_024 * 1_024
        return cache
    }()
    static let pixelSize = CGSize(width: 320, height: 180)

    static func image(for template: DecorTemplate) -> UIImage? {
        if let cached = cache.object(forKey: template.id as NSString) { return cached }
        let keepsOwnText = template.category == DecorLibraryStore.category || template.category == DecorEmojiPack.bubbleCategory
        var content = template.content
        // The illustrated pack has square cells. A 16:9 thumbnail would
        // shrink its artwork a second time to fit the square button.
        let thumbnailSize = template.category == DecorEmojiPack.category
            ? CGSize(width: pixelSize.height, height: pixelSize.height)
            : pixelSize
        // A sticker fills its thumbnail whatever size it is on the video.
        let environment = DecorRenderEnvironment(
            canvasSize: thumbnailSize, framesPerSecond: 30, calmsMotion: true,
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
        cache.setObject(result, forKey: template.id as NSString, cost: image.bytesPerRow * image.height)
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
    @State private var isHandwritingPresented = false
    @State private var addTab = DecorAddMenuTab.emoji
    @State private var showingPlaces = false
    @State private var mixCharacter: Int?
    @State private var emojiCategory: DecorEmojiPack.Category?
    @State private var draftSpeedIndex: Double?

    init(binding: DecorTabBinding, panel: DecorCoordinator.EditorPanel) {
        self.binding = binding
        self.panel = panel
        _decor = ObservedObject(wrappedValue: binding.decor)
        _library = ObservedObject(wrappedValue: binding.library)
    }

    private var palette: EditorChromePalette { editorInterfaceSettings.palette }
    private func text(_ source: String) -> String { appUILocalization.text(source) }

    private static let fontFamilies = UIFont.familyNames.sorted()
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
        .onChange(of: decor.selectedItemID) { previous, _ in
            if let previous { commitDraftText(for: previous) }
        }
        .onDisappear {
            if let draft = decor.textDraft { commitDraftText(for: draft.itemID) }
        }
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
                iconButton("bubble.left.and.text.bubble.right", AppUIStrings.decorBubbleFromSubtitleTitle, "caption_bubble") {
                    _ = binding.addBubble()
                }
                iconButton("captions.bubble", AppUIStrings.decorFromSubtitleAccessibilityTitle, "from_subtitle") {
                    _ = binding.addFromSubtitle()
                }
            }
            sectionTitle(AppUIStrings.decorStickerBubblesTitle)
            grid(AppUIStrings.decorStickerBubblesTitle, templates: DecorEmojiPack.speechEffects)
            sectionTitle(AppUIStrings.decorTextStickersTitle)
            grid(AppUIStrings.decorTextStickersTitle, templates: DecorEmojiPack.textEffects)
        case .emoji:
            emojiCategoryBar
            if showingPlaces {
                DecorPlacePicker(add: binding.add, palette: palette)
            } else if let mixCharacter {
                characterStrip
                grid(AppUIStrings.decorMixTitle, templates: DecorEmojiPack.combinations[mixCharacter], square: true)
                    .id("mix-\(mixCharacter)")
            } else {
                grid(
                    emojiCategory?.title ?? AppUIStrings.decorStickerAllTitle,
                    templates: emojiCategory.map { DecorEmojiPack.templates(in: $0) } ?? DecorEmojiPack.templates,
                    square: true)
                    .id(emojiCategory?.rawValue ?? "all")
            }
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
                        .fill(palette.surfaceRecessed)
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(palette.subtleControlStroke, style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                    VStack(spacing: 8) {
                        Image(systemName: "pencil.and.scribble")
                            .font(.system(size: 32, weight: .regular))
                            .foregroundStyle(palette.primaryText)
                        Text(text(AppUIStrings.decorHandwritingTapToAddTitle))
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(palette.primaryText)
                            .multilineTextAlignment(.center)
                        Text(text(AppUIStrings.decorHandwritingTapToAddDescription))
                            .font(.system(size: 12, weight: .regular))
                            .foregroundStyle(palette.secondaryText)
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

    private var characterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(DecorEmojiPack.characters.indices, id: \.self) { index in
                    Button {
                        mixCharacter = index
                    } label: {
                        if let image = DecorEmojiGlyphCache.image(asset: DecorEmojiPack.characters[index]) {
                            Image(uiImage: image).resizable().scaledToFit().padding(4)
                                .frame(width: 48, height: 48)
                                .background(palette.surfaceRecessed, in: RoundedRectangle(cornerRadius: 9))
                                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(
                                    mixCharacter == index ? palette.menuSelectionAccent : palette.subtleControlStroke,
                                    lineWidth: mixCharacter == index ? 2 : 1))
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(text(AppUIStrings.decorStickerPalsTitle) + " " + String(index + 1))
                    .accessibilityAddTraits(mixCharacter == index ? .isSelected : [])
                    .accessibilityIdentifier("button.decor.mix.\(index)")
                }
            }
        }
    }

    private var emojiCategoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                categoryBlock(nil)
                categoryBlock(.pals)
                categoryBlock(nil, mix: true)
                categoryBlock(nil, places: true)
                ForEach(DecorEmojiPack.stickerCategories.filter { $0 != .pals }, id: \.self) { category in
                    categoryBlock(category)
                }
            }
        }
    }

    private func categoryBlock(_ category: DecorEmojiPack.Category?, mix: Bool = false, places: Bool = false) -> some View {
        let selected = showingPlaces ? places : !places && (mix ? mixCharacter != nil : mixCharacter == nil && emojiCategory == category)
        let identifier = places ? "places" : (mix ? "mix" : (category?.rawValue ?? "all"))
        let title = text(places ? AppUIStrings.decorPlacesTitle :
            (mix ? AppUIStrings.decorMixTitle : (category?.title ?? AppUIStrings.decorStickerAllTitle)))
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return Button {
            showingPlaces = places
            mixCharacter = mix ? (mixCharacter ?? 0) : nil
            emojiCategory = category
        } label: {
            HStack(spacing: 6) {
                if let category {
                    if let image = DecorEmojiGlyphCache.image(asset: category.glyphAsset) {
                        Image(uiImage: image).resizable().scaledToFit()
                            .frame(width: 22, height: 22)
                    }
                } else {
                    Image(systemName: places ? "mappin.and.ellipse" : (mix ? "square.on.square" : "square.grid.2x2.fill"))
                        .font(.system(size: 16, weight: .medium))
                }
                Text(verbatim: title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(palette.primaryText)
            .padding(.horizontal, 11)
            .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
            .background(shape.fill(selected ? palette.menuSelectionAccent.opacity(0.18) : palette.surfaceRecessed))
            .overlay(shape.strokeBorder(
                selected ? palette.menuSelectionAccent : palette.subtleControlStroke,
                lineWidth: selected ? 1.5 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier("button.decor.emoji_category.\(identifier)")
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
                ForEach(templates.indices.lazy.map { (index: $0, template: templates[$0]) }, id: \.template.id) { index, template in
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
                    library.add(content: DecorStudioPolicy.templateContent(item.content), animation: item.animation)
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
                DecorStickerTextInput(
                    decor: decor, itemID: item.id, storedText: sticker.text,
                    placeholder: text(AppUIStrings.decorTextFieldPlaceholder),
                    onFinish: { commitDraftText(for: item.id) })
                    .id(item.id)
                typeColor(item, selected: Self.solidHex(sticker.fill), title: AppUIStrings.decorColorTitle) {
                    $0.fill = .solid($1)
                }
                typeControls(item, sticker)
            }
            if case .drawing(let drawing) = item.content {
                drawingEffectRow(item, drawing)
                inkSequenceControls(item, drawing)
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
                AppUIStrings.decorOpacityTitle, value: item.opacity * 100, range: 5...100, id: "opacity"
            ) { live, value in
                var next = item
                next.opacity = value / 100
                apply(next, live: live)
            }
            entrancePicker(item)
            exitPicker(item)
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
                Text(text(AppUIStrings.decorHandwritingGapTitle))
                    .font(.system(size: 13))
                    .foregroundStyle(palette.chromeInk(0.86))
                Spacer(minLength: 0)
                Text(verbatim: "\(handwritingPreferences.gapPercent)%")
                    .font(.system(size: 13, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.primaryText)
                Stepper("", value: $handwritingPreferences.gapPercent, in: 0...30, step: 2)
                    .labelsHidden()
                    .accessibilityLabel(text(AppUIStrings.decorHandwritingGapTitle))
                    .accessibilityValue("\(handwritingPreferences.gapPercent)%")
                    .accessibilityIdentifier("stepper.decor.handwriting.gap")
            }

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

    // MARK: - Text sticker inspector

    private func editType(
        _ item: DecorItem, live: Bool = false, _ edit: (inout DecorTextSticker) -> Void
    ) {
        guard !item.isLocked else { return }
        func mutate(_ target: inout DecorItem) {
            guard case .text(var value) = target.content else { return }
            edit(&value)
            target.content = .text(value)
        }
        if live {
            var next = item
            mutate(&next)
            decor.preview(next.normalized())
        } else {
            // Re-read on commit so ending text input and changing a control
            // on the same touch never overwrite one another.
            binding.update(item.id, mutate)
        }
    }

    private func typeColor(
        _ item: DecorItem, selected: String?, title: String,
        change: @escaping (inout DecorTextSticker, String) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            DecorColorWell(hex: selected ?? "#FFFFFF", label: text(title)) { live, hex in
                editType(item, live: live) { change(&$0, hex) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                colorRow(selected: selected, title: title) { hex in
                    editType(item) { change(&$0, hex) }
                }
            }
        }
        .disabled(item.isLocked)
        .id(item.id + title)
    }

    private func typeButton(
        _ item: DecorItem, _ symbol: String, _ label: String, _ selected: Bool,
        _ change: @escaping (inout DecorTextSticker) -> Void
    ) -> some View {
        iconButton(symbol, label, symbol) { editType(item, change) }
            .background(RoundedRectangle(cornerRadius: 7)
                .fill(palette.menuSelectionAccent.opacity(selected ? 0.28 : 0)))
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func typeControls(_ item: DecorItem, _ style: DecorTextSticker) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup(text(AppUIStrings.decorTypographyTitle)) {
                fontControls(item, style)
            }
            DisclosureGroup(text(AppUIStrings.decorTextFinishTitle)) {
                finishControls(item, style)
            }
            DisclosureGroup(text(AppUIStrings.decorEmoticonCanvasBubbleKindTitle)) {
                bubbleControls(item, style)
            }
        }
        .font(.system(size: 14, weight: .medium))
        .tint(palette.menuSelectionAccent)
        .foregroundStyle(palette.chromeInk(0.92))
        .disabled(item.isLocked)
        .id(item.id)
    }

    private func fontControls(_ item: DecorItem, _ style: DecorTextSticker) -> some View {
        VStack(spacing: 8) {
            Picker(text(AppUIStrings.subtitleStyleFontTitle), selection: Binding(
                get: { style.fontFamily },
                set: { family in editType(item) { $0.fontFamily = family } }
            )) {
                Text(text(AppUIStrings.subtitleStyleSystemTabTitle)).tag("")
                ForEach(Self.fontFamilies, id: \.self) { family in Text(verbatim: family).tag(family) }
                if !style.fontFamily.isEmpty && !Self.fontFamilies.contains(style.fontFamily) {
                    Text(verbatim: style.fontFamily).tag(style.fontFamily)
                }
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("picker.decor.font")
            HStack(spacing: 4) {
                typeButton(item, "bold", AppUIStrings.subtitleStyleBoldTitle, style.isBold) { $0.isBold.toggle() }
                typeButton(item, "italic", AppUIStrings.decorItalicTitle, style.isItalic) { $0.isItalic.toggle() }
                Spacer(minLength: 0)
                typeButton(item, "text.alignleft", AppUIStrings.decorAlignLeftTitle, style.alignment == .leading) {
                    $0.alignment = .leading
                }
                typeButton(item, "text.aligncenter", AppUIStrings.decorAlignCenterTitle, style.alignment == .center) {
                    $0.alignment = .center
                }
                typeButton(item, "text.alignright", AppUIStrings.decorAlignRightTitle, style.alignment == .trailing) {
                    $0.alignment = .trailing
                }
            }
            slider(AppUIStrings.subtitleStyleFontSizeTitle, value: style.fontSize,
                   range: 8...max(480, style.fontSize), id: "type_size") { live, number in
                editType(item, live: live) { $0.fontSize = number.rounded() }
            }
            slider(AppUIStrings.decorTrackingTitle, value: style.tracking, range: -200...1000, id: "tracking") { live, number in
                editType(item, live: live) { $0.tracking = number.rounded() }
            }
            slider(AppUIStrings.subtitleStyleLineSpacingTitle, value: style.lineSpacing * 100,
                   range: 50...400, id: "line_height") { live, number in
                editType(item, live: live) { $0.lineSpacing = number.rounded() / 100 }
            }
        }
    }

    private func finishControls(_ item: DecorItem, _ style: DecorTextSticker) -> some View {
        VStack(spacing: 8) {
            Stepper(value: Binding(
                get: { style.outlines.count },
                set: { count in
                    editType(item) { sticker in
                        if count < sticker.outlines.count {
                            sticker.outlines = Array(sticker.outlines.prefix(count))
                        } else if count > sticker.outlines.count {
                            let hex = sticker.outlines.last?.colorHex == "#000000" ? "#FFFFFF" : "#000000"
                            sticker.outlines.append(DecorOutline(colorHex: hex, width: 8))
                        }
                    }
                }), in: 0...DecorLimits.maximumOutlineCount) {
                    Text(text(AppUIStrings.decorTextOutlineTitle) + " " + String(style.outlines.count))
                }
            .accessibilityIdentifier("stepper.decor.outlines")
            ForEach(style.outlines.indices, id: \.self) { index in
                slider(AppUIStrings.decorHandwritingWidthTitle, value: style.outlines[index].width,
                       range: 0...200, id: "outline_\(index)") { live, number in
                    editType(item, live: live) {
                        if $0.outlines.indices.contains(index) { $0.outlines[index].width = number.rounded() }
                    }
                }
                typeColor(item, selected: style.outlines[index].colorHex, title: AppUIStrings.decorTextOutlineTitle) {
                    if $0.outlines.indices.contains(index) { $0.outlines[index].colorHex = $1 }
                }
            }
            Toggle(text(AppUIStrings.subtitleStyleShadowTitle), isOn: Binding(
                get: { style.shadow != nil },
                set: { enabled in editType(item) { $0.shadow = enabled ? DecorShadow() : nil } }))
            if let shadow = style.shadow {
                typeColor(item, selected: shadow.colorHex, title: AppUIStrings.subtitleStyleShadowTitle) {
                    $0.shadow?.colorHex = $1
                }
                slider(AppUIStrings.decorBlurTitle, value: shadow.blur, range: 0...200, id: "blur") { live, number in
                    editType(item, live: live) { $0.shadow?.blur = number.rounded() }
                }
                slider(AppUIStrings.subtitleStyleShadowXTitle, value: shadow.offsetX,
                       range: -400...400, id: "shadow_x") { live, number in
                    editType(item, live: live) { $0.shadow?.offsetX = number.rounded() }
                }
                slider(AppUIStrings.subtitleStyleShadowYTitle, value: shadow.offsetY,
                       range: -400...400, id: "shadow_y") { live, number in
                    editType(item, live: live) { $0.shadow?.offsetY = number.rounded() }
                }
            }
        }
    }

    private func bubbleControls(_ item: DecorItem, _ style: DecorTextSticker) -> some View {
        VStack(spacing: 8) {
            Picker(text(AppUIStrings.decorBubbleShapeTitle), selection: Binding(
                get: { DecorStudioPolicy.BubbleStyle.read(style) },
                set: { choice in editType(item) { choice.apply(to: &$0) } }
            )) {
                Text(text(AppUIStrings.decorHandwritingBackdropNoneTitle)).tag(DecorStudioPolicy.BubbleStyle.off)
                Text(text(AppUIStrings.decorBubbleAutoTitle)).tag(DecorStudioPolicy.BubbleStyle.auto)
                Text(text(AppUIStrings.decorBubbleRoundTitle)).tag(DecorStudioPolicy.BubbleStyle.round)
                Text(text(AppUIStrings.decorBubbleSquareTitle)).tag(DecorStudioPolicy.BubbleStyle.square)
                Text(text(AppUIStrings.decorBubbleThoughtTitle)).tag(DecorStudioPolicy.BubbleStyle.thought)
                Text(text(AppUIStrings.decorBubbleShoutTitle)).tag(DecorStudioPolicy.BubbleStyle.shout)
            }
            .pickerStyle(.menu)
            .accessibilityIdentifier("picker.decor.bubble_shape")
            if let backdrop = style.backdrop, DecorStudioPolicy.BubbleStyle.read(style) != .off {
                typeColor(item, selected: backdrop.fillHex, title: AppUIStrings.decorEmoticonCanvasBubbleKindTitle) {
                    $0.backdrop?.fillHex = $1
                }
                if let bubble = style.captionBubble {
                    slider(AppUIStrings.decorWrapWidthTitle, value: bubble.wrapWidth,
                           range: 480...3200, id: "wrap_width") { live, number in
                        editType(item, live: live) { $0.captionBubble?.wrapWidth = number.rounded() }
                    }
                }
                slider(AppUIStrings.decorHandwritingBackdropThicknessTitle, value: backdrop.paddingX,
                       range: 0...max(250, backdrop.paddingX), id: "bubble_padding") { live, number in
                    editType(item, live: live) {
                        $0.backdrop?.paddingX = number.rounded()
                        $0.backdrop?.paddingY = (number * 0.62).rounded()
                    }
                }
                if backdrop.shape != .bubbleShout {
                    slider(AppUIStrings.decorTailTitle, value: backdrop.tailAngleDegrees ?? 90,
                           range: -360...360, id: "tail_angle") { live, number in
                        editType(item, live: live) { $0.backdrop?.tailAngleDegrees = number.rounded() }
                    }
                }
            }
        }
    }

    private func inkSequenceControls(_ item: DecorItem, _ drawing: DecorDrawing) -> some View {
        HStack {
            Text(text(AppUIStrings.decorInkTimingTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
            Spacer(minLength: 0)
            Menu {
                Button(text(AppUIStrings.decorHandwritingReplayTitle)) {
                    binding.setDrawingEffect(item.id, .asWritten, drawing.speed)
                }
                Button(text(AppUIStrings.decorInkFitTitle)) { binding.sequenceInk(item.id, false) }
                Button(text(AppUIStrings.decorInkSequenceTitle)) { binding.sequenceInk(item.id, true) }
                    .disabled(!DecorStudioPolicy.canSequence(decor.document, selected: item))
            } label: {
                Label(text(drawing.playback == .fitEntrance ? AppUIStrings.decorInkFitTitle :
                            drawing.playback == .none ? AppUIStrings.decorHandwritingBackdropNoneTitle :
                            AppUIStrings.decorHandwritingReplayTitle), systemImage: "pencil.and.scribble")
                    .font(.system(size: 13, weight: .medium))
            }
            .accessibilityIdentifier("menu.decor.ink_timing")
        }
        .disabled(item.isLocked || item.isHidden)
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
                .disabled(!isOn || drawing.playback == .fitEntrance)
                .opacity(isOn && drawing.playback != .fitEntrance ? 1 : 0.35)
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

    private func commitDraftText(for id: String) {
        guard let draft = decor.takeTextDraft(for: id),
              let committed = Self.committedTextSticker(
                items: decor.document.items, draftItemID: id, draftText: draft.text)
        else { return }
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

    private func colorRow(selected: String?, title: String = AppUIStrings.decorColorTitle, onSelect: @escaping (String) -> Void) -> some View {
        HStack(spacing: 8) {
            Text(text(title))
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
                .accessibilityLabel(text(title) + " " + hex)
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

    // Exit uses the renderer’s reversed entrance path. Writing modes are
    // intentionally excluded because they change the shared text unit.
    private static let exitChoices: [(DecorAnimation.Entrance, String)] = [
        (.none, AppUIStrings.decorExitNoneTitle),
        (.fade, AppUIStrings.decorExitFadeTitle),
        (.pop, AppUIStrings.decorExitPopTitle),
        (.zoom, AppUIStrings.decorExitZoomTitle),
        (.spin, AppUIStrings.decorExitSpinTitle),
        (.bounce, AppUIStrings.decorExitBounceTitle),
        (.slideFromLeft, AppUIStrings.decorExitLeftTitle),
        (.slideFromRight, AppUIStrings.decorExitRightTitle),
        (.slideFromTop, AppUIStrings.decorExitTopTitle),
        (.slideFromBottom, AppUIStrings.decorExitBottomTitle),
    ]

    private func exitPicker(_ item: DecorItem) -> some View {
        HStack(spacing: 10) {
            Text(text(AppUIStrings.decorExitTitle))
                .font(.system(size: 13))
                .foregroundStyle(palette.chromeInk(0.86))
            Spacer(minLength: 0)
            Picker(
                text(AppUIStrings.decorExitTitle),
                selection: Binding(
                    get: { item.animation.exit },
                    set: { effect in
                        guard effect != item.animation.exit else { return }
                        binding.update(item.id) { current in
                            DecorStudioPolicy.setExit(effect, on: &current)
                        }
                    })
            ) {
                ForEach(Self.exitChoices, id: \.0) { choice in
                    Text(text(choice.1)).tag(choice.0)
                }
            }
            .pickerStyle(.menu)
            .tint(palette.menuSelectionAccent)
            .accessibilityIdentifier("picker.decor.exit")
        }
    }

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

/// Native color sampling and opacity. Changes stay in the editor preview
/// until dismissal, including a swipe down or a tap outside the popover.
private struct DecorColorWell: View {
    let hex: String
    let label: String
    let change: (Bool, String) -> Void
    @State private var presented = false
    @State private var pending: String?

    var body: some View {
        Button {
            pending = nil
            presented = true
        } label: {
            Image(systemName: "paintpalette.fill")
                .symbolRenderingMode(.multicolor)
                .frame(width: TaptionControlMetrics.minimumTouchTargetHeight,
                       height: TaptionControlMetrics.minimumTouchTargetHeight)
        }
        .accessibilityLabel(label)
        .accessibilityValue(hex)
        .popover(isPresented: $presented, arrowEdge: .bottom) {
            DecorColorPicker(hex: hex) { color in
                pending = color
                change(true, color)
            }
            .frame(minWidth: 320, minHeight: 500)
            .onDisappear {
                guard let last = pending else { return }
                pending = nil
                change(false, last)
            }
        }
    }
}

private struct DecorColorPicker: UIViewControllerRepresentable {
    let hex: String
    let preview: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(preview: preview) }

    func makeUIViewController(context: Context) -> UIColorPickerViewController {
        let picker = UIColorPickerViewController()
        let value = DecorColor.components(hex)
        picker.selectedColor = UIColor(red: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
        picker.supportsAlpha = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIColorPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIColorPickerViewControllerDelegate {
        let preview: (String) -> Void

        init(preview: @escaping (String) -> Void) { self.preview = preview }

        func colorPickerViewController(
            _ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool
        ) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard color.getRed(&r, green: &g, blue: &b, alpha: &a) else { return }
            let values = [r, g, b, a].map { Int((min(1, max(0, $0)) * 255).rounded()) }
            let bytes = values[3] == 255 ? values.prefix(3) : values.prefix(4)
            preview("#" + bytes.map { String(format: "%02X", $0) }.joined())
        }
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

/// Keep search updates local to the place picker, outside the editor's state.
private struct DecorPlacePicker: View {
    let add: (DecorTemplate) -> Void
    let palette: EditorChromePalette
    @Environment(\.appUILocalization) private var localization
    @State private var region = ""
    @State private var query = ""
    private static let columns = [GridItem(.adaptive(minimum: 72, maximum: 96), spacing: 8)]

    var body: some View {
        let korean = localization.language == .korean
        let places = DecorPlaces.matches(region: region, query: query)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker(localization.text(AppUIStrings.decorPlacesAll), selection: $region) {
                    Text(verbatim: localization.text(AppUIStrings.decorPlacesAll)).tag("")
                    ForEach(DecorPlaces.regions, id: \.id) { area in
                        Text(verbatim: korean ? area.korean : area.english).tag(area.id)
                    }
                }
                .pickerStyle(.menu)
                .tint(palette.menuSelectionAccent)
                .accessibilityIdentifier("picker.decor.places.region")
                TextField(localization.text(AppUIStrings.decorPlacesSearch), text: $query)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 8)
                    .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                    .background(palette.surfaceRecessed, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityIdentifier("field.decor.places.search")
            }
            if places.isEmpty {
                Text(verbatim: localization.text(AppUIStrings.decorPlacesEmpty))
                    .foregroundStyle(palette.primaryText)
            }
            LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 8) {
                ForEach(places, id: \.key) { place in
                    Button {
                        add(place.template)
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8).fill(palette.surfaceRecessed)
                            if let image = DecorThumbnailCache.image(for: place.template) {
                                Image(uiImage: image).resizable().scaledToFit()
                            }
                        }
                        .aspectRatio(1, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: [korean ? place.korean : place.english, place.country]
                        .filter { !$0.isEmpty }.joined(separator: ", ")))
                    .accessibilityIdentifier("button.decor.add." + place.template.id)
                }
            }
        }
    }
}
