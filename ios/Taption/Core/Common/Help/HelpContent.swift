import Foundation

struct HelpSlide: Identifiable, Codable, Equatable {
    let id: String
    let imageName: String?
    let description: String
}

struct HelpTopic: Identifiable, Codable, Equatable {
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

enum HelpContent {
    static var versionLabel: String { AppVersion.bundleReleaseTag }

    // Edit guide:
    // 1. Keep one topic per help screen tab.
    // 2. Each slide is one image matched with one description.
    // 3. Add more slides by appending another `(imageName:, description:)` tuple.
    // 4. Use `imageName: nil` when the image asset will be filled later.
    //
    // Template:
    // topic(
    //     id: "help-example",
    //     title: "8. 예시 토픽",
    //     summary: "이 토픽의 한 줄 요약입니다.",
    //     slides: [
    //         (
    //             imageName: "help_example_1",
    //             description: "첫 번째 사진에 대한 설명입니다."
    //         ),
    //         (
    //             imageName: "help_example_2",
    //             description: "두 번째 사진에 대한 설명입니다."
    //         )
    //     ]
    // )

    static let topics: [HelpTopic] = [
        topic(
            id: "help-timing",
            title: "1. 이동과 길이 조절",
            summary: "플레이헤드를 움직이고 자막 길이를 바로 맞추는 기본 작업입니다.",
            slides: [
                (
                    imageName: "help_timing",
                    description: "파형이나 눈금을 밀어 플레이헤드를 원하는 위치로 옮기고, 자막 양끝 화살표나 다이아몬드로 길이와 경계를 맞춥니다."
                )
            ]
        ),
        topic(
            id: "help-split",
            title: "2. 자막 나누기",
            summary: "플레이헤드 위치를 기준으로 자막이나 무음 구간을 둘로 나눕니다.",
            slides: [
                (
                    imageName: "help_split",
                    description: "플레이헤드를 자를 위치에 맞춘 뒤 초록 손잡이를 아래로 내려 Split을 눌러 자막을 앞뒤 두 줄로 나눕니다."
                )
            ]
        ),
        topic(
            id: "help-merge",
            title: "3. 자막 합치기",
            summary: "겹치게 끌어서 인접 자막을 하나로 합치거나 덮어쓸 수 있습니다.",
            slides: [
                (
                    imageName: "help_merge",
                    description: "자막 화살표를 옆 자막까지 겹치게 끌면 Merge 또는 Overwrite 팝업이 열리고, 원하는 방식으로 합칠 수 있습니다."
                )
            ]
        ),
        topic(
            id: "help-voice",
            title: "4. 음성 입력",
            summary: "자막 줄마다 음성을 녹음하고 텍스트로 받아 적는 기능입니다.",
            slides: [
                (
                    imageName: "help_voice",
                    description: "Voice 패널을 열고 녹음 버튼을 눌러 말하면 파형과 함께 텍스트가 들어오고, 저장 후 다음 줄로 바로 이동할 수 있습니다."
                )
            ]
        ),
        topic(
            id: "help-trackpad",
            title: "5. 트랙패드 조작",
            summary: "점선 트랙패드 영역으로 타임라인을 밀고, 확대 축소와 미세 이동을 빠르게 합니다.",
            slides: [
                (
                    imageName: "help_trackpad",
                    description: "트랙패드를 좌우로 밀면 플레이헤드는 고정되고 타임라인만 움직이며, 두 손가락으로 아래로 내리면 현재 플레이헤드 위치에서 자막 분할이 열립니다."
                )
            ]
        ),
        topic(
            id: "help-special",
            title: "6. 스페셜 버튼",
            summary: "트랙패드 옆 스페셜 버튼으로 이전, 다음, 재생, 반복 같은 핵심 작업을 바로 실행합니다.",
            slides: [
                (
                    imageName: "help_special",
                    description: "스페셜 버튼으로 이전 자막, 다음 자막, 재생, 반복 같은 자주 쓰는 동작을 손 이동 없이 바로 실행합니다."
                )
            ]
        ),
        topic(
            id: "help-style",
            title: "7. 스타일과 출력",
            summary: "자막 모양을 바꾸고 저장하거나 영상으로 출력하는 단계입니다.",
            slides: [
                (
                    imageName: "help_style",
                    description: "스타일 패널에서 글자, 배경, 테두리를 조절한 뒤 저장하거나 자막 영상을 출력합니다."
                )
            ]
        )
    ]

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
