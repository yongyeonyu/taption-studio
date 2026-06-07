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
                summary: immediateSummary(for: topic.id, localizedTitle: localizedTitle),
                slides: topic.slides
            )
        }
    }

    private func localizedTopicTitle(for topicID: String, fallback: String) -> String {
        Self.localizedTopicTitles[self]?[topicID] ?? fallback
    }

    private func immediateSummary(for topicID: String, localizedTitle: String) -> String {
        switch self {
        case .english:
            return localizedTitle
        case .korean:
            switch topicID {
            case "help-file-open":
                return "영상과 자막 파일을 편리하게 불러오고 관리할 수 있습니다."
            case "help-subtitle-editor":
                return "자막 추가, 삭제, 텍스트 편집 및 상태별 색상 표시를 활용합니다."
            case "help-segment-adjustment":
                return "파형 위에서 자막의 길이와 위치를 정밀하게 조절합니다."
            case "help-playhead":
                return "편집 위치를 탐색하고, 슬라이스 제스처로 자막을 삭제하거나 분할합니다."
            case "help-video-player":
                return "영상을 재생/정지하고 프레임 크기와 상세 미디어 정보를 확인합니다."
            case "help-touch-widget":
                return "멀티터치 제스처와 롱프레스를 통해 타임라인 조작을 빠르게 수행합니다."
            case "help-zoom-widget":
                return "타임라인 줌 배율을 정밀하게 제어하거나 특정 화면 너비에 맞춥니다."
            case "help-special-button":
                return "트랙패드 옆 스페셜 버튼을 사용하여 이전/다음 자막 이동 및 반복 재생을 손쉽게 수행합니다."
            case "help-global-canvas":
                return "색상 구분으로 자막/무음 구간을 파악하고 드래그하여 탐색합니다."
            default:
                return "\(localizedTitle)에 대한 빠른 안내입니다."
            }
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

    private static let localizedTopicTitles: [HelpLanguage: [String: String]] = [
        .korean: [
            "help-file-open": "1. 파일 열기",
            "help-subtitle-editor": "2. 자막 에디터",
            "help-segment-adjustment": "3. 자막 세그먼트 조정",
            "help-playhead": "4. 플레이헤드 기능",
            "help-video-player": "5. 비디오 플레이어",
            "help-touch-widget": "6. 터치 위젯",
            "help-zoom-widget": "7. 줌 위젯",
            "help-special-button": "8. 스페셜 버튼",
            "help-global-canvas": "9. 글로벌 캔버스"
        ],
        .japanese: [
            "help-file-open": "1. ファイルを開く",
            "help-subtitle-editor": "2. 字幕エディタ",
            "help-segment-adjustment": "3. 字幕セグメントの調整",
            "help-playhead": "4. プレイヘッド機能",
            "help-video-player": "5. ビデオプレーヤー",
            "help-touch-widget": "6. タッチウィジェット",
            "help-zoom-widget": "7. ズームウィジェット",
            "help-special-button": "8. スペシャルボタン",
            "help-global-canvas": "9. グローバルキャンバス"
        ],
        .spanish: [
            "help-file-open": "1. Abrir archivos",
            "help-subtitle-editor": "2. Editor de subtítulos",
            "help-segment-adjustment": "3. Ajustar segmentos",
            "help-playhead": "4. Funciones de reproducción",
            "help-video-player": "5. Reproductor de video",
            "help-touch-widget": "6. Widget táctil",
            "help-zoom-widget": "7. Widget de zoom",
            "help-special-button": "8. Botones especiales",
            "help-global-canvas": "9. Lienzo global"
        ],
        .french: [
            "help-file-open": "1. Ouvrir des fichiers",
            "help-subtitle-editor": "2. Éditeur de sous-titres",
            "help-segment-adjustment": "3. Ajuster les segments",
            "help-playhead": "4. Fonctions de lecture",
            "help-video-player": "5. Lecteur vidéo",
            "help-touch-widget": "6. Widget tactile",
            "help-zoom-widget": "7. Widget de zoom",
            "help-special-button": "8. Boutons spéciaux",
            "help-global-canvas": "9. Canvas global"
        ],
        .german: [
            "help-file-open": "1. Dateien öffnen",
            "help-subtitle-editor": "2. Untertitel-Editor",
            "help-segment-adjustment": "3. Segmente anpassen",
            "help-playhead": "4. Playhead-Funktionen",
            "help-video-player": "5. Videoplayer",
            "help-touch-widget": "6. Touch-Widget",
            "help-zoom-widget": "7. Zoom-Widget",
            "help-special-button": "8. Spezialtasten",
            "help-global-canvas": "9. Globales Canvas"
        ],
        .portuguese: [
            "help-file-open": "1. Abrir arquivos",
            "help-subtitle-editor": "2. Editor de legendas",
            "help-segment-adjustment": "3. Ajustar segmentos",
            "help-playhead": "4. Recursos do cursor",
            "help-video-player": "5. Reprodutor de vídeo",
            "help-touch-widget": "6. Widget de toque",
            "help-zoom-widget": "7. Widget de zoom",
            "help-special-button": "8. Botões especiais",
            "help-global-canvas": "9. Tela global"
        ],
        .hindi: [
            "help-file-open": "1. फ़ाइलें खोलें",
            "help-subtitle-editor": "2. सबटाइ틀 एडिटर",
            "help-segment-adjustment": "3. सेगमेंट समायोजित करें",
            "help-playhead": "4. प्लेहे드 विशेषताएं",
            "help-video-player": "5. वीडियो प्लेयर",
            "help-touch-widget": "6. स्पर्श विजेट",
            "help-zoom-widget": "7. ज़ूम विजेट",
            "help-special-button": "8. विशेष बटन",
            "help-global-canvas": "9. 글로벌 कैनवास"
        ],
        .chineseSimplified: [
            "help-file-open": "1. 打开文件",
            "help-subtitle-editor": "2. 字幕编辑器",
            "help-segment-adjustment": "3. 调整字幕片段",
            "help-playhead": "4. 播放头功能",
            "help-video-player": "5. 视频播放器",
            "help-touch-widget": "6. 触控小部件",
            "help-zoom-widget": "7. 缩放小部件",
            "help-special-button": "8. 特殊按钮",
            "help-global-canvas": "9. 全局画布"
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
            cachedTopic.slides.map(\.id) == sourceTopic.slides.map(\.id)
                && zip(cachedTopic.slides, sourceTopic.slides).allSatisfy {
                    $0.imageName == $1.imageName
                }
        }
    }

    private static func signature(for topics: [HelpTopic]) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for topic in topics {
            update(&hash, with: topic.id)
            update(&hash, with: topic.title)
            update(&hash, with: topic.summary)
            for slide in topic.slides {
                update(&hash, with: slide.id)
                update(&hash, with: slide.imageName ?? "")
                update(&hash, with: slide.description)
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
