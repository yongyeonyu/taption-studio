import Foundation
import TaptionSubtitlePolicy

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
    /// The Help panel's bottom-left corner (owner 2026-11-06): version and build only.
    static var buildLabel: String {
        "\(AppVersion.bundleReleaseTag) (\(AppVersion.bundleBuildNumber))"
    }

    static var versionLabel: String {
        // Owner (07-18): the help version row shows the build number too, so
        // a device screenshot alone identifies the exact install.
        "\(AppVersion.bundleReleaseTag) (\(AppVersion.bundleBuildNumber)) · \(SubtitleLearningPolicyLibrary.helpVersionLabel)"
    }

    // Help copy lives in Language/screens/help.json. Only the two reviewed legal
    // documents open from Help; this list is the fail-safe for them when the
    // generated catalog resource is unavailable.
    private static let fallbackTopics: [HelpTopic] = [
        topic(
            id: "help-privacy-policy",
            title: "Privacy Policy",
            summary: "How FINALiER handles local project data, Apple services, optional model downloads, diagnostics, and support.",
            slides: [
                (
                    imageName: nil,
                    description: "Effective date and controller\nEffective date: the date this version is first released publicly on the App Store. Controller / seller: BOKKIYAW. Privacy contact: support@bokkiyaw.com. FINALiER is offered worldwide through the App Store. No separate public-facing business address is provided; privacy and rights requests are accepted by email. This policy covers FINALiER only."
                ),
                (
                    imageName: nil,
                    description: "Scope and local-first summary\nFINALiER is a local-first subtitle editor for iPad. This policy applies only to the FINALiER app. The app can open media and subtitle files, edit them, and save project data locally. The current app does not create a FINALiER account or sign-in profile."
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
                    description: "Apple services and network recipients\nPhotos or Files actions may retrieve an item from an Apple-managed location, including an iCloud-hosted asset, when you select it. Explicit exports or shares send the selected file or package to the app or recipient you choose. FINALiER does not control copies retained by Apple or that recipient."
                ),
                (
                    imageName: nil,
                    description: "Permissions\nPhoto Library, Speech Recognition, and Microphone access are requested only when the related feature is used. Denying a permission leaves unrelated local editing available, subject to the feature's requirements."
                ),
                (
                    imageName: nil,
                    description: "Purchases, advertising and analytics\nFINALiER is free as a launch promotion. This release has no in-app purchase, subscription, advertising, ad SDK, or ATT/ad-consent flow."
                ),
                (
                    imageName: nil,
                    description: "Diagnostics and support\nDiagnostics remain on the device by default. If you consent to send a problem report, the app sends a sanitized text report of up to 1 MB from the previous 24 hours over an encrypted connection to PostHog, the service FINALiER uses to receive reports, under a random report ID that is not linked to you; PostHog may record the connection's IP address. If you choose Share File instead, the app creates a gzip file, deletes it after the share sheet closes and removes abandoned app-owned copies after 24 hours; the apps you share with and the recipient may retain copies under their policies. Privacy contact and deletion requests, with the report ID: support@bokkiyaw.com."
                ),
                (
                    imageName: nil,
                    description: "Retention, deletion and rights\nLocal project and model data remain until you delete them or clear the related app data. Learned voice and speaker profiles can be deleted from Settings. Deleting a local copy does not delete Apple, mail-provider, or recipient copies. Depending on where you live, applicable law may provide rights to access, correct, delete, or restrict developer-held personal information and to complain to a data-protection authority. Send requests to support@bokkiyaw.com."
                ),
                (
                    imageName: nil,
                    description: "Changes and contact\nMaterial policy changes will be published before they take effect, with the effective date updated in this notice. Contact support@bokkiyaw.com with privacy questions, rights requests, or complaints."
                )
            ]
        ),
        topic(
            id: "help-open-source-licenses",
            title: "Open Source Notices",
            summary: "Read the complete third-party license, attribution, patent, and model notices bundled with FINALiER.",
            slides: [
                (
                    imageName: nil,
                    description: "Original notice browser\nChoose a bundled component to read every notice file included for that component. Only release-reviewed, commercially compatible components with all required files are shown. Release components: dav1d 1.5.2; libwebm 1.0.0.32; libvpx 1.15.2; Opus 1.5.2; Argmax OSS 1.0.0; FluidAudio 0.15.5. Apple frameworks, FINALiER code, test-only dependencies, and separate external encoder EH9K4M2Q7V are not listed here."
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
