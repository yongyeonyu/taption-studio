import SwiftUI

/// `KAO1125A01`: browse the bundled kaomoji by category or Korean tag and pick
/// one. The view only reports the pick; the presenter inserts it at the caret
/// of the subtitle being edited.
///
/// It has no text field on purpose: it opens while a subtitle is being typed,
/// and any other field taking first responder ends that edit session
/// (`SubtitleMultilineTextInputView` blocked resign → software-keyboard Hide).
/// Search is a tap on a tag instead.
struct KaomojiPickerView: View {
    let library: KaomojiLibrary
    let settings: EditorInterfaceSettings
    let localization: AppUILocalization
    let onPick: (String) -> Void
    let onClose: () -> Void

    @State private var tag: String?
    @State private var categoryID: String?

    private var palette: EditorChromePalette { settings.palette }

    private var selectedCategoryID: String? {
        categoryID ?? library.categories.first?.id
    }

    private var visibleItems: [KaomojiLibrary.Item] {
        if let tag { return library.items(taggedWith: tag) }
        return library.items(matching: "", in: selectedCategoryID)
    }

    private var tags: [String] {
        guard let id = selectedCategoryID else { return [] }
        return library.popularTags(in: id, limit: 12)
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            categoryBar
            tagBar
            itemGrid
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.popupBackground,
                    in: RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius)
                .stroke(palette.popupBorder, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
        .accessibilityIdentifier("popup.kaomoji_picker")
    }

    private var header: some View {
        HStack {
            Text(localization.text(key: "kaomoji.picker.title", source: ""))
                .font(.headline)
                .foregroundStyle(palette.primaryText)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(localization.text(key: "kaomoji.picker.close", source: ""))
            .accessibilityIdentifier("button.kaomoji_picker.close")
        }
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(library.categories) { category in
                    let selected = category.id == selectedCategoryID
                    chip(categoryName(category), selected: selected,
                         id: "button.kaomoji_picker.category.\(category.id)") {
                        categoryID = category.id
                        tag = nil
                    }
                }
            }
        }
    }

    /// The selected category's most used tags. A tag searches every category.
    private var tagBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(palette.mutedText)
                    .accessibilityHidden(true)
                ForEach(tags, id: \.self) { value in
                    chip("#\(value)", selected: value == tag,
                         id: "button.kaomoji_picker.tag.\(value)") {
                        tag = value == tag ? nil : value
                    }
                    .accessibilityLabel(value)
                }
            }
        }
        .accessibilityLabel(localization.text(key: "kaomoji.picker.search", source: ""))
    }

    private func chip(
        _ title: String,
        selected: Bool,
        id: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? palette.accentPrimary : palette.secondaryText)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(
                    selected ? palette.accentPrimary.opacity(0.16) : palette.surfaceRecessed,
                    in: Capsule()
                )
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var itemGrid: some View {
        Group {
            if visibleItems.isEmpty {
                Text(localization.text(key: "kaomoji.picker.no_results", source: ""))
                    .font(.subheadline)
                    .foregroundStyle(palette.mutedText)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                        ForEach(visibleItems, id: \.self) { item in
                            Button {
                                onPick(item.text)
                            } label: {
                                Text(item.text)
                                    .font(.system(size: 17))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                                    .foregroundStyle(palette.primaryText)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .padding(.horizontal, 6)
                                    .background(palette.surfaceRecessed,
                                                in: RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(itemLabel(item))
                            .accessibilityHint(localization.text(key: "kaomoji.picker.item_hint", source: ""))
                        }
                    }
                }
                .accessibilityIdentifier("grid.kaomoji_picker.items")
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func categoryName(_ category: KaomojiLibrary.Category) -> String {
        let text = localization.text(key: category.localizationKey, source: "")
        return text.isEmpty ? category.name : text
    }

    /// VoiceOver reads the tags; the kaomoji's own glyphs read as noise.
    private func itemLabel(_ item: KaomojiLibrary.Item) -> String {
        localization.text(key: "kaomoji.picker.item_label", source: "")
            .replacingOccurrences(of: "{value1}", with: item.tags.joined(separator: ", "))
    }
}
