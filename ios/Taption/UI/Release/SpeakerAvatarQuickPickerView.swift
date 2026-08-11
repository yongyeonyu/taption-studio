import SwiftUI

struct SpeakerAvatarQuickPickerView: View {
    let segment: SubtitleSegment
    let lineIndex: Int
    let settings: SubtitleStyleSettings
    let expressionOnly: Bool
    let onChoose: (SpeakerAvatarEditChoice, SpeakerAvatarEditScope) -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @Environment(\.editorInterfaceSettings) private var editorInterfaceSettings
    @State private var selectedPack: SpeakerAvatarPackKind = .talking
    @State private var scope: SpeakerAvatarEditScope = .cue

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(
                expressionOnly ? .fixed(expressionTileSize) : .flexible(),
                spacing: 6
            ),
            count: SpeakerAvatarPackManifest.gridDimension
        )
    }

    private var expressionTileSize: CGFloat { 76 }

    init(
        segment: SubtitleSegment,
        lineIndex: Int,
        settings: SubtitleStyleSettings,
        expressionOnly: Bool = false,
        onChoose: @escaping (SpeakerAvatarEditChoice, SpeakerAvatarEditScope) -> Void
    ) {
        self.segment = segment
        self.lineIndex = lineIndex
        self.settings = settings
        self.expressionOnly = expressionOnly
        self.onChoose = onChoose
        _selectedPack = State(initialValue: expressionOnly ? .expression : .talking)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !expressionOnly {
                Text(appUILocalization.text(AppUIStrings.speakerAvatarPerformanceTitle))
                    .font(.headline)
            }

            if !expressionOnly {
                Picker(
                    appUILocalization.text(AppUIStrings.speakerAvatarApplyScopeTitle),
                    selection: $scope
                ) {
                    Text(appUILocalization.text(AppUIStrings.speakerAvatarThisCueTitle))
                        .tag(SpeakerAvatarEditScope.cue)
                    Text(appUILocalization.text(AppUIStrings.speakerAvatarSameSpeakerTitle))
                        .tag(SpeakerAvatarEditScope.speaker)
                }
                .pickerStyle(.segmented)

                HStack(spacing: 8) {
                    modeButton(
                        title: AppUIStrings.speakerAvatarRepresentativeTitle,
                        systemImage: "person.crop.circle",
                        choice: .representative,
                        isSelected: resolvedMode == .representative,
                        isEnabled: true
                    )
                    modeButton(
                        title: AppUIStrings.speakerAvatarAutomaticTitle,
                        systemImage: "wand.and.stars",
                        choice: .automatic,
                        isSelected: resolvedMode == .automatic,
                        isEnabled: capabilities.supportsAutomaticTalking
                    )
                }

                Picker(
                    appUILocalization.text(AppUIStrings.speakerAvatarPackTitle),
                    selection: $selectedPack
                ) {
                    Text(appUILocalization.text(AppUIStrings.speakerAvatarTalkingPackTitle))
                        .tag(SpeakerAvatarPackKind.talking)
                    Text(appUILocalization.text(AppUIStrings.speakerAvatarExpressionPackTitle))
                        .tag(SpeakerAvatarPackKind.expression)
                        .disabled(!capabilities.hasExpressions)
                }
                .pickerStyle(.segmented)
            }

            if expressionOnly {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(capabilities.tiles(for: selectedPack), id: \.self) { tile in
                        tileButton(tile: tile)
                            .frame(width: expressionTileSize, height: expressionTileSize)
                    }
                }
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(capabilities.tiles(for: selectedPack), id: \.self) { tile in
                            tileButton(tile: tile)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(expressionOnly ? 10 : 16)
        .frame(
            minWidth: expressionOnly ? 448 : 320,
            idealWidth: expressionOnly ? 456 : 360,
            maxWidth: expressionOnly ? 464 : 440
        )
        .frame(
            minHeight: expressionOnly ? 424 : 360,
            idealHeight: expressionOnly ? 424 : 440,
            maxHeight: expressionOnly ? 424 : .infinity
        )
        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
        .background(editorInterfaceSettings.palette.popupBackground)
    }

    private var speakerSlotIndex: Int? {
        let lineCount = max(
            1,
            SubtitleLineDisplayPolicy.displayLines(for: segment.text).count
        )
        let assignments = segment.resolvedSpeakerLineAssignments(lineCount: lineCount)
        guard assignments.indices.contains(lineIndex) else { return nil }
        return SubtitleStyleSettings.slotIndex(forSpeakerID: assignments[lineIndex])
    }

    private var behavior: SpeakerAvatarSpeakerBehavior? {
        speakerSlotIndex.map { settings.normalized.speakerAvatarBehavior(for: $0) }
    }

    private var character: SpeakerAvatarCharacterReference? {
        behavior?.character
    }

    private var capabilities: SpeakerAvatarPackCapabilities {
        character.map {
            SpeakerAvatarPackCapabilityRegistry.shared.capabilities(for: $0)
        } ?? .representativeOnly
    }

    private var resolvedMode: SpeakerAvatarPlaybackMode {
        let performance = segment.speakerAvatarPerformance(at: lineIndex)
        if performance?.manualSelection != nil { return .manual }
        let mode = performance?.modeOverride ?? behavior?.mode ?? .representative
        return mode == .automatic && !capabilities.supportsAutomaticTalking
            ? .representative
            : mode
    }

    private var resolvedManualSelection: SpeakerAvatarTileSelection? {
        segment.speakerAvatarPerformance(at: lineIndex)?.manualSelection
            ?? behavior?.defaultSelection
    }

    @ViewBuilder
    private func modeButton(
        title: String,
        systemImage: String,
        choice: SpeakerAvatarEditChoice,
        isSelected: Bool,
        isEnabled: Bool
    ) -> some View {
        Button {
            onChoose(choice, scope)
        } label: {
            Label(appUILocalization.text(title), systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .frame(minHeight: TaptionControlMetrics.minimumTouchTargetHeight)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            isSelected
                                ? editorInterfaceSettings.palette.accentPrimary.opacity(0.24)
                                : editorInterfaceSettings.palette.subtleControlFill
                        )
                )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.42)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private func tileButton(tile: Int) -> some View {
        let selection = SpeakerAvatarTileSelection(pack: selectedPack, tile: tile)
        let isSelected = resolvedMode == .manual && resolvedManualSelection == selection
        Button {
            onChoose(.manual(selection), expressionOnly ? .cue : scope)
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            isSelected
                                ? editorInterfaceSettings.palette.accentPrimary.opacity(0.24)
                                : editorInterfaceSettings.palette.subtleControlFill
                        )
                    if let character {
                        SpeakerAvatarBadgeView(
                            token: SpeakerAvatarFrameToken.make(
                                character: character,
                                selection: selection
                            ),
                            accentColor: speakerAccentColor,
                            size: expressionOnly ? 62 : 48,
                            cropMode: settings.normalized.speakerAvatarProjectConfiguration.shape.cropMode,
                            showsBorder: speakerBorderStyle.isVisible,
                            backgroundColor: speakerBackgroundColor,
                            borderColor: speakerBorderColor,
                            borderStyle: speakerBorderStyle,
                            squareCornerRadius: min(
                                24,
                                CGFloat(settings.normalized.backgroundCornerRadius)
                                    * (expressionOnly ? 62 : 48) / 44
                            )
                        )
                    }
                    Text(String(tile))
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(editorInterfaceSettings.palette.primaryText)
                        .padding(3)
                        .background(.thinMaterial, in: Capsule())
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
                .aspectRatio(1, contentMode: .fit)

                if selectedPack == .expression && !expressionOnly {
                    Text(expressionTitle(for: tile))
                        .font(.system(size: 9, weight: .semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.65)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, minHeight: 22, alignment: .top)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(character == nil)
        .accessibilityLabel(tileAccessibilityLabel(tile))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var speakerAccentColor: Color {
        guard let speakerSlotIndex else { return .accentColor }
        return SpeakerPalette.color(
            hex: settings.normalized.speakerColorHex(for: speakerSlotIndex)
        )
    }

    private var speakerBackgroundColor: Color? {
        guard let speakerSlotIndex else { return nil }
        let hex = settings.normalized.speakerAvatarBackgroundColorHex(for: speakerSlotIndex)
        return hex.isEmpty ? nil : SpeakerPalette.color(hex: hex)
    }

    private var speakerBorderStyle: SpeakerAvatarBorderStyle {
        guard let speakerSlotIndex else { return .none }
        return settings.normalized.speakerAvatarBorderStyle(for: speakerSlotIndex)
    }

    private var speakerBorderColor: Color {
        guard let speakerSlotIndex else { return .accentColor }
        return SpeakerPalette.color(
            hex: settings.normalized.speakerAvatarBorderColorHex(for: speakerSlotIndex)
        )
    }

    private func tileAccessibilityLabel(_ tile: Int) -> String {
        if selectedPack == .expression {
            let numberLabel = appUILocalization.text(
                AppUIStrings.speakerAvatarExpressionTileNameTemplate,
                replacements: ["{number}": String(tile)]
            )
            return expressionTitle(for: tile) + ", " + numberLabel
        }
        let template = selectedPack == .expression
            ? AppUIStrings.speakerAvatarExpressionTileNameTemplate
            : AppUIStrings.speakerAvatarTalkingTileNameTemplate
        return appUILocalization.text(
            template,
            replacements: ["{number}": String(tile)]
        )
    }

    private func expressionTitle(for tile: Int) -> String {
        let source = AppUIStrings.speakerAvatarExpressionTitleSource(for: tile)
        return appUILocalization.text(
            source,
            replacements: ["{number}": String(tile)]
        )
    }
}
