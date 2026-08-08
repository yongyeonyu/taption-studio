import SwiftUI

struct SpeakerAvatarQuickPickerView: View {
    let segment: SubtitleSegment
    let lineIndex: Int
    let settings: SubtitleStyleSettings
    let onChoose: (SpeakerAvatarEditChoice, SpeakerAvatarEditScope) -> Void

    @Environment(\.appUILocalization) private var appUILocalization
    @State private var selectedPack: SpeakerAvatarPackKind = .talking
    @State private var scope: SpeakerAvatarEditScope = .cue

    private let columns = Array(
        repeating: GridItem(.flexible(), spacing: 6),
        count: SpeakerAvatarPackManifest.gridDimension
    )

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(appUILocalization.text(AppUIStrings.speakerAvatarPerformanceTitle))
                .font(.headline)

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
                    isSelected: resolvedMode == .representative
                )
                modeButton(
                    title: AppUIStrings.speakerAvatarAutomaticTitle,
                    systemImage: "wand.and.stars",
                    choice: .automatic,
                    isSelected: resolvedMode == .automatic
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
            }
            .pickerStyle(.segmented)

            ScrollView {
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(SpeakerAvatarTileSelection.validTileRange, id: \.self) { tile in
                        tileButton(tile: tile)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .padding(16)
        .frame(minWidth: 320, idealWidth: 360, maxWidth: 420)
        .frame(minHeight: 360, idealHeight: 440)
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

    private var resolvedMode: SpeakerAvatarPlaybackMode {
        let performance = segment.speakerAvatarPerformance(at: lineIndex)
        if performance?.manualSelection != nil { return .manual }
        return performance?.modeOverride ?? behavior?.mode ?? .representative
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
        isSelected: Bool
    ) -> some View {
        Button {
            onChoose(choice, scope)
        } label: {
            Label(appUILocalization.text(title), systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSelected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.1))
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func tileButton(tile: Int) -> some View {
        let selection = SpeakerAvatarTileSelection(pack: selectedPack, tile: tile)
        let isSelected = resolvedMode == .manual && resolvedManualSelection == selection
        Button {
            onChoose(.manual(selection), scope)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.08))
                if let character {
                    SpeakerAvatarBadgeView(
                        token: SpeakerAvatarFrameToken.make(
                            character: character,
                            selection: selection
                        ),
                        accentColor: speakerAccentColor,
                        size: 48,
                        cropMode: settings.normalized.speakerAvatarProjectConfiguration.shape.cropMode,
                        showsBorder: settings.normalized.speakerAvatarProjectConfiguration.shape == .circle,
                        backgroundColor: speakerBackgroundColor
                    )
                }
                Text(String(tile))
                    .font(.caption2.monospacedDigit().weight(.bold))
                    .foregroundStyle(.primary)
                    .padding(3)
                    .background(.thinMaterial, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
            .aspectRatio(1, contentMode: .fit)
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

    private func tileAccessibilityLabel(_ tile: Int) -> String {
        let template = selectedPack == .expression
            ? AppUIStrings.speakerAvatarExpressionTileNameTemplate
            : AppUIStrings.speakerAvatarTalkingTileNameTemplate
        return appUILocalization.text(
            template,
            replacements: ["{number}": String(tile)]
        )
    }
}
