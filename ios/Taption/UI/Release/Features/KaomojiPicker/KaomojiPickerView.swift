import SwiftUI
import UIKit

/// `KAO1125A01`: browse the bundled kaomoji by category or Korean tag and pick
/// one. The view only reports the pick; the presenter inserts it at the caret
/// of the subtitle being edited.
///
/// It has no text field of its own on purpose: it opens while a subtitle is
/// being typed, and any other field taking first responder ends that edit
/// session (`SubtitleMultilineTextInputView` blocked resign → software-keyboard
/// Hide). Search is a tap on a tag, or (`KAOSRC1208`) a word typed on the same
/// keyboard: it goes into the subtitle, the picker reads it back as the search
/// word (`KaomojiPickerSearchPolicy`), and a pick replaces it.
struct KaomojiPickerView: View {
    let library: KaomojiLibrary
    let settings: EditorInterfaceSettings
    let localization: AppUILocalization
    /// The picked text, and the typed search word's range to replace (nil
    /// when nothing was typed).
    let onPick: (String, NSRange?) -> Void
    let onClose: () -> Void
    /// `FEAT-030`: nil hides the text-art tab (library missing).
    var artLibrary: FeaturePhoneArtLibrary? = nil
    var onPickArt: ([String], NSRange?) -> Void = { _, _ in }
    /// The edited subtitle's text and caret; nil when it cannot be read.
    var searchContext: () -> (text: String, selection: NSRange)? = { nil }
    /// `KAOCLR1208`: the anchor the typed word is measured from, reported
    /// whenever it changes, so the presenter can take the word out again if
    /// the picker closes without a pick.
    var onSearchAnchorChange: (KaomojiPickerSearchAnchor?) -> Void = { _ in }

    @State private var searchAnchor: KaomojiPickerSearchAnchor?
    @State private var typed: KaomojiPickerSearchPolicy.Typed?
    @State private var showsArt = false
    @State private var tag: String?
    @State private var categoryID: String?

    private var palette: EditorChromePalette { settings.palette }

    /// The art library while its tab is selected.
    private var art: FeaturePhoneArtLibrary? { showsArt ? artLibrary : nil }

    private var selectedCategoryID: String? {
        if let categoryID { return categoryID }
        if let art { return art.categories.first?.id }
        return library.categories.first?.id
    }

    private var query: String { typed?.query ?? "" }

    /// Reads the subtitle again: the word typed since the picker opened, or a
    /// new anchor at the caret when the text no longer fits the old one.
    private func refreshTypedSearch() -> KaomojiPickerSearchPolicy.Typed? {
        guard let context = searchContext() else {
            searchAnchor = nil
            typed = nil
            return nil
        }
        if let searchAnchor,
           let found = KaomojiPickerSearchPolicy.typed(
            since: searchAnchor, text: context.text, selection: context.selection
           ) {
            typed = found
            return found
        }
        searchAnchor = KaomojiPickerSearchAnchor(text: context.text, selection: context.selection)
        typed = nil
        return nil
    }

    /// The range a pick replaces: the typed word, read at the moment of the pick.
    private func typedRangeForPick() -> NSRange? {
        guard let found = refreshTypedSearch(), found.range.length > 0 else { return nil }
        return found.range
    }

    private var visibleArts: [FeaturePhoneArtLibrary.Item] {
        guard let art else { return [] }
        if !query.isEmpty {
            return art.items(matching: query) { categoryName(key: $0.localizationKey, fallback: $0.name) }
        }
        if let tag { return art.items(taggedWith: tag) }
        return art.items(in: selectedCategoryID)
    }

    private var categories: [(id: String, name: String)] {
        if let art {
            return art.categories.map { ($0.id, categoryName(key: $0.localizationKey, fallback: $0.name)) }
        }
        return library.categories.map { ($0.id, categoryName(key: $0.localizationKey, fallback: $0.name)) }
    }

    private var visibleItems: [KaomojiLibrary.Item] {
        if !query.isEmpty {
            return library.items(matching: query, in: nil) {
                categoryName(key: $0.localizationKey, fallback: $0.name)
            }
        }
        if let tag { return library.items(taggedWith: tag) }
        return library.items(matching: "", in: selectedCategoryID)
    }

    private var tags: [String] {
        guard let id = selectedCategoryID else { return [] }
        if let art { return art.popularTags(in: id, limit: 12) }
        return library.popularTags(in: id, limit: 12)
    }

    var body: some View {
        VStack(spacing: 10) {
            header
            categoryBar
            tagBar
            if art == nil { itemGrid } else { artGrid }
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
        // A container keeps each control's own identifier under the popup's.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("popup.kaomoji_picker")
        .onAppear { _ = refreshTypedSearch() }
        .onChange(of: searchAnchor, initial: true) { _, anchor in onSearchAnchorChange(anchor) }
        .onReceive(NotificationCenter.default.publisher(for: UITextView.textDidChangeNotification)) { _ in
            _ = refreshTypedSearch()
        }
    }

    private var header: some View {
        HStack {
            if artLibrary == nil {
                Text(localization.text(key: "kaomoji.picker.title", source: ""))
                    .font(.headline)
                    .foregroundStyle(palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
            } else {
                modeChip("kaomoji.picker.title", art: false, id: "button.kaomoji_picker.mode.kaomoji")
                modeChip("art.picker.tab", art: true, id: "button.kaomoji_picker.mode.art")
            }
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
                ForEach(categories, id: \.id) { category in
                    let selected = category.id == selectedCategoryID
                    chip(category.name, selected: selected,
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
                searchField
                ForEach(query.isEmpty ? tags : [], id: \.self) { value in
                    chip("#\(value)", selected: value == tag,
                         id: "button.kaomoji_picker.tag.\(value)") {
                        tag = value == tag ? nil : value
                    }
                    .accessibilityLabel(value)
                }
            }
        }
    }

    /// `KAOFLD1209`: the search word, drawn as a field that already has the
    /// keyboard (accent outline and a caret). It takes no focus of its own:
    /// the word is typed on the subtitle's keyboard, so a tap has nothing to
    /// do, and without the caret the row read as a field that ignored taps.
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(palette.accentPrimary)
                .accessibilityHidden(true)
            HStack(spacing: 2) {
                if !query.isEmpty {
                    Text(query)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                }
                SearchCaret(color: palette.accentPrimary)
                if query.isEmpty {
                    Text(localization.text(key: "kaomoji.picker.search_prompt", source: ""))
                        .font(.subheadline)
                        .foregroundStyle(palette.mutedText)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(localization.text(key: "kaomoji.picker.search", source: ""))
            .accessibilityValue(query)
            .accessibilityIdentifier("field.kaomoji_picker.search")
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(palette.surfaceRecessed, in: Capsule())
        .overlay {
            Capsule()
                .stroke(palette.accentPrimary, lineWidth: 1.5)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("group.kaomoji_picker.search_field")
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
                                onPick(item.text, typedRangeForPick())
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

    @ViewBuilder
    private var artGrid: some View {
        if visibleArts.isEmpty {
            Text(localization.text(key: "kaomoji.picker.no_results", source: ""))
                .font(.subheadline)
                .foregroundStyle(palette.mutedText)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            artList
        }
    }

    private var artList: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 8)], spacing: 8) {
                ForEach(visibleArts) { item in
                    Button {
                        onPickArt(item.lines, typedRangeForPick())
                    } label: {
                        Text(item.text)
                            .font(.custom(FeaturePhoneArtFont.resolvedName, fixedSize: 12))
                            .multilineTextAlignment(.leading)
                            .lineLimit(item.lines.count)
                            .minimumScaleFactor(0.5)
                            .foregroundStyle(palette.primaryText)
                            .frame(maxWidth: .infinity, minHeight: 120)
                            .padding(6)
                            .background(palette.surfaceRecessed,
                                        in: RoundedRectangle(cornerRadius: TaptionDesignMetrics.controlCornerRadius))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        localization.text(key: "art.picker.item_label", source: "")
                            .replacingOccurrences(
                                of: "{value1}",
                                with: ([item.name] + item.tags).joined(separator: ", ")
                            )
                    )
                    .accessibilityHint(localization.text(key: "art.picker.item_hint", source: ""))
                }
            }
        }
        .accessibilityIdentifier("grid.kaomoji_picker.arts")
        .frame(maxHeight: .infinity)
    }

    private func modeChip(_ key: String, art: Bool, id: String) -> some View {
        chip(localization.text(key: key, source: ""), selected: showsArt == art, id: id) {
            showsArt = art
            categoryID = nil
            tag = nil
        }
    }

    private func categoryName(key: String, fallback: String) -> String {
        let text = localization.text(key: key, source: "")
        return text.isEmpty ? fallback : text
    }

    /// VoiceOver reads the tags; the kaomoji's own glyphs read as noise.
    private func itemLabel(_ item: KaomojiLibrary.Item) -> String {
        localization.text(key: "kaomoji.picker.item_label", source: "")
            .replacingOccurrences(of: "{value1}", with: item.tags.joined(separator: ", "))
    }
}

/// A text caret that blinks like the system one; steady with Reduce Motion.
private struct SearchCaret: View {
    let color: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    var body: some View {
        RoundedRectangle(cornerRadius: 1)
            .fill(color)
            .frame(width: 2, height: 18)
            .opacity(dimmed ? 0.15 : 1)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                    dimmed = true
                }
            }
    }
}
