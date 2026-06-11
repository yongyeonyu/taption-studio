import Foundation
import Testing
@testable import Taption

struct NotionPublicHelpLoaderTests {
    @Test func publicPageURLRejectsPrivateAppLink() {
        #expect(
            NotionPublicHelpLoader.publicPageURLString(
                from: "https://app.notion.com/p/37b046cfee7f81d1aa4ae4df52843d39"
            ) == nil
        )
        #expect(
            NotionPublicHelpLoader.publicPageURLString(
                from: "https://taption.notion.site/File-Open-37b046cfee7f81d1aa4ae4df52843d39"
            ) == "https://taption.notion.site/File-Open-37b046cfee7f81d1aa4ae4df52843d39"
        )
    }

    @Test func pageIDExtractsFromPathAndQueryParameter() {
        let pathURL = URL(string: "https://taption.notion.site/File-Open-37b046cfee7f81d1aa4ae4df52843d39")!
        let queryURL = URL(string: "https://taption.notion.site/Taption-Help?v=abc&p=37b046cfee7f81d1aa4ae4df52843d39&pm=s")!

        #expect(NotionPublicHelpLoader.pageID(from: pathURL) == "37b046cf-ee7f-81d1-aa4a-e4df52843d39")
        #expect(NotionPublicHelpLoader.pageID(from: queryURL) == "37b046cf-ee7f-81d1-aa4a-e4df52843d39")
    }

    @Test func mergedTopicsPreferRemotePublicPageContent() async throws {
        let pageID = "37b046cf-ee7f-81d1-aa4a-e4df52843d39"
        let seedTopics = [
            HelpTopic(
                id: "help-file-open",
                title: "1. 파일 열기",
                summary: "로컬 요약",
                slides: [
                    HelpSlide(
                        id: "help-file-open-slide-1",
                        imageName: "help_open",
                        description: "로컬 첫 문장"
                    ),
                    HelpSlide(
                        id: "help-file-open-slide-2",
                        imageName: nil,
                        description: "로컬 두 번째 문장"
                    )
                ],
                notionPageURL: "https://taption.notion.site/File-Open-37b046cfee7f81d1aa4ae4df52843d39"
            )
        ]

        let payload = try JSONSerialization.data(withJSONObject: [
            "recordMap": [
                "block": [
                    pageID: [
                        "value": [
                            "value": [
                                "id": pageID,
                                "type": "page",
                                "properties": [
                                    "title": [["1. 파일 열기 (원격)"]]
                                ],
                                "content": [
                                    "summary-block",
                                    "slide-block-1",
                                    "slide-block-2"
                                ]
                            ]
                        ]
                    ],
                    "summary-block": [
                        "value": [
                            "value": [
                                "id": "summary-block",
                                "type": "paragraph",
                                "properties": [
                                    "title": [["원격 요약 문단"]]
                                ]
                            ]
                        ]
                    ],
                    "slide-block-1": [
                        "value": [
                            "value": [
                                "id": "slide-block-1",
                                "type": "bulleted_list_item",
                                "properties": [
                                    "title": [["[nil] 원격 첫 슬라이드"]]
                                ]
                            ]
                        ]
                    ],
                    "slide-block-2": [
                        "value": [
                            "value": [
                                "id": "slide-block-2",
                                "type": "bulleted_list_item",
                                "properties": [
                                    "title": [["원격 두 번째 슬라이드"]]
                                ]
                            ]
                        ]
                    ]
                ]
            ]
        ])

        let loader = NotionPublicHelpLoader { request in
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://www.notion.so")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (payload, response)
        }

        let mergedTopics = await loader.loadMergedTopics(from: seedTopics)

        #expect(mergedTopics.count == 1)
        #expect(mergedTopics[0].title == "1. 파일 열기 (원격)")
        #expect(mergedTopics[0].summary == "원격 요약 문단")
        #expect(mergedTopics[0].slides.map(\.description) == ["원격 첫 슬라이드", "원격 두 번째 슬라이드"])
        #expect(mergedTopics[0].slides[0].imageName == "help_open")
        #expect(mergedTopics[0].notionPageURL == seedTopics[0].notionPageURL)
    }

    @Test func mergedTopicsFallBackToSeedWhenRemotePayloadIsInvalid() async {
        let seedTopic = HelpTopic(
            id: "help-file-open",
            title: "1. 파일 열기",
            summary: "로컬 요약",
            slides: [
                HelpSlide(
                    id: "help-file-open-slide-1",
                    imageName: nil,
                    description: "로컬 문장"
                )
            ],
            notionPageURL: "https://taption.notion.site/File-Open-37b046cfee7f81d1aa4ae4df52843d39"
        )

        let loader = NotionPublicHelpLoader { request in
            let response = HTTPURLResponse(
                url: request.url ?? URL(string: "https://www.notion.so")!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (Data("{}".utf8), response)
        }

        let mergedTopics = await loader.loadMergedTopics(from: [seedTopic])
        #expect(mergedTopics == [seedTopic])
    }
}
