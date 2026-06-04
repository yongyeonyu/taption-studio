import Foundation

enum HelpLanguage: String, CaseIterable, Identifiable, Equatable {
    case english = "en"
    case korean = "ko"
    case japanese = "ja"
    case spanish = "es"
    case french = "fr"
    case german = "de"
    case portuguese = "pt"
    case hindi = "hi"
    case chineseSimplified = "zh-Hans"

    var id: String { rawValue }

    var localeLanguage: Locale.Language {
        Locale.Language(identifier: rawValue)
    }

    var needsTranslation: Bool {
        self != .english
    }

    var shortLabel: String {
        switch self {
        case .english: "EN"
        case .korean: "KO"
        case .japanese: "JA"
        case .spanish: "ES"
        case .french: "FR"
        case .german: "DE"
        case .portuguese: "PT"
        case .hindi: "HI"
        case .chineseSimplified: "ZH"
        }
    }

    var menuTitle: String {
        switch self {
        case .english: "English"
        case .korean: "한국어"
        case .japanese: "日本語"
        case .spanish: "Español"
        case .french: "Français"
        case .german: "Deutsch"
        case .portuguese: "Português"
        case .hindi: "हिन्दी"
        case .chineseSimplified: "中文"
        }
    }

    var helpScreenTitle: String {
        switch self {
        case .english: "Help"
        case .korean: "도움말"
        case .japanese: "ヘルプ"
        case .spanish: "Ayuda"
        case .french: "Aide"
        case .german: "Hilfe"
        case .portuguese: "Ajuda"
        case .hindi: "सहायता"
        case .chineseSimplified: "帮助"
        }
    }

    var helpScreenSubtitle: String {
        switch self {
        case .english: "Feature guide for the mobile subtitle editor."
        case .korean: "모바일 자막 편집기 기능 안내."
        case .japanese: "モバイル字幕エディタの機能ガイド。"
        case .spanish: "Guía de funciones del editor móvil de subtítulos."
        case .french: "Guide des fonctions de l'éditeur mobile de sous-titres."
        case .german: "Funktionsleitfaden für den mobilen Untertitel-Editor."
        case .portuguese: "Guia de recursos do editor móvel de legendas."
        case .hindi: "मोबाइल सबटाइटल एडिटर की सुविधा गाइड."
        case .chineseSimplified: "移动字幕编辑器功能指南。"
        }
    }

    var topicsTitle: String {
        switch self {
        case .english: "Topics"
        case .korean: "주제"
        case .japanese: "トピック"
        case .spanish: "Temas"
        case .french: "Sujets"
        case .german: "Themen"
        case .portuguese: "Tópicos"
        case .hindi: "विषय"
        case .chineseSimplified: "主题"
        }
    }

    var versionTitle: String {
        switch self {
        case .english: "Version"
        case .korean: "버전"
        case .japanese: "バージョン"
        case .spanish: "Versión"
        case .french: "Version"
        case .german: "Version"
        case .portuguese: "Versão"
        case .hindi: "संस्करण"
        case .chineseSimplified: "版本"
        }
    }

    var closeTitle: String {
        switch self {
        case .english: "Done"
        case .korean: "완료"
        case .japanese: "完了"
        case .spanish: "Listo"
        case .french: "Terminé"
        case .german: "Fertig"
        case .portuguese: "Concluído"
        case .hindi: "हो गया"
        case .chineseSimplified: "完成"
        }
    }

    var translatingTitle: String {
        switch self {
        case .english: "Ready"
        case .korean: "번역 중"
        case .japanese: "翻訳中"
        case .spanish: "Traduciendo"
        case .french: "Traduction"
        case .german: "Übersetzen"
        case .portuguese: "Traduzindo"
        case .hindi: "अनुवाद हो रहा है"
        case .chineseSimplified: "正在翻译"
        }
    }

    var translationFallbackTitle: String {
        switch self {
        case .english: "English"
        case .korean: "영어로 표시 중"
        case .japanese: "英語で表示中"
        case .spanish: "Mostrando inglés"
        case .french: "Affichage en anglais"
        case .german: "Anzeige auf Englisch"
        case .portuguese: "Mostrando em inglês"
        case .hindi: "अंग्रेजी में दिखाया जा रहा है"
        case .chineseSimplified: "正在显示英文"
        }
    }

    static func resolved(
        forVoiceInputLocaleIdentifier localeIdentifier: String?,
        deviceLocaleIdentifier: String = Locale.preferredLanguages.first ?? Locale.current.identifier
    ) -> HelpLanguage {
        if let localeIdentifier,
           let explicitLanguage = matchingLocaleIdentifier(localeIdentifier) {
            return explicitLanguage
        }
        return matchingLocaleIdentifier(deviceLocaleIdentifier) ?? .english
    }

    private static func matchingLocaleIdentifier(_ localeIdentifier: String) -> HelpLanguage? {
        let normalized = localeIdentifier
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        guard !normalized.isEmpty else { return nil }

        if normalized.hasPrefix("zh") || normalized.hasPrefix("cmn") {
            return .chineseSimplified
        }

        let primaryLanguage = normalized.split(separator: "-").first.map(String.init) ?? normalized
        return allCases.first { $0.rawValue.lowercased() == primaryLanguage }
    }

    func immediateLocalizedTopics(from topics: [HelpTopic]) -> [HelpTopic] {
        guard needsTranslation else { return topics }

        return topics.map { topic in
            let localizedTitle = localizedTopicTitle(for: topic.id, fallback: topic.title)

            return HelpTopic(
                id: topic.id,
                title: localizedTitle,
                summary: immediateSummary(for: localizedTitle),
                imageName: topic.imageName,
                sections: topic.sections.map { section in
                    HelpSection(
                        id: section.id,
                        title: localizedSectionTitle(for: section.id, fallback: section.title),
                        items: section.items
                    )
                }
            )
        }
    }

    private func localizedTopicTitle(for topicID: String, fallback: String) -> String {
        Self.localizedTopicTitles[self]?[topicID] ?? fallback
    }

    private func localizedSectionTitle(for sectionID: String, fallback: String) -> String {
        let sectionTitles = localizedSectionTitles
        if sectionID.hasSuffix("-how-to") {
            return sectionTitles.howTo
        }
        if sectionID.hasSuffix("-examples") {
            return sectionTitles.examples
        }
        if sectionID.hasSuffix("-notes") {
            return sectionTitles.notes
        }
        return fallback
    }

    private func immediateSummary(for localizedTitle: String) -> String {
        switch self {
        case .english:
            return localizedTitle
        case .korean:
            return "\(localizedTitle)에 대한 핵심 안내입니다. 자세한 항목은 번역되는 동안 영어 원문으로 표시됩니다."
        case .japanese:
            return "\(localizedTitle)の要点です。詳細項目は翻訳中、英語の原文で表示されます。"
        case .spanish:
            return "Guía rápida de \(localizedTitle). Los detalles se muestran en inglés mientras se completa la traducción."
        case .french:
            return "Guide rapide de \(localizedTitle). Les détails restent en anglais pendant la traduction."
        case .german:
            return "Kurzanleitung zu \(localizedTitle). Details bleiben auf Englisch, während die Übersetzung lädt."
        case .portuguese:
            return "Guia rápido de \(localizedTitle). Os detalhes ficam em inglês enquanto a tradução carrega."
        case .hindi:
            return "\(localizedTitle) के लिए त्वरित मार्गदर्शिका. अनुवाद पूरा होने तक विवरण अंग्रेजी में दिखेंगे."
        case .chineseSimplified:
            return "\(localizedTitle)的快速指南。完整翻译载入前，详细内容会先以英文显示。"
        }
    }

    private var localizedSectionTitles: (howTo: String, examples: String, notes: String) {
        switch self {
        case .english:
            return ("How To Use", "Examples", "Notes")
        case .korean:
            return ("사용 방법", "예시", "참고사항")
        case .japanese:
            return ("使い方", "例", "注意点")
        case .spanish:
            return ("Cómo usar", "Ejemplos", "Notas")
        case .french:
            return ("Mode d'emploi", "Exemples", "Notes")
        case .german:
            return ("Bedienung", "Beispiele", "Hinweise")
        case .portuguese:
            return ("Como usar", "Exemplos", "Notas")
        case .hindi:
            return ("कैसे उपयोग करें", "उदाहरण", "टिप्पणियां")
        case .chineseSimplified:
            return ("使用方法", "示例", "备注")
        }
    }

    private static let localizedTopicTitles: [HelpLanguage: [String: String]] = [
        .korean: [
            "help-timing": "1. 기본 타이밍 및 탐색",
            "help-split": "2. 자막 분할",
            "help-merge": "3. 자막 병합",
            "help-voice": "4. 음성 및 대본 입력",
            "help-style": "5. 스타일 및 내보내기"
        ],
        .japanese: [
            "help-timing": "1. 基本タイミングとナビゲーション",
            "help-split": "2. 字幕の分割",
            "help-merge": "3. 字幕の結合",
            "help-voice": "4. 音声と台本入力",
            "help-style": "5. スタイルとエクスポート"
        ],
        .spanish: [
            "help-timing": "1. Tiempo básico y navegación",
            "help-split": "2. Dividir subtítulos",
            "help-merge": "3. Combinar subtítulos",
            "help-voice": "4. Voz y guion",
            "help-style": "5. Estilo y exportación"
        ],
        .french: [
            "help-timing": "1. Temps de base et navigation",
            "help-split": "2. Diviser les sous-titres",
            "help-merge": "3. Fusionner les sous-titres",
            "help-voice": "4. Voix et scénario",
            "help-style": "5. Style et exportation"
        ],
        .german: [
            "help-timing": "1. Basis-Timing & Navigation",
            "help-split": "2. Untertitel teilen",
            "help-merge": "3. Untertitel zusammenführen",
            "help-voice": "4. Sprache & Skript",
            "help-style": "5. Stil & Export"
        ],
        .portuguese: [
            "help-timing": "1. Tempo básico e navegação",
            "help-split": "2. Dividir legendas",
            "help-merge": "3. Mesclar legendas",
            "help-voice": "4. Voz e roteiro",
            "help-style": "5. Estilo e exportação"
        ],
        .hindi: [
            "help-timing": "1. बुनियादी समय और नेविगेशन",
            "help-split": "2. उपशीर्षक विभाजित करें",
            "help-merge": "3. उपशीर्षक मर्ज करें",
            "help-voice": "4. आवाज और स्क्रिप्ट",
            "help-style": "5. शैली और निर्यात"
        ],
        .chineseSimplified: [
            "help-timing": "1. 基本时间与导航",
            "help-split": "2. 分割字幕",
            "help-merge": "3. 合并字幕",
            "help-voice": "4. 语音与脚本",
            "help-style": "5. 样式与导出"
        ]
    ]
}

enum HelpTranslationCache {
    private static let schemaVersion = 1
    private static let folderName = "TaptionHelpTranslationCache"

    static func cachedTopics(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> [HelpTopic]? {
        guard language.needsTranslation else { return sourceTopics }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.schemaVersion == schemaVersion,
              payload.languageID == language.id,
              payload.sourceSignature == sourceSignature,
              topicsMatch(payload.topics, sourceTopics: sourceTopics) else {
            return nil
        }
        return payload.topics
    }

    static func store(
        _ topics: [HelpTopic],
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) {
        guard language.needsTranslation,
              topicsMatch(topics, sourceTopics: sourceTopics) else {
            return
        }

        let sourceSignature = signature(for: sourceTopics)
        let url = cacheURL(
            for: language,
            sourceSignature: sourceSignature,
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
        let payload = Payload(
            schemaVersion: schemaVersion,
            languageID: language.id,
            sourceSignature: sourceSignature,
            topics: topics
        )

        do {
            try fileManager.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(payload)
            try data.write(to: url, options: [.atomic])
        } catch {
            try? fileManager.removeItem(at: url)
        }
    }

    static func cacheURL(
        for language: HelpLanguage,
        sourceTopics: [HelpTopic],
        fileManager: FileManager = .default,
        rootDirectory: URL? = nil
    ) -> URL {
        cacheURL(
            for: language,
            sourceSignature: signature(for: sourceTopics),
            fileManager: fileManager,
            rootDirectory: rootDirectory
        )
    }

    private static func cacheURL(
        for language: HelpLanguage,
        sourceSignature: String,
        fileManager: FileManager,
        rootDirectory: URL?
    ) -> URL {
        cacheRoot(fileManager: fileManager, rootDirectory: rootDirectory)
            .appendingPathComponent(folderName, isDirectory: true)
            .appendingPathComponent("help-\(safeLanguageID(language.id))-\(sourceSignature).json")
    }

    private static func cacheRoot(
        fileManager: FileManager,
        rootDirectory: URL?
    ) -> URL {
        if let rootDirectory {
            return rootDirectory
        }
        return fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
    }

    private static func safeLanguageID(_ languageID: String) -> String {
        languageID
            .replacingOccurrences(of: "-", with: "_")
            .replacingOccurrences(of: "/", with: "_")
    }

    private static func topicsMatch(_ topics: [HelpTopic], sourceTopics: [HelpTopic]) -> Bool {
        guard topics.map(\.id) == sourceTopics.map(\.id) else { return false }
        return zip(topics, sourceTopics).allSatisfy { cachedTopic, sourceTopic in
            cachedTopic.sections.map(\.id) == sourceTopic.sections.map(\.id)
                && zip(cachedTopic.sections, sourceTopic.sections).allSatisfy {
                    $0.items.count == $1.items.count
                }
        }
    }

    private static func signature(for topics: [HelpTopic]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for topic in topics {
            update(&hash, with: topic.id)
            update(&hash, with: topic.title)
            update(&hash, with: topic.summary)
            for section in topic.sections {
                update(&hash, with: section.id)
                update(&hash, with: section.title)
                for item in section.items {
                    update(&hash, with: item)
                }
            }
        }
        return String(hash, radix: 16)
    }

    private static func update(_ hash: inout UInt64, with value: String) {
        for byte in value.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        hash ^= 0xff
        hash &*= 1_099_511_628_211
    }

    private struct Payload: Codable {
        let schemaVersion: Int
        let languageID: String
        let sourceSignature: String
        let topics: [HelpTopic]
    }
}
