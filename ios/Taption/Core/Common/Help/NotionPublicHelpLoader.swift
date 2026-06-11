import Foundation

struct NotionPublicHelpLoader {
    typealias DataFetcher = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let fetcher: DataFetcher

    init(fetcher: @escaping DataFetcher = { request in
        try await URLSession.shared.data(for: request)
    }) {
        self.fetcher = fetcher
    }

    func loadMergedTopics(from seedTopics: [HelpTopic]) async -> [HelpTopic] {
        let loadableTopics = seedTopics.filter { Self.publicPageURLString(from: $0.notionPageURL) != nil }
        guard !loadableTopics.isEmpty else { return seedTopics }

        var remoteTopicsByID: [String: HelpTopic] = [:]
        await withTaskGroup(of: HelpTopic?.self) { group in
            for topic in loadableTopics {
                group.addTask {
                    await loadRemoteTopic(for: topic)
                }
            }

            for await topic in group {
                guard let topic else { continue }
                remoteTopicsByID[topic.id] = topic
            }
        }

        guard !remoteTopicsByID.isEmpty else { return seedTopics }

        return seedTopics.map { topic in
            remoteTopicsByID[topic.id] ?? topic
        }
    }

    func loadRemoteTopic(for topic: HelpTopic) async -> HelpTopic? {
        guard let publicURLString = Self.publicPageURLString(from: topic.notionPageURL),
              let publicURL = URL(string: publicURLString),
              let pageID = Self.pageID(from: publicURL) else {
            return nil
        }

        do {
            let page = try await loadPage(pageID: pageID)
            return Self.mergedTopic(
                localTopic: topic,
                remotePage: page,
                notionPageURL: publicURLString
            )
        } catch {
            return nil
        }
    }

    static func publicPageURLString(from rawValue: String?) -> String? {
        guard let rawValue,
              let url = URL(string: rawValue),
              let host = url.host?.lowercased() else {
            return nil
        }

        if host == "app.notion.com" {
            return nil
        }

        if host.hasSuffix(".notion.site") || host == "notion.site" || host == "www.notion.so" || host == "notion.so" {
            return rawValue
        }

        return nil
    }

    static func pageID(from url: URL) -> String? {
        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let pageParameter = components.queryItems?.first(where: { $0.name == "p" })?.value,
           let normalized = normalizedPageID(from: pageParameter) {
            return normalized
        }

        let pattern = #"[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}|[0-9A-Fa-f]{32}"#
        let nsRange = NSRange(url.absoluteString.startIndex..<url.absoluteString.endIndex, in: url.absoluteString)
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.matches(in: url.absoluteString, range: nsRange).last,
              let range = Range(match.range, in: url.absoluteString) else {
            return nil
        }

        return normalizedPageID(from: String(url.absoluteString[range]))
    }

    static func mergedTopic(
        localTopic: HelpTopic,
        remotePage: RemotePage,
        notionPageURL: String
    ) -> HelpTopic {
        let slides: [HelpSlide]
        if remotePage.slides.isEmpty {
            slides = localTopic.slides
        } else {
            slides = remotePage.slides.enumerated().map { index, remoteSlide in
                let localSlide = localTopic.slides[safe: index]
                return HelpSlide(
                    id: localSlide?.id ?? "\(localTopic.id)-slide-\(index + 1)",
                    imageName: remoteSlide.imageName ?? localSlide?.imageName,
                    description: remoteSlide.description
                )
            }
        }

        return HelpTopic(
            id: localTopic.id,
            title: remotePage.title?.nonEmpty ?? localTopic.title,
            summary: remotePage.summary?.nonEmpty ?? localTopic.summary,
            slides: slides,
            notionPageURL: notionPageURL
        )
    }

    private func loadPage(pageID: String) async throws -> RemotePage {
        let requestURL = URL(string: "https://www.notion.so/api/v3/loadCachedPageChunkV2")!
        let payload: [String: Any] = [
            "page": ["id": pageID],
            "limit": 200,
            "cursor": ["stack": []],
            "chunkNumber": 0,
            "verticalColumns": false
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)

        var request = URLRequest(url: requestURL)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await fetcher(request)
        if let http = response as? HTTPURLResponse,
           !(200...299).contains(http.statusCode) {
            throw LoaderError.httpStatus(http.statusCode)
        }

        return try Self.parseRemotePage(from: data, pageID: pageID)
    }

    static func parseRemotePage(from data: Data, pageID: String) throws -> RemotePage {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let recordMap = json["recordMap"] as? [String: Any],
              let blockMap = recordMap["block"] as? [String: Any],
              let pageBlock = blockValue(for: pageID, in: blockMap) else {
            throw LoaderError.invalidPayload
        }

        let title = plainText(from: (pageBlock["properties"] as? [String: Any])?["title"])
        let summaryProperty = plainText(from: (pageBlock["properties"] as? [String: Any])?["summary"])
        let childIDs = stringArray(from: pageBlock["content"])

        var summaryFromBlocks: String?
        var slides: [RemoteSlide] = []

        for childID in childIDs {
            guard let childBlock = blockValue(for: childID, in: blockMap),
                  let type = childBlock["type"] as? String else {
                continue
            }

            let text = plainText(from: (childBlock["properties"] as? [String: Any])?["title"])
            guard let text else { continue }

            switch type {
            case "paragraph", "callout", "quote", "header", "sub_header", "sub_sub_header":
                if summaryFromBlocks == nil {
                    summaryFromBlocks = text
                }
            case "bulleted_list_item", "numbered_list_item", "to_do":
                if let slide = parseSlide(from: text) {
                    slides.append(slide)
                }
            default:
                continue
            }
        }

        return RemotePage(
            title: title,
            summary: summaryProperty ?? summaryFromBlocks,
            slides: slides
        )
    }

    private static func blockValue(for blockID: String, in blockMap: [String: Any]) -> [String: Any]? {
        guard let wrapper = blockMap[blockID] as? [String: Any],
              let valueContainer = wrapper["value"] as? [String: Any] else {
            return nil
        }

        if let nestedValue = valueContainer["value"] as? [String: Any] {
            return nestedValue
        }

        return valueContainer
    }

    private static func parseSlide(from text: String) -> RemoteSlide? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let pattern = #"^\[(.*?)\]\s*(.+)$"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
            if let match = regex.firstMatch(in: trimmed, range: nsRange),
               let imageRange = Range(match.range(at: 1), in: trimmed),
               let descriptionRange = Range(match.range(at: 2), in: trimmed) {
                let imageName = String(trimmed[imageRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                let description = String(trimmed[descriptionRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !description.isEmpty else { return nil }
                return RemoteSlide(
                    imageName: imageName == "nil" || imageName.isEmpty ? nil : imageName,
                    description: description
                )
            }
        }

        return RemoteSlide(imageName: nil, description: trimmed)
    }

    private static func plainText(from value: Any?) -> String? {
        let text = flattenText(from: value).trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    private static func flattenText(from value: Any?) -> String {
        switch value {
        case let string as String:
            return string
        case let number as NSNumber:
            return number.stringValue
        case let array as [Any]:
            if let first = array.first as? String {
                return first
            }
            return array.map { flattenText(from: $0) }.joined()
        case let dictionary as [String: Any]:
            if let plainText = dictionary["plain_text"] as? String {
                return plainText
            }
            if let content = dictionary["content"] as? String {
                return content
            }
            if let title = dictionary["title"] {
                return flattenText(from: title)
            }
            if let richText = dictionary["rich_text"] {
                return flattenText(from: richText)
            }
            if let text = dictionary["text"] {
                return flattenText(from: text)
            }
            return ""
        default:
            return ""
        }
    }

    private static func stringArray(from value: Any?) -> [String] {
        guard let values = value as? [Any] else { return [] }
        return values.compactMap { $0 as? String }
    }

    private static func normalizedPageID(from rawValue: String) -> String? {
        let hex = rawValue
            .replacingOccurrences(of: "-", with: "")
            .lowercased()

        guard hex.range(of: #"^[0-9a-f]{32}$"#, options: .regularExpression) != nil else {
            return nil
        }

        return [
            String(hex.prefix(8)),
            String(hex.dropFirst(8).prefix(4)),
            String(hex.dropFirst(12).prefix(4)),
            String(hex.dropFirst(16).prefix(4)),
            String(hex.dropFirst(20))
        ].joined(separator: "-")
    }

    struct RemotePage: Equatable {
        let title: String?
        let summary: String?
        let slides: [RemoteSlide]
    }

    struct RemoteSlide: Equatable {
        let imageName: String?
        let description: String
    }

    enum LoaderError: Error {
        case httpStatus(Int)
        case invalidPayload
    }
}

private extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

private extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : self
    }
}
