import Foundation

struct HelpSlide: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let imageName: String?
    let description: String
}

struct HelpTopic: Identifiable, Codable, Equatable, Sendable {
    let id: String
    let title: String
    let summary: String
    let slides: [HelpSlide]
    let notionPageURL: String?

    init(id: String, title: String, summary: String, slides: [HelpSlide], notionPageURL: String? = nil) {
        self.id = id
        self.title = title
        self.summary = summary
        self.slides = slides
        self.notionPageURL = notionPageURL
    }
}

enum HelpContent {
    static var versionLabel: String { AppVersion.bundleReleaseTag }

    // Edit guide:
    // 1. Keep one topic per help screen tab.
    // 2. Each slide is one image matched with one description.
    // 3. Add more slides by appending another `(imageName:, description:)` tuple.
    // 4. Use `imageName: nil` when the image asset will be filled later.

    static let topics: [HelpTopic] = [
        topic(
            id: "help-file-open",
            title: "1. 파일 열고 자동 연결하기",
            summary: "영상과 자막을 불러오고 자동 페어링으로 바로 편집을 시작합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "비디오 파일과 자막 파일이 같은 폴더에 있고 파일명이 같으면 자동으로 함께 열립니다."
                ),
                (
                    imageName: nil,
                    description: "자동 페어링이 필요 없을 때는 비디오 파일과 자막 파일을 각각 직접 선택해 따로 불러올 수도 있습니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/1-37b046cfee7f81d1aa4ae4df52843d39"
        ),
        topic(
            id: "help-video-player",
            title: "2. 재생하고 화면 확인하기",
            summary: "재생, 일시정지, 화면 크기 조절, 미디어 정보 확인을 한곳에서 합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "비디오 화면을 탭하여 동영상을 재생하거나 일시정지할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "비디오 화면 왼쪽 아래의 니은 자 모양 핸들을 드래그하면 재생 영역 크기를 조절할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "오른쪽 위의 파일명이나 포맷 텍스트를 누르면 해상도와 규격 같은 상세 미디어 정보를 확인할 수 있습니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/2-37b046cfee7f81e2b981de2b9a33c515"
        ),
        topic(
            id: "help-global-canvas",
            title: "3. 전체 구간 훑고 바로 이동하기",
            summary: "전체 타임라인 구조를 한눈에 보고 원하는 위치로 빠르게 이동합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "화면 맨 위 글로벌 캔버스에서는 자막이 없는 구간은 보라색, 자막이 있는 구간은 파란색으로 표시되어 전체 구조를 한눈에 보여줍니다."
                ),
                (
                    imageName: nil,
                    description: "글로벌 캔버스의 특정 구간을 문지르거나 탭하면 해당 비디오 위치로 즉시 이동합니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/3-37b046cfee7f81199e94e314985e7c93"
        ),
        topic(
            id: "help-zoom-widget",
            title: "4. 확대 축소와 화면 맞추기",
            summary: "타임라인 줌을 조절하고 화면 너비에 맞게 보기 배율을 정리합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "줌 패널의 플러스와 마이너스 버튼으로 타임라인 파형 배율을 세밀하게 확대하거나 축소할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "세모 아이콘을 누르면 타임라인 화면 너비가 8초 기준으로 맞춰져 고정됩니다."
                ),
                (
                    imageName: nil,
                    description: "네모 아이콘을 누르면 현재 열린 미디어의 전체 자막이 한 화면에 들어오도록 가로 배율이 자동 조정됩니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/4-37b046cfee7f81968bf4e66e7b772bbd"
        ),
        topic(
            id: "help-playhead",
            title: "5. 플레이헤드로 이동하고 자르기",
            summary: "플레이헤드로 편집 위치를 옮기고 분할·삭제 같은 직접 조작을 수행합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "초록색 세로선인 플레이헤드를 드래그해 원하는 시간대로 이동할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "플레이헤드의 초록색 핸들을 위로 쓸어올리면 선택된 자막 구간이 바로 삭제됩니다."
                ),
                (
                    imageName: nil,
                    description: "플레이헤드의 초록색 핸들을 아래로 쓸어내리면 현재 재생선 위치에서 자막이 둘로 분할됩니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/5-37b046cfee7f816a97cbd6993f5256e9"
        ),
        topic(
            id: "help-touch-widget",
            title: "6. 멀티터치로 빠르게 조작하기",
            summary: "핀치, 길게 누르기, 두 손가락 스와이프로 타임라인을 빠르게 다룹니다.",
            slides: [
                (
                    imageName: nil,
                    description: "터치 위젯 위에서 두 손가락을 오므리거나 벌리면 파형이 확대 또는 축소되고, 가로로 문지르면 타임라인이 스크롤됩니다."
                ),
                (
                    imageName: nil,
                    description: "터치 위젯을 길게 누르면 플레이헤드가 보라색으로 바뀌고 프레임 단위 정밀 탐색 모드가 켜집니다."
                ),
                (
                    imageName: nil,
                    description: "터치 위젯 위에서 두 손가락을 동시에 아래로 쓸어내리면 플레이헤드 위치에서 자막이 분할됩니다."
                ),
                (
                    imageName: nil,
                    description: "터치 위젯 위에서 두 손가락을 위로 쓸어올리면 플레이헤드 아래 자막 또는 무음 구간이 삭제됩니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/6-37b046cfee7f81fe970acd0ef49082d1"
        ),
        topic(
            id: "help-special-button",
            title: "7. 이전/다음 자막과 반복 재생",
            summary: "이전·다음 자막으로 이동하고 선택 구간만 반복 재생해 확인합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "트랙패드 오른쪽의 이전 및 다음 자막 버튼으로 앞뒤 자막 구간으로 빠르게 이동할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "재생 또는 루프 버튼을 누르면 현재 선택한 자막 구간의 오디오만 반복해서 확인할 수 있습니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/7-37b046cfee7f81b48d87c50b3e8c3000"
        ),
        topic(
            id: "help-subtitle-editor",
            title: "8. 자막 선택하고 텍스트 고치기",
            summary: "자막 카드를 선택하고 텍스트, 시간, 상태를 수정합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "선택된 자막은 파란색, 시간 수정 상태는 빨간색, 텍스트가 바뀐 자막은 노란색으로 표시됩니다."
                ),
                (
                    imageName: nil,
                    description: "Cap은 새 자막 세그먼트를 만들고, Row는 빈 구간을 나누며, Del은 선택된 자막을 삭제합니다."
                ),
                (
                    imageName: nil,
                    description: "자막 카드의 타임스탬프를 탭하면 시작/종료 시각을 수정할 수 있고, 텍스트 영역을 두 번 탭하면 내용을 편집할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "플로팅 키보드 중앙의 이동 버튼을 길게 눌러 하얗게 활성화하면 키보드를 원하는 위치로 옮길 수 있습니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/8-37b046cfee7f815a8839eb87e7adc55f"
        ),
        topic(
            id: "help-segment-adjustment",
            title: "9. 길이와 경계 조절하기",
            summary: "파형 위 자막 바를 드래그해 길이, 위치, 경계를 정밀하게 조정합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "세그먼트 좌우에 있는 화살표 핸들을 드래그하여 자막의 길이를 변경할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "화살표 핸들을 길게 눌러 네온 노란색으로 바뀌면 길이는 유지한 채 세그먼트 위치만 이동할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "자막 사이의 마름모 핸들을 드래그하면 앞뒤 자막 사이의 경계선만 밀어서 조절할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "세그먼트 조절 핸들을 인접 자막 위로 드래그하면 병합 또는 덮어쓰기 팝업이 나타납니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/9-37b046cfee7f81f9a111c8c1d6744b62"
        ),
        topic(
            id: "help-shortcuts",
            title: "10. 실행 취소와 단축 조작",
            summary: "터치 실행 취소와 외부 키보드 단축 조작을 함께 사용해 편집 속도를 높입니다.",
            slides: [
                (
                    imageName: nil,
                    description: "스페이스바 재생/일시정지와 F2 텍스트 편집 모드 진입은 외부 키보드가 연결되어 있을 때만 사용할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "외부 키보드에서 Tab 키를 누르면 현재 플레이헤드에 가장 가까운 자막 경계선이 자동으로 정렬됩니다."
                ),
                (
                    imageName: nil,
                    description: "외부 키보드의 좌우 방향키로 프레임 탐색을 하고 상하 방향키로 이전 또는 다음 자막으로 이동할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "외부 키보드 연결 시 Control/Shift와 좌우 방향키로 자막 시작점을, Option/Alt와 좌우 방향키로 자막 끝점을 조절합니다."
                ),
                (
                    imageName: nil,
                    description: "외부 키보드가 연결되어 있을 때 Control과 Delete 키를 함께 누르면 선택된 자막 구간을 삭제할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "외부 키보드가 없을 때는 터치 위젯 위 두 손가락 탭으로 실행 취소를 하고 세 손가락 탭으로 다시 실행을 할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "외부 키보드 없이도 터치 위젯 위에서 두 손가락을 아래로 쓸어내리면 플레이헤드 위치에서 자막이 분할됩니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/10-37b046cfee7f81eb8817e6746ba50fa0"
        ),
        topic(
            id: "help-styling",
            title: "11. 자막 스타일 바꾸기",
            summary: "글꼴, 크기, 정렬, 배경 등 자막 표시 스타일을 조정합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "스타일 패널에서 다양한 글꼴(Font)을 선택하고 자막 크기를 조절할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "자막 텍스트 정렬(왼쪽/가운데/오른쪽)과 배경 박스의 표시 여부, 색상을 원하는 대로 조정할 수 있습니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/11-37b046cfee7f814ba83cc2f036defd6e"
        ),
        topic(
            id: "help-export",
            title: "12. 결과물 내보내기",
            summary: "완성된 자막 파일이나 버인(Burn-in) 비디오를 최종 결과물로 내보냅니다.",
            slides: [
                (
                    imageName: nil,
                    description: "내보내기 메뉴에서 표준 자막 파일(SRT)로 저장하거나 공유할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "비디오에 자막을 직접 입힌 버인(Burn-in) 동영상 파일(MP4 등)로 렌더링해 최종 결과물을 만들 수 있습니다."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/12-37b046cfee7f813baec9fb055c8f2a03"
        ),
        topic(
            id: "help-privacy-policy",
            title: "Privacy Policy",
            summary: "How Taption handles files, purchases, permissions, ads, and local app data.",
            slides: [
                (
                    imageName: nil,
                    description: "Taption is an iPad subtitle editor. This page explains how the app handles files, purchases, permissions, ads, and local app data."
                ),
                (
                    imageName: nil,
                    description: "1. What the app does: Taption lets you open subtitle and video files, edit subtitles on a frame-based timeline, and save results locally on your device."
                ),
                (
                    imageName: nil,
                    description: "2. Accounts: The current version does not create user accounts, sign-in profiles, or cloud sync identities."
                ),
                (
                    imageName: nil,
                    description: "3. Files and content: Subtitle text, playback state, waveform data, and edit history remain on your device unless you explicitly export or share them."
                ),
                (
                    imageName: nil,
                    description: "4. Purchases: Taption uses Apple StoreKit for Remove Ads. Purchase records are managed by Apple and are not uploaded to developer-operated servers."
                ),
                (
                    imageName: nil,
                    description: "5. Advertising: The free version may show contextual ads through the Google Mobile Ads SDK and UMP SDK. Personalized tracking is not enabled by Taption."
                ),
                (
                    imageName: nil,
                    description: "6. Permissions: Photo Library, Speech Recognition, and Microphone access are requested only when the related feature is used."
                ),
                (
                    imageName: nil,
                    description: "7. Diagnostics: Local debug logs may be stored on device for troubleshooting and are not transmitted by default."
                ),
                (
                    imageName: nil,
                    description: "8. Contact: For privacy-related questions, contact support@taption.app."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/Privacy-Policy-37b046cfee7f8115bc65c4121bb11aaf"
        ),
        topic(
            id: "help-open-source-licenses",
            title: "Open Source Notices",
            summary: "Third-party open source components and license notices included with Taption.",
            slides: [
                (
                    imageName: nil,
                    description: "Taption is built with the help of third-party open source software."
                ),
                (
                    imageName: nil,
                    description: "libfvad (BSD 3-Clause License): A standalone voice activity detection subset derived from WebRTC."
                ),
                (
                    imageName: nil,
                    description: "Copyright notice: Copyright (c) 2016 Daniel Pirch. All rights reserved."
                ),
                (
                    imageName: nil,
                    description: "Redistribution and use in source and binary forms, with or without modification, are permitted when the BSD 3-Clause License conditions are met."
                )
            ],
            notionPageURL: "https://amenable-pizza-5d4.notion.site/Open-Source-Notices-37b046cfee7f81bea54befb56f8694d8"
        )
    ]

    static var topicTitles: [String] {
        topics.map(\.title)
    }

    private static func topic(
        id: String,
        title: String,
        summary: String,
        slides: [(imageName: String?, description: String)],
        notionPageURL: String? = nil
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
            },
            notionPageURL: notionPageURL
        )
    }
}
