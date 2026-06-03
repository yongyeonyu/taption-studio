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
            "quick-start": "빠른 시작",
            "open-files": "파일 열기",
            "edit-subtitles": "자막 편집",
            "video-player": "비디오 플레이어",
            "timeline": "타임라인",
            "split": "분할",
            "merge": "병합",
            "style": "캡션",
            "export": "내보내기",
            "free-and-pro": "무료 및 프로",
            "privacy": "개인정보 보호",
            "known-limits": "알려진 제한사항"
        ],
        .japanese: [
            "quick-start": "クイックスタート",
            "open-files": "ファイルを開く",
            "edit-subtitles": "字幕の編集",
            "video-player": "ビデオプレーヤー",
            "timeline": "タイムライン",
            "split": "分割",
            "merge": "結合",
            "style": "キャプション",
            "export": "エクスポート",
            "free-and-pro": "無料とプロ",
            "privacy": "プライバシー",
            "known-limits": "既知の制限"
        ],
        .spanish: [
            "quick-start": "Inicio rápido",
            "open-files": "Abrir archivos",
            "edit-subtitles": "Editar subtítulos",
            "video-player": "Reproductor de video",
            "timeline": "Línea de tiempo",
            "split": "Dividir",
            "merge": "Combinar",
            "style": "Subtítulos",
            "export": "Exportar",
            "free-and-pro": "Gratis y Pro",
            "privacy": "Privacidad",
            "known-limits": "Límites conocidos"
        ],
        .french: [
            "quick-start": "Démarrage rapide",
            "open-files": "Ouvrir des fichiers",
            "edit-subtitles": "Modifier les sous-titres",
            "video-player": "Lecteur vidéo",
            "timeline": "Ligne de temps",
            "split": "Diviser",
            "merge": "Fusionner",
            "style": "Sous-titres",
            "export": "Exporter",
            "free-and-pro": "Gratuit et Pro",
            "privacy": "Confidentialité",
            "known-limits": "Limites connues"
        ],
        .german: [
            "quick-start": "Schnellstart",
            "open-files": "Dateien öffnen",
            "edit-subtitles": "Untertitel bearbeiten",
            "video-player": "Videoplayer",
            "timeline": "Zeitachse",
            "split": "Teilen",
            "merge": "Zusammenführen",
            "style": "Untertitel",
            "export": "Exportieren",
            "free-and-pro": "Kostenlos und Pro",
            "privacy": "Datenschutz",
            "known-limits": "Bekannte Grenzen"
        ],
        .portuguese: [
            "quick-start": "Início rápido",
            "open-files": "Abrir arquivos",
            "edit-subtitles": "Editar legendas",
            "video-player": "Reprodutor de vídeo",
            "timeline": "Linha do tempo",
            "split": "Dividir",
            "merge": "Mesclar",
            "style": "Legendas",
            "export": "Exportar",
            "free-and-pro": "Gratuito e Pro",
            "privacy": "Privacidade",
            "known-limits": "Limites conhecidos"
        ],
        .hindi: [
            "quick-start": "त्वरित शुरुआत",
            "open-files": "फाइलें खोलें",
            "edit-subtitles": "सबटाइटल संपादित करें",
            "video-player": "वीडियो प्लेयर",
            "timeline": "टाइमलाइन",
            "split": "विभाजित करें",
            "merge": "मर्ज करें",
            "style": "कैप्शन",
            "export": "निर्यात करें",
            "free-and-pro": "नि:शुल्क और प्रो",
            "privacy": "गोपनीयता",
            "known-limits": "ज्ञात सीमाएं"
        ],
        .chineseSimplified: [
            "quick-start": "快速开始",
            "open-files": "打开文件",
            "edit-subtitles": "编辑字幕",
            "video-player": "视频播放器",
            "timeline": "时间线",
            "split": "分割",
            "merge": "合并",
            "style": "字幕",
            "export": "导出",
            "free-and-pro": "免费与专业版",
            "privacy": "隐私",
            "known-limits": "已知限制"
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
