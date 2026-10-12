import Foundation
import TaptionSubtitlePolicy
import TaptionBottomMenuKit

enum HelpGuideSection: String, CaseIterable {
    case mainMenu, touchWidget, specialButtons, canvasBars

    var titleKey: String { "help.guide.section.\(rawValue)" }

    /// `automaticTranslations` carries the on-device translation cache for
    /// `help.guide.item.<slideID>` titles. Without it this helper builds a bare
    /// `AppUILocalization(language:)`, so every slide title fell back to the
    /// English source even after the topic bodies were translated.
    func topics(
        from topics: [HelpTopic],
        language: HelpLanguage,
        automaticTranslations: [String: String] = [:],
        showsVoiceMenu: Bool = true
    ) -> [HelpTopic] {
        let localization = AppUILocalization(
            language: language,
            automaticTranslations: automaticTranslations
        )
        func slides(_ topicID: String, matching predicate: (HelpSlide) -> Bool = { _ in true }) -> [HelpTopic] {
            let topic = topics.first(where: { $0.id == topicID })
            let sourceSlides = topic?.slides ?? Self.fallbackSlides(topicID, localization: localization)
            return sourceSlides.filter(predicate).map { slide in
                HelpTopic(id: slide.id,
                    title: localization.text(key: "help.guide.item.\(slide.id)", source: topic?.title ?? AppUIStrings.helpScreenTitle),
                    summary: "", slides: [slide])
            }
        }
        switch self {
        case .mainMenu:
            let menu = slides("help-main-menu")
            let order = PadBottomMenuCatalog.visibleItemIDs(showsVoiceMenu: showsVoiceMenu)
                .map { "help-main-menu-\($0.rawValue)" }
            return order.compactMap { id in menu.first { $0.id == id } }
                + topics.filter {
                    !["help-main-menu", "help-touch-widget", "help-timeline-segments"].contains($0.id)
                }
        case .touchWidget:
            return slides("help-touch-widget") { !Self.specialSlideIDs.contains($0.id) }
        case .specialButtons:
            return slides("help-touch-widget") { Self.specialSlideIDs.contains($0.id) }
                + slides("help-clip-cut-editing") { $0.id == "help-clip-cut-editing-slide-1" }
        case .canvasBars:
            return slides("help-timeline-segments")
        }
    }

    private static let specialSlideIDs: Set<String> = Set(
        ([8, 9] + Array(17...34)).map { "help-touch-widget-slide-\($0)" }
    )

    // Localizable.strings is generated independently of the Help metadata.
    // Keep navigation usable if LanguageCatalog cannot be decoded, without
    // maintaining a second authored copy of descriptions in Swift.
    private static func fallbackSlides(_ topicID: String, localization: AppUILocalization) -> [HelpSlide] {
        let keys: [(String, String)]
        switch topicID {
        case "help-main-menu":
            keys = PadBottomMenuCatalog.visibleItemIDs(showsVoiceMenu: true).map {
                ("help-main-menu-\($0.rawValue)", "help-main-menu.\($0.rawValue)")
            }
        case "help-touch-widget":
            keys = (1...34).map { ("help-touch-widget-slide-\($0)", "helpTouchWidgetSlide\($0)") }
        case "help-timeline-segments":
            keys = (1...8).map { ("help-timeline-segments-slide-\($0)", "helpTimelineSegmentsSlide\($0)") }
        case "help-clip-cut-editing":
            keys = [("help-clip-cut-editing-slide-1", "help-clip-cut-editing-slide-1.description")]
        default:
            return []
        }
        return keys.map { id, key in
            HelpSlide(id: id, imageName: nil, description: localization.text(
                key: key, source: AppUIStrings.helpVersionUnavailableTitle))
        }
    }
}

struct HelpSlide: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let imageName: String?
    let description: String
    /// Fine-grained sub-category inside the topic, authored as a stable key in
    /// `Language/screens/help*.json`. The reader sees the localized
    /// `help.group.<key>` label, not this raw key. `nil` = ungrouped.
    ///
    /// 2026-09-17: Help used to present one flat list per topic, so a 34-slide
    /// topic was an undifferentiated wall. Groups let the same copy be read as
    /// small labelled sections. Optional so every pre-existing call site and
    /// every already-cached translation payload keeps decoding unchanged.
    let group: String?
    /// Recorded example clip for a tutorial step (no extension).
    /// `nil` for every reference slide and for steps with no clip yet.
    let clipName: String?

    init(
        id: String,
        imageName: String?,
        description: String,
        group: String? = nil,
        clipName: String? = nil
    ) {
        self.id = id
        self.imageName = imageName
        self.description = description
        self.group = group
        self.clipName = clipName
    }
}

struct HelpGestureAnimationSpec: Equatable, Sendable {
    enum Action: String, CaseIterable, Hashable, Sendable {
        case horizontalScrub
        case preciseScrub
        case shuttle
        case twoFingerGesture
        case multiFingerTap
        case splitSubtitle
        case keyboardPreservingScrub
        case playbackMenu
        case specialButtons
        case zoomControls
        case subtitleSliceDown
        case clipSliceUp
        case undoGesture
        case redoGesture
        case splitConfirm
        case splitCancel
        case playbackSearchMode
        case playbackTargetMode
        case playbackMenuMove
        case specialStepFrames
        case specialPlayPause
        case specialLoopPlayback
        case specialAlignTiming
        case specialCutSubtitle
        case specialCutClip
        case specialEraseSelection
        case specialLassoSelection
        case specialSpellCorrection
        case specialTranslateEnglish
        case specialEditMode
        case specialSaveProject
        case specialMicrophone
        case specialUndo
        case specialRedo
    }

    let slideID: String
    let action: Action
    let durationSeconds: TimeInterval
}

struct HelpGestureAnimationFrame: Equatable, Sendable {
    let index: Int
    let count: Int
    let progress: Double
    let isTerminal: Bool
}

enum HelpRecordedEditorPlaybackPolicy {
    /// Default frame count for a freshly captured "12-frame real UI" clip
    /// (2026-09-17, Task 3). The actual count is discovered per-bundle at
    /// runtime via `availableFrameCount(in:)`, so a 120-frame legacy recording
    /// and a 12-frame capture both play correctly.
    static let defaultFrameCount = 12
    static let framesPerSecond = 12
    static let maximumFrameCount = 240

    /// Per-slide frame bundle layout inside `HelpNatureBlue[KO].bundle`:
    /// `Slides/<slideID>/frame-000.jpg … frame-0NN.jpg`. The legacy
    /// `help-touch-widget-slide-1` recording lives at the bundle root
    /// (`frame-000.jpg … frame-119.jpg`) for back-compat.
    static func slideFramesDirectory(in bundle: URL, slideID: String) -> URL {
        bundle.appendingPathComponent("Slides", isDirectory: true)
            .appendingPathComponent(slideID, isDirectory: true)
    }

    /// Resolves the bundle that holds captured frames for a slide, or `nil`
    /// when no capture exists yet (the Help screen then falls back to the drawn
    /// `HelpFeatureAnimationView`). English and Korean use separate bundles;
    /// every other language uses the drawn fallback.
    static func bundleURL(
        for slideID: String,
        language: HelpLanguage,
        paletteIdentity: String,
        whiteModeEnabled: Bool
    ) -> URL? {
        // Only English and Korean have captured chrome. Collapsing every other
        // language onto the English bundle made `matches` true for them, so a
        // Japanese reader was shown a clip recorded with English chrome instead
        // of falling back to the drawn animation. Fail closed for the rest.
        let baseName: String
        switch language {
        case .korean: baseName = "HelpNatureBlueKO"
        case .english: baseName = "HelpNatureBlue"
        default: return nil
        }
        guard let bundle = Bundle.main.url(
            forResource: baseName, withExtension: "bundle"
        ) else {
            return nil
        }
        // Theme/palette gating: only the shipping blue palette captures the
        // editor chrome identically to the reader's screen. White-mode and
        // non-blue palettes have no matching capture yet.
        guard paletteIdentity == "blue", !whiteModeEnabled else { return nil }
        // Legacy root-level recording.
        if slideID == "help-touch-widget-slide-1",
           availableFrameCount(in: bundle) >= 1 {
            return bundle
        }
        // Per-slide captured bundle (Task 3).
        let dir = slideFramesDirectory(in: bundle, slideID: slideID)
        if availableFrameCount(in: dir) >= 1 {
            return dir
        }
        return nil
    }

    /// Counts contiguous `frame-NNN.jpg` files starting at 000.
    static func availableFrameCount(in directory: URL) -> Int {
        var count = 0
        while count < maximumFrameCount {
            let url = directory.appendingPathComponent(
                String(format: "frame-%03d.jpg", count)
            )
            guard (try? url.checkResourceIsReachable()) ?? false else { break }
            count += 1
        }
        return count
    }

    static func frame(at elapsed: TimeInterval, frameCount: Int) -> Int {
        guard elapsed.isFinite, elapsed > 0, frameCount > 1 else { return 0 }
        let last = frameCount - 1
        let period = Double(last * 2) / Double(framesPerSecond)
        let tick = Int(floor(elapsed.truncatingRemainder(dividingBy: period) * Double(framesPerSecond)))
        return tick <= last ? tick : last * 2 - tick
    }

    static func clampedFrame(_ frame: Int, frameCount: Int) -> Int {
        min(frameCount - 1, max(0, frame))
    }

    /// True when a real captured UI clip exists for this slide, so the Help
    /// screen should show the 12-frame (or N-frame) replay instead of the
    /// drawn animation. Generic: any slide with a captured bundle qualifies.
    static func matches(slideID: String, language: HelpLanguage?, paletteIdentity: String,
                        whiteModeEnabled: Bool) -> Bool {
        guard let language else { return false }
        return bundleURL(
            for: slideID,
            language: language,
            paletteIdentity: paletteIdentity,
            whiteModeEnabled: whiteModeEnabled
        ) != nil
    }
}

enum HelpGestureAnimationPolicy {
    static let framesPerSecond = 12
    static let frameDuration = 1.0 / Double(framesPerSecond)
    static let minimumDuration: TimeInterval = 1
    static let maximumDuration: TimeInterval = 3

    static let specs: [HelpGestureAnimationSpec] = [
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-1",
            action: .horizontalScrub,
            durationSeconds: 1.25
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-2",
            action: .preciseScrub,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-3",
            action: .shuttle,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-4",
            action: .twoFingerGesture,
            durationSeconds: 2
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-5",
            action: .multiFingerTap,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-6",
            action: .splitSubtitle,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-7",
            action: .keyboardPreservingScrub,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-8",
            action: .playbackMenu,
            durationSeconds: 2
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-9",
            action: .specialButtons,
            durationSeconds: 1.25
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-10",
            action: .zoomControls,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-11",
            action: .subtitleSliceDown,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-12",
            action: .clipSliceUp,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-13",
            action: .undoGesture,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-14",
            action: .redoGesture,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-15",
            action: .splitConfirm,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-16",
            action: .splitCancel,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-17",
            action: .playbackSearchMode,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-18",
            action: .playbackTargetMode,
            durationSeconds: 1.5
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-19",
            action: .playbackMenuMove,
            durationSeconds: 2
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-20",
            action: .specialStepFrames,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-21",
            action: .specialPlayPause,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-22",
            action: .specialLoopPlayback,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-23",
            action: .specialAlignTiming,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-24",
            action: .specialCutSubtitle,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-25",
            action: .specialCutClip,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-26",
            action: .specialEraseSelection,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-27",
            action: .specialLassoSelection,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-28",
            action: .specialSpellCorrection,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-29",
            action: .specialTranslateEnglish,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-30",
            action: .specialEditMode,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-31",
            action: .specialSaveProject,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-32",
            action: .specialMicrophone,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-33",
            action: .specialUndo,
            durationSeconds: 1
        ),
        HelpGestureAnimationSpec(
            slideID: "help-touch-widget-slide-34",
            action: .specialRedo,
            durationSeconds: 1
        )
    ]

    static func spec(for slideID: String) -> HelpGestureAnimationSpec? {
        specs.first { $0.slideID == slideID }
    }

    static func frameCount(for duration: TimeInterval) -> Int {
        let boundedDuration = min(
            max(duration, minimumDuration),
            maximumDuration
        )
        return max(1, Int((boundedDuration * Double(framesPerSecond)).rounded()))
    }

    static func frame(
        at elapsed: TimeInterval,
        duration: TimeInterval,
        loops: Bool,
        isPlaying: Bool,
        completed: Bool
    ) -> HelpGestureAnimationFrame {
        let count = frameCount(for: duration)
        let boundedDuration = min(
            max(duration, minimumDuration),
            maximumDuration
        )

        if loops {
            let positiveElapsed = elapsed.isFinite ? max(0, elapsed) : 0
            let loopElapsed = positiveElapsed.truncatingRemainder(
                dividingBy: boundedDuration
            )
            return makeFrame(
                index: index(for: loopElapsed, duration: boundedDuration, count: count),
                count: count,
                isTerminal: false
            )
        }

        guard isPlaying else {
            return makeFrame(
                index: completed ? count - 1 : 0,
                count: count,
                isTerminal: completed
            )
        }

        let boundedElapsed = min(
            max(elapsed.isFinite ? elapsed : 0, 0),
            boundedDuration
        )
        let isTerminal = boundedElapsed >= boundedDuration
        return makeFrame(
            index: index(for: boundedElapsed, duration: boundedDuration, count: count),
            count: count,
            isTerminal: isTerminal
        )
    }

    private static func index(
        for elapsed: TimeInterval,
        duration: TimeInterval,
        count: Int
    ) -> Int {
        min(
            count - 1,
            max(0, Int((elapsed * Double(framesPerSecond)).rounded()))
        )
    }

    private static func makeFrame(
        index: Int,
        count: Int,
        isTerminal: Bool
    ) -> HelpGestureAnimationFrame {
        HelpGestureAnimationFrame(
            index: index,
            count: count,
            progress: count == 1 ? 1 : Double(index) / Double(count - 1),
            isTerminal: isTerminal
        )
    }
}

struct HelpTopic: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let title: String
    let summary: String
    let slides: [HelpSlide]

    init(id: String, title: String, summary: String, slides: [HelpSlide]) {
        self.id = id
        self.title = title
        self.summary = summary
        self.slides = slides
    }
}

enum HelpVersionScope: String, CaseIterable, Equatable, Sendable {
    case shipping
    case buildTest = "build_test"
}

struct HelpVersionEntry: Identifiable, Equatable, Sendable {
    let id: String
    let titleKey: String?
    let fallbackTitle: String
    let value: String?
    let sourceOwner: String?
    let scope: HelpVersionScope

    init(
        id: String,
        titleKey: String?,
        fallbackTitle: String,
        value: String?,
        sourceOwner: String? = nil,
        scope: HelpVersionScope = .shipping
    ) {
        self.id = id
        self.titleKey = titleKey
        self.fallbackTitle = fallbackTitle
        self.value = value
        self.sourceOwner = sourceOwner
        self.scope = scope
    }
}

struct HelpVersionGroup: Identifiable, Equatable, Sendable {
    enum Kind: String, CaseIterable, Equatable, Sendable {
        case appInformation = "app_information"
        case packages
        case libraries
        case buildTest = "build_test"
    }

    let kind: Kind
    let entries: [HelpVersionEntry]

    var id: Kind { kind }
}

enum HelpVersionCatalog {
    private static let dependencyResourceName = "DependencyVersions"
    private static let dependencyResourceExtension = "json"

    static var groups: [HelpVersionGroup] {
        let koreanPolicy = try? LanguageSubtitlePolicyLibrary.resolve(languageTag: "ko-KR")
        let policyVersion = SubtitleLearningPolicyLibrary.libraryVersion
        let dependencies = dependencyGroups
        let packageEntries = dependencies.first(where: { $0.kind == .packages })?.entries ?? []
        let libraryEntries = dependencies.first(where: { $0.kind == .libraries })?.entries ?? []
        let buildTestEntries = dependencies.first(where: { $0.kind == .buildTest })?.entries ?? []

        return [
            HelpVersionGroup(
                kind: .appInformation,
                entries: [
                    entry("app", AppUIStrings.helpVersionAppKey, AppUIStrings.helpVersionAppTitle, AppVersion.bundleReleaseTag),
                    entry("build", AppUIStrings.helpVersionBuildKey, AppUIStrings.helpVersionBuildTitle, AppVersion.bundleBuildNumber),
                    entry("commit", AppUIStrings.helpVersionCommitKey, AppUIStrings.helpVersionCommitTitle, BuildInfo.commitSHA),
                    entry("date", AppUIStrings.helpVersionDateKey, AppUIStrings.helpVersionDateTitle, BuildInfo.sourceDate)
                ]
            ),
            HelpVersionGroup(kind: .packages, entries: packageEntries),
            HelpVersionGroup(
                kind: .libraries,
                entries: libraryEntries + [
                    entry(
                        "lora",
                        AppUIStrings.helpVersionLoRAPolicyKey,
                        AppUIStrings.helpVersionLoRAPolicyTitle,
                        policyValue(profileID: koreanPolicy?.loraPolicyID, policyVersion: policyVersion)
                    ),
                    entry(
                        "dl",
                        AppUIStrings.helpVersionDLPolicyKey,
                        AppUIStrings.helpVersionDLPolicyTitle,
                        policyValue(profileID: koreanPolicy?.dlPolicyID, policyVersion: policyVersion)
                    )
                ]
            ),
            HelpVersionGroup(kind: .buildTest, entries: buildTestEntries)
        ]
    }

    static var dependencyGroups: [HelpVersionGroup] {
        let data = Bundle.main.url(
            forResource: dependencyResourceName,
            withExtension: dependencyResourceExtension
        ).flatMap { try? Data(contentsOf: $0) }
        return dependencyGroups(from: data)
    }

    static func dependencyGroups(from data: Data?) -> [HelpVersionGroup] {
        guard let data,
              let entries = try? decodeDependencyEntries(from: data) else {
            return unavailableDependencyGroups
        }
        return [
            HelpVersionGroup(
                kind: .packages,
                entries: entries.filter {
                    $0.kind == .package && $0.entry.scope == .shipping
                }.map(\.entry)
            ),
            HelpVersionGroup(
                kind: .libraries,
                entries: entries.filter {
                    $0.kind == .library && $0.entry.scope == .shipping
                }.map(\.entry)
            ),
            HelpVersionGroup(
                kind: .buildTest,
                entries: entries.filter { $0.entry.scope == .buildTest }.map(\.entry)
            )
        ]
    }

    private static func decodeDependencyEntries(from data: Data) throws -> [DecodedDependencyEntry] {
        let manifest = try JSONDecoder().decode(DependencyManifest.self, from: data)
        guard manifest.schemaVersion == 3 else {
            throw DependencyInventoryError.unsupportedSchema
        }
        var identifiers = Set<String>()
        return try manifest.entries.map { dependency in
            guard normalizedValue(dependency.id) != nil,
                  identifiers.insert(dependency.id).inserted,
                  normalizedValue(dependency.name) != nil,
                  normalizedValue(dependency.version) != nil,
                  normalizedValue(dependency.sourceOwner) != nil else {
                throw DependencyInventoryError.invalidEntry
            }
            let scope = HelpVersionScope(rawValue: dependency.scope.rawValue) ?? .shipping
            return DecodedDependencyEntry(
                kind: dependency.kind,
                entry: HelpVersionEntry(
                    id: "dependency-\(dependency.id)",
                    titleKey: nil,
                    fallbackTitle: dependency.name,
                    value: dependency.version,
                    sourceOwner: dependency.sourceOwner,
                    scope: scope
                )
            )
        }
    }

    private static var unavailableDependencyGroups: [HelpVersionGroup] {
        [.packages, .libraries, .buildTest].map { kind in
            HelpVersionGroup(
                kind: kind,
                entries: [
                    HelpVersionEntry(
                        id: "dependency-catalog-unavailable-\(kind.rawValue)",
                        titleKey: AppUIStrings.helpVersionDependencyCatalogKey,
                        fallbackTitle: AppUIStrings.helpVersionDependencyCatalogTitle,
                        value: nil
                    )
                ]
            )
        }
    }

    private static func entry(
        _ id: String,
        _ titleKey: String?,
        _ fallbackTitle: String,
        _ value: String?
    ) -> HelpVersionEntry {
        HelpVersionEntry(
            id: id,
            titleKey: titleKey,
            fallbackTitle: fallbackTitle,
            value: normalizedValue(value)
        )
    }

    private static func normalizedValue(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != "unavailable" else { return nil }
        return trimmed
    }

    private static func policyValue(profileID: String?, policyVersion: String) -> String? {
        guard let profileID = normalizedValue(profileID),
              let policyVersion = normalizedValue(policyVersion) else { return nil }
        return "\(profileID) · \(policyVersion)"
    }

    private struct DecodedDependencyEntry {
        let kind: DependencyKind
        let entry: HelpVersionEntry
    }

    private enum DependencyKind: String, Decodable {
        case library
        case package
    }

    private enum DependencyScope: String, Decodable {
        case shipping
        case buildTest = "build_test"
    }

    private struct DependencyEntry: Decodable {
        let id: String
        let name: String
        let version: String
        let kind: DependencyKind
        let sourceOwner: String
        let scope: DependencyScope
    }

    private struct DependencyManifest: Decodable {
        let schemaVersion: Int
        let entries: [DependencyEntry]
    }

    private enum DependencyInventoryError: Error {
        case unsupportedSchema
        case invalidEntry
    }
}

enum HelpContent {
    static var versionLabel: String {
        // Owner (07-18): the help version row shows the build number too, so
        // a device screenshot alone identifies the exact install.
        "\(AppVersion.bundleReleaseTag) (\(AppVersion.bundleBuildNumber)) · \(SubtitleLearningPolicyLibrary.helpVersionLabel)"
    }

    // Edit guide:
    // 1. Each topic is one consolidated category that groups several related
    //    features so the topic list stays short and compact ("작게 표시").
    // 2. Each slide is one step/sub-point matched with one description.
    // 3. Add more sub-points by appending another `(imageName:, description:)` tuple.
    // 4. Every feature-topic slide carries a stable `imageName` (lowercase_snake,
    //    topic-prefixed) so Dex can drop a captured screenshot in without touching
    //    this file. The screenshot is language-independent: the same `imageName`
    //    illustrates the slide in every language. See
    //    HELP_SCREENSHOT_CAPTURE_SPEC.md for the exact screen/state each name maps
    //    to. Use `imageName: nil` only for purely textual/legal slides (Privacy,
    //    Open Source) that no screenshot illustrates.
    // 5. The renderer only shows the image when the asset actually exists
    //    (`UIImage(named:)` guard in HelpScreenView), so an assigned name whose PNG
    //    is not in Assets.xcassets yet renders nothing — the Help looks unchanged
    //    until Dex adds the imageset.
    // 6. User-editable copy now lives in Language/screens/help.json. This Swift
    //    list is retained only as a fail-safe if the generated bundle resource
    //    is unavailable.

    private static let fallbackTopics: [HelpTopic] = [
        topic(
            id: "help-getting-started",
            title: "1. 시작하기: 열고 재생하기",
            summary: "영상과 자막을 불러오고, 재생하며 화면을 확인하는 기본 단계입니다.",
            slides: [
                (
                    imageName: "help_getting_started_open_file",
                    description: "파일(File)은 Files 앱에서 영상과 자막을 엽니다. 영상과 자막이 같은 폴더에 있고 파일명이 같으면 자동으로 함께 열립니다."
                ),
                (
                    imageName: "help_getting_started_open_sources",
                    description: "영상은 앨범(Video)에서 사진 보관함의 동영상으로도 불러올 수 있고, 저장해 둔 작업은 프로젝트(Project)에서 다시 엽니다. 자막만 따로 선택해 여는 것도 가능합니다."
                ),
                (
                    imageName: "help_getting_started_waveform_loaded",
                    description: "영상을 불러오면 파형이 자동으로 그려집니다. 오디오가 없는 영상은 룰러와 자막 세그먼트만으로 편집할 수 있습니다. 기기 상태가 바뀌면 원본과 내보내기 품질은 유지하면서 편집 화면의 세부 표현만 자동 조절합니다."
                ),
                (
                    imageName: "help_getting_started_video_playback",
                    description: "영상 화면을 탭하면 재생과 일시정지가 전환됩니다. iPad는 오른쪽 가장자리에 음량 막대가 늘 있고, iPhone은 오른쪽 아래 모서리의 스피커 버튼으로 같은 막대를 열고 닫습니다."
                ),
                (
                    imageName: "help_getting_started_resize_handle",
                    description: "비디오 화면 왼쪽 아래의 니은 자 모양 핸들을 드래그하면 재생 영역 크기를 조절할 수 있습니다."
                ),
                (
                    imageName: "help_getting_started_media_info",
                    description: "오른쪽 위의 파일명이나 포맷 텍스트를 누르면 해상도와 규격 같은 상세 미디어 정보를 볼 수 있습니다."
                )
            ]
        ),
        topic(
            id: "help-timeline-navigation",
            title: "2. 타임라인 이동과 확대",
            summary: "전체 구조를 한눈에 보고, 확대·축소하며 원하는 위치로 빠르게 이동합니다.",
            slides: [
                (
                    imageName: "help_timeline_global_canvas",
                    description: "화면 맨 위 글로벌 캔버스는 자막이 없는 구간을 보라색, 있는 구간을 파란색으로 표시해 전체 구조를 보여줍니다. 원하는 구간을 문지르거나 탭하면 그 위치로 즉시 이동합니다."
                ),
                (
                    imageName: "help_timeline_zoom_buttons",
                    description: "줌 패널의 플러스·마이너스 버튼으로 파형 배율을 세밀하게 확대하거나 축소합니다."
                ),
                (
                    imageName: "help_timeline_fit_presets",
                    description: "줌 줄의 초 버튼(기본 8s, 설정에서 변경)은 화면 너비를 그 길이에 맞추고, % 버튼은 전체 보기로 되돌립니다. 자막 편집은 초 버튼 배율부터 최대 확대까지 가능하며, 그보다 축소된 구간과 전체 보기는 재생·탐색용 보기 전용입니다."
                ),
                (
                    imageName: "help_timeline_touch_zoom",
                    description: "터치 위젯 위에서 두 손가락을 오므리거나 벌리면 파형이 확대·축소됩니다. 한 손가락으로 가로로 문지르면 플레이헤드가 움직이고 타임라인이 따라서 스크롤됩니다."
                ),
                (
                    imageName: "help_timeline_frame_scrub",
                    description: "터치 위젯을 약 0.2초 길게 누른 뒤 끌면 플레이헤드가 보라색, 빨콩이 사각형으로 바뀌며 정밀 탐색이 켜집니다. 배율과 상관없이 일정 거리마다 한 프레임씩 이동하고 프레임마다 진동하며, 그 거리는 설정의 정밀 탐색 배속으로 조절합니다."
                ),
                (
                    imageName: "help_timeline_nav_loop_buttons",
                    description: "트랙패드 옆의 이전·다음 버튼으로 앞뒤 자막으로 이동하고, 루프 버튼으로 선택한 자막 구간만 반복 재생해 확인합니다."
                )
            ]
        ),
        topic(
            id: "help-subtitle-editing",
            title: "3. 자막 편집과 단축키",
            summary: "자막을 선택해 텍스트·시간·길이를 고치고, 플레이헤드와 단축키로 편집 속도를 높입니다.",
            slides: [
                (
                    imageName: "help_subtitle_state_colors",
                    description: "선택된 자막은 파란색, 시간이 수정된 자막은 빨간색, 텍스트가 바뀐 자막은 노란색으로 표시됩니다."
                ),
                (
                    imageName: "help_subtitle_edit_buttons",
                    description: "타임스탬프를 탭하면 시작·종료 시각을, 텍스트를 두 번 탭하면 내용을 편집합니다. 행 끝의 x는 선택한 자막을 삭제하고, 무음 행에는 경고 아이콘 자리에 빨간 +가 있어 그 빈 구간을 새 자막으로 바꿉니다."
                ),
                (
                    imageName: "help_subtitle_resize_handles",
                    description: "세그먼트 좌우의 화살표 핸들을 드래그해 자막 길이를 바꾸고, 핸들을 길게 눌러 네온 노란색이 되면 길이는 유지한 채 위치만 옮깁니다."
                ),
                (
                    imageName: "help_subtitle_diamond_handle",
                    description: "자막 사이의 마름모 핸들을 드래그하면 앞뒤 경계선만 밀어서 조절하고, 조절 핸들을 옆 자막 위로 끌면 병합·덮어쓰기 팝업이 나타납니다."
                ),
                (
                    imageName: "help_subtitle_playhead_split",
                    description: "초록색 콩은 플레이헤드 가운데에서 시작합니다. 빨콩을 아래로 내려 50% 지점에 닿으면 분할에 고정되고, 그 자리에서 0.5초 유지하면 삭제로 바뀝니다. 가운데로 되돌릴 때도 0.5초를 기다려야 반대 방향을 시작할 수 있습니다. 터치 위젯에서 두 손가락을 아래로 내려도 같은 50% 지점에 고정되며, 여기서는 시간이 아니라 한 번 더 확실하게 미는 동작으로 삭제가 됩니다. 가운데에서 손을 떼면 아무 동작도 하지 않습니다."
                ),
                (
                    imageName: "help_subtitle_floating_keyboard",
                    description: "플로팅 키보드 중앙의 이동 버튼을 길게 눌러 하얗게 활성화하면 키보드를 원하는 위치로 옮길 수 있습니다."
                ),
                (
                    imageName: "help_subtitle_keyboard_shortcuts",
                    description: "⌨️ 키보드 단축키: 스페이스바는 재생·정지, F2는 플레이헤드의 자막 편집 시작입니다. 텍스트 편집 중 Enter는 현재 텍스트를 저장하고 편집을 종료하며, Shift+Enter는 줄바꿈을 넣고, ESC는 열린 팝업이나 클립 선택만 취소합니다. 연필을 다시 누르거나 소프트키보드 숨김 버튼을 눌러도 편집을 종료할 수 있습니다. 좌우 방향키는 한 프레임 이동하며 길게 누르면 가속되고, Shift+좌우는 이전/다음 자막 덮어쓰기 팝업을 엽니다. Tab은 3초 안의 자막 경계를 현재 플레이헤드에 정렬하고, 텍스트 편집 중 위·아래는 이전·다음 자막 행으로 이동합니다."
                ),
                (
                    imageName: "help_subtitle_undo_redo",
                    description: "⌨️ 편집 단축키: 텍스트 커서가 활성화된 동안 Delete는 글자만 지우고, 자막 세그먼트가 선택된 상태의 Delete는 해당 자막을 한 번의 실행 취소 단위로 삭제합니다. Shift만 누르면 자막 슬라이스가 열리고, 분할 창에서는 좌우 방향키로 다이아몬드 헤드를 움직인 뒤 Enter로 적용합니다. Shift+좌/우로 이전·다음 자막 덮어쓰기 팝업을 엽니다. 팝업에서는 방향키로 메뉴를 고르고 Enter로 적용하며 ESC로 취소합니다. Control/Command+좌우는 시작 경계, Option/Alt+좌우는 끝 경계를 조절합니다. Command+Z는 실행 취소, Shift+Command+Z 또는 Command+Y는 다시 실행이며, M은 플레이헤드 마커 추가, [·]는 이전·다음 마커 이동입니다. 터치 위젯의 두 손가락·세 손가락 탭도 그대로 사용할 수 있고 외부 키보드 모드에서는 터치 더블 탭이 소프트 키보드를 열지 않습니다."
                )
            ]
        ),
        topic(
            id: "help-clip-cut-editing",
            title: "4. 클립과 컷 편집",
            summary: "타임라인 클립을 나누고 옮기고 합치며, 룰러의 컷 경계를 정밀하게 편집합니다.",
            slides: [
                (
                    imageName: "help_clip_select_box",
                    description: "타임라인의 클립을 탭하면 길이 조절 화살표가 세로 가운데에 표시됩니다. 클립/자막 선택과 무관하게 선택 테두리나 별도 파형 색은 붙지 않고, 플레이헤드가 놓인 클립의 파형만 테마의 파란색으로 표시됩니다. << >> 버튼은 가장 가까운 자막 시작·끝 또는 클립 경계로 이동합니다."
                ),
                (
                    imageName: "help_clip_split_merge",
                    description: "클립 영역에서 두 손가락을 위로 올려 50% 지점에 닿으면 클립 분할에 고정되고, 여기서 한 번 더 확실하게 밀면 컷 경계가 지워지며 클립이 합쳐집니다. 빨콩을 위로 올리면 같은 지점에 고정되고, 이때는 0.5초 유지로 합치기가 됩니다. 가운데에서 손을 떼면 아무 동작도 하지 않습니다. 선택한 클립을 좌우로 드래그하면 순서를 옮길 수 있습니다."
                ),
                (
                    imageName: "help_clip_delete_and_cut_analysis",
                    description: "영상 화면 오른쪽 위의 x는 클립이 여러 개일 때 확인을 거쳐 현재 클립을 삭제하고, 클립이 하나뿐이면 영상을 닫습니다. 자동 자막 메뉴의 컷 분석을 실행하면 찾아낸 컷 경계에서 클립이 자동으로 나뉩니다."
                ),
                (
                    imageName: "help_clip_ruler_cut_pins",
                    description: "사용자 마커는 빨간색에 노란색 테두리로 표시됩니다. 룰러의 빈 곳을 탭하거나 외부 키보드에서 M을 누르면 마커가 생기고 바로 메모를 입력할 수 있습니다. 마커를 탭하면 메모를 편집하고, 길게 누르면 삭제합니다. 메모에는 챕터 제목도 함께 넣을 수 있고, 챕터 목록 왼쪽 아래의 여기에 챕터 추가 버튼은 플레이헤드 위치에 마커를 만듭니다. 컷 분석은 마커 핀을 만들지 않습니다."
                ),
                (
                    imageName: "help_clip_magnetic_snap",
                    description: "컷 경계는 자석 스냅 대상이라 플레이헤드 스크럽과 자막 경계 드래그가 자동으로 달라붙습니다. 기존 컷이 있으면 자막을 불러오는 즉시 정렬되고, 컷분석 중에는 확정되는 경계마다 자막이 다시 정렬되어 화면에 표시됩니다."
                )
            ]
        ),
        topic(
            id: "help-speech-analysis",
            title: "5. 음성 인식과 자동 자막 분석",
            summary: "음성을 자막으로 바꾸고, 말 구간과 장면 전환을 분석해 편집을 돕습니다.",
            slides: [
                (
                    imageName: "help_speech_stt_start",
                    description: "자동 자막(STT)에서 인식 모델을 선택해 내려받고 시작을 누르면 음성이 자막으로 변환됩니다. 인식이 끝나기 전에도 완성된 문장부터 바로 편집할 수 있습니다."
                ),
                (
                    imageName: "help_speech_recognition_progress",
                    description: "인식이 진행되는 동안 메뉴 버튼이 파란색으로 바뀌고 진행률이 표시됩니다. 완료 후 문장을 다듬어 저장합니다."
                ),
                (
                    imageName: "help_speech_model_storage",
                    description: "설정 › 시스템의 음성인식 모델 저장 공간에서 내려받은 모델의 사용량을 확인하고, 쓰지 않는 모델을 삭제해 공간을 확보할 수 있습니다."
                ),
                (
                    imageName: "help_speech_video_analysis_tabs",
                    description: "자동 자막 메뉴에는 자동 자막, VAD, 컷분석, 화자 인식 네 탭이 있습니다. VAD는 말이 있는 구간을 파형 위에 표시하고, 컷분석은 장면 전환 경계를 찾습니다. 화자 인식은 기기 안에서 자막 구간의 목소리를 최대 4명으로 구분해 화자만 표시하며, 자막의 시간·텍스트·줄 수는 바꾸지 않습니다. 이미 두 줄 대사로 작성된 자막에는 줄마다 화자를 배정합니다. 아래쪽 시작 버튼은 네 기능을 한 번에 실행하고, 각 탭의 시작 버튼은 그 기능만 실행합니다."
                ),
                (
                    imageName: "help_speech_cut_precision",
                    description: "컷 분석 정밀도는 −3부터 +3까지 7단계이며 기본값은 0입니다. 음수는 VAD 경계 주변, 0은 발화 가운데 주변도 검사하고, 양수는 모든 프레임을 검사합니다. VAD 결과가 없으면 영상 전체를 검사합니다. 컷 분석과 자동 자막은 GPU 권한 없이도 동작하는 백그라운드 호환 처리로 계속되며, 앱을 강제 종료하면 중단됩니다."
                ),
                (
                    imageName: "help_speech_vad_options",
                    description: "VAD의 노이즈 필터에서 WebRTC APM 노이즈 감소를 0으로 설정하면 꺼지고 1~10이면 켜집니다. Taption Clear Voice는 자체 스위치와 레벨을 유지하며, 둘 다 켜면 WebRTC APM 다음에 적용됩니다. 음성 필터 적용은 선택만 저장하고 실제 처리는 VAD 시작 또는 모두 시작을 누를 때 시작됩니다. 필터 오디오는 인식과 내보내기에 사용할 파생본으로 따로 저장되며 원본은 그대로 유지됩니다."
                )
            ]
        ),
        topic(
            id: "help-style-export",
            title: "6. 스타일과 내보내기",
            summary: "자막과 화자 아바타를 꾸민 뒤 결과물을 내보냅니다. 파일 앱의 Taption Studio › Avatars에서 Templates·BuiltIn 시트를 확인하고, Talking과 Expression에 같은 파일명의 1800 × 1800 PNG를 넣어 아바타를 자동 등록할 수 있습니다.",
            slides: [
                (
                    imageName: "help_style_text_tab",
                    description: "자막(Caption) 패널의 텍스트 탭에서 글꼴과 크기를 고르고 정렬·줄 간격·굵기·색상을 조정합니다."
                ),
                (
                    imageName: "help_style_background_effect_tabs",
                    description: "배경 탭에서 배경 박스의 표시 여부와 색상·투명도를 설정하고, 텍스트 탭 안의 테두리와 그림자에서 효과를 설정합니다."
                ),
                (
                    imageName: "help_style_save_srt",
                    description: "저장(Save) 메뉴로 표준 자막 파일(SRT)을 저장하거나 공유합니다. 설정에서 일반 텍스트 또는 화자 색상 형식을 선택할 수 있습니다."
                ),
                (
                    imageName: "help_style_export_video",
                    description: "현재 자막 스타일을 저장·적용한 뒤 하단 저장 버튼과 한 쌍인 내보내기 버튼에서 투명 MOV인 자막영상 출력, 자막을 입힌 전체 영상 출력(인코딩), 또는 컷 지점만 다시 인코딩하는 스피드 컷 출력(무손실)을 선택합니다. 하드웨어 인코딩을 사용할 수 없으면 파일을 만들지 않고 중단됩니다."
                ),
                (
                    imageName: "help_style_export_fcpxml",
                    description: "FCPXML 메뉴에서 iPad용·Mac용과 영상 제외 모드를 골라 Final Cut 호환 프로젝트를 만들면 다른 편집 앱에서 작업을 이어갈 수 있습니다."
                )
            ]
        ),
        topic(
            id: "help-privacy-policy",
            title: "Privacy Policy",
            summary: "How Taption Studio handles local project data, Apple services, optional model downloads, diagnostics, and support.",
            slides: [
                (
                    imageName: nil,
                    description: "Effective date and controller\nEffective date: the date this version is first released publicly on the App Store. Controller / seller: Yongyeon Yu. Privacy contact: builday365@gmail.com. Taption Studio is offered worldwide through the App Store. No separate public-facing business address is provided; privacy and rights requests are accepted by email. This policy covers Taption Studio only."
                ),
                (
                    imageName: nil,
                    description: "Scope and local-first summary\nTaption Studio is a local-first subtitle editor for iPad and iPhone. This policy applies only to the Studio product and app. The app can open media and subtitle files, edit them, and save project data locally. The current app does not create a Taption account or sign-in profile."
                ),
                (
                    imageName: nil,
                    description: "Project, media and derived data\nProject files, imported media, subtitle text, playback state, waveform data, and edit history are stored locally unless you explicitly export or share them. Files copied to another app, service, or recipient are then subject to that destination's policy."
                ),
                (
                    imageName: nil,
                    description: "Speech, VAD, speaker profiles and models\nOn-device STT, VAD, cut analysis, and speaker processing use the selected local engine. Apple Speech recognition may send audio or speech data to Apple's service when you choose that engine; review Apple's terms. Optional model files download only when you choose a model and can be removed from model storage. Learned voice and speaker profiles can be deleted in Settings."
                ),
                (
                    imageName: nil,
                    description: "Apple services and network recipients\nPhotos or Files actions may retrieve an item from an Apple-managed location, including an iCloud-hosted asset, when you select it. Explicit exports or shares send the selected file or package to the app or recipient you choose. Taption does not control copies retained by Apple or that recipient."
                ),
                (
                    imageName: nil,
                    description: "Permissions\nPhoto Library, Speech Recognition, and Microphone access are requested only when the related feature is used. Denying a permission leaves unrelated local editing available, subject to the feature's requirements."
                ),
                (
                    imageName: nil,
                    description: "Purchases, advertising and analytics\nTaption Studio is sold as a paid app. This release has no in-app purchase, subscription, advertising, ad SDK, or ATT/ad-consent flow. The App Store product, entitlement state, and any future premium behavior must match this statement before release."
                ),
                (
                    imageName: nil,
                    description: "Diagnostics and support\nDiagnostics remain on the device by default. If you consent to email a problem report, the app creates a sanitized gzip attachment containing up to 1 MB before compression from the previous 24 hours and addresses it to Taption Support through Apple Mail. The app deletes its temporary attachment after the Mail composer closes and removes abandoned app-owned copies after 24 hours. After sending, the mail provider and recipient may retain copies under their policies. Privacy contact and deletion requests: builday365@gmail.com."
                ),
                (
                    imageName: nil,
                    description: "Retention, deletion and rights\nLocal project and model data remain until you delete them or clear the related app data. Learned voice and speaker profiles can be deleted from Settings. Deleting a local copy does not delete Apple, mail-provider, or recipient copies. Depending on where you live, applicable law may provide rights to access, correct, delete, or restrict developer-held personal information and to complain to a data-protection authority. Send requests to builday365@gmail.com."
                ),
                (
                    imageName: nil,
                    description: "Changes and contact\nMaterial policy changes will be published before they take effect, with the effective date updated in this notice. Contact builday365@gmail.com with privacy questions, rights requests, or complaints."
                )
            ]
        ),
        topic(
            id: "help-open-source-licenses",
            title: "Open Source Notices",
            summary: "Read the complete third-party license, attribution, patent, and model notices bundled with Taption.",
            slides: [
                (
                    imageName: nil,
                    description: "Original notice browser\nChoose a bundled component to read every notice file included for that component. Only release-reviewed, commercially compatible components with all required files are shown. Release components: dav1d 1.5.2; libwebm 1.0.0.32; libvpx 1.15.2; Opus 1.5.2; Argmax OSS 1.0.0; FluidAudio 0.15.5. Apple frameworks, Taption code, test-only dependencies, and separate external encoder EH9K4M2Q7V are not listed here."
                )
            ]
        )
    ]

    static var topics: [HelpTopic] {
        let catalogTopics = AppLanguageCatalog.helpTopics(language: .english)
        return catalogTopics.isEmpty ? fallbackTopics : catalogTopics
    }

    static var topicTitles: [String] {
        topics.map(\.title)
    }

    private static func topic(
        id: String,
        title: String,
        summary: String,
        slides: [(imageName: String?, description: String)]
    ) -> HelpTopic {
        HelpTopic(
            id: id,
            title: title,
            summary: summary,
            slides: slides.enumerated().map { index, slide in
                HelpSlide(
                    id: "\(id)-slide-\(index + 1)",
                    imageName: slide.imageName,
                    description: slide.description
                )
            }
        )
    }
}
