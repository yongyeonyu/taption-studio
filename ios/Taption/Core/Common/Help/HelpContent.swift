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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
            ]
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
                ),
                (
                    imageName: nil,
                    description: "메뉴의 FCPXML 내보내기로 Final Cut 호환 프로젝트 파일도 만들 수 있습니다. iPad·MacBook 버전과 영상 제외 모드를 지원해 다른 편집 앱에서 작업을 이어갈 수 있습니다."
                )
            ]
        ),
        topic(
            id: "help-ruler-cut-pins",
            title: "13. 룰러 컷 핀으로 컷 경계 편집",
            summary: "타임라인 룰러 위 삼각 핀으로 컷 경계를 옮기고, 추가하고, 삭제합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "룰러 상단의 삼각 핀은 영상 분석(VAD/컷 분석)이 찾은 컷 경계 위치입니다. 핀을 좌우로 드래그하면 컷 경계를 정밀하게 옮길 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "핀을 움직이지 않고 길게 누르면 그 컷 경계가 삭제됩니다. 빈 룰러를 길게 누르면 그 위치에 새 컷 경계가 추가됩니다."
                ),
                (
                    imageName: nil,
                    description: "컷 경계는 자석 스냅 대상이라 플레이헤드 스크럽과 자막 경계 드래그가 자동으로 달라붙습니다. 컷분석의 \"자막 자동 스냅\"을 켜면 근처 자막이 경계에 맞춰 정렬됩니다."
                )
            ]
        ),
        topic(
            id: "help-clip-editing",
            title: "14. 클립 나누고 옮기고 합치기",
            summary: "클립을 선택해 분할·이동·삭제하고, 컷분석 결과로 자동 분할합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "타임라인의 클립 박스를 탭하면 클립이 선택되고 노란 테두리로 표시됩니다. 선택 중에는 \"<<\" \">>\" 버튼이 노란색으로 바뀌고 클립의 처음/끝 프레임으로 이동합니다."
                ),
                (
                    imageName: nil,
                    description: "클립 영역에서 두 손가락으로 위로 쓸어올리면 플레이헤드 위치에서 클립이 분할되고, 더 크게 올리면 가까운 컷 경계가 삭제되어 클립이 합쳐집니다. 선택한 클립을 좌우로 드래그하면 순서를 옮길 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "영상 화면의 ✕ 버튼으로 현재 클립을 삭제할 수 있습니다. 영상 분석 메뉴에서 컷분석을 실행하면 찾은 컷 경계에서 클립이 자동으로 분할됩니다."
                )
            ]
        ),
        topic(
            id: "help-auto-caption",
            title: "15. 자동 자막 만들기",
            summary: "음성을 인식해 자막 초안을 자동으로 만들고, 진행 중에도 바로 편집합니다.",
            slides: [
                (
                    imageName: nil,
                    description: "하단 메뉴의 자동 자막에서 인식 모델을 선택해 내려받고 시작을 누르면 음성이 자막으로 변환됩니다. 인식이 끝나기 전에도 완성된 문장부터 바로 편집할 수 있습니다."
                ),
                (
                    imageName: nil,
                    description: "인식이 진행되는 동안 메뉴 버튼이 파란색으로 바뀌고 진행률이 표시됩니다. 완료 후 문장을 다듬고 저장하면 됩니다."
                ),
                (
                    imageName: nil,
                    description: "설정의 시스템 항목에 있는 모델 저장 공간에서 내려받은 모델의 사용량을 확인하고, 사용하지 않는 모델을 삭제해 공간을 확보할 수 있습니다."
                )
            ]
        ),
        topic(
            id: "help-video-analysis",
            title: "16. 영상 분석으로 말·컷 찾기",
            summary: "VAD로 말 구간을, 컷분석으로 장면 전환 경계를 자동으로 찾습니다.",
            slides: [
                (
                    imageName: nil,
                    description: "하단 메뉴의 영상 분석에는 VAD와 컷분석 두 탭이 있습니다. VAD 시작은 말이 있는 구간을 찾아 파형 위에 붉은 띠로 표시하고, 컷분석 시작은 장면이 바뀌는 컷 경계를 찾습니다."
                ),
                (
                    imageName: nil,
                    description: "컷분석의 정밀도(−10~+10)는 낮을수록 빠르게 굵직한 컷만, 높을수록 꼼꼼하게 더 많은 컷을 찾습니다. 분석은 백그라운드로 실행되어 그동안 자막 편집을 계속할 수 있고, 실행 중에는 메뉴가 파란색으로 표시됩니다."
                ),
                (
                    imageName: nil,
                    description: "\"자동 컷 경계\"를 켜면 VAD 후 컷 경계 찾기가 이어서 실행되고, \"자막 자동 스냅\"을 켜면 경계 근처의 자막이 컷에 맞춰 정렬됩니다. 찾은 경계는 룰러의 삼각 핀으로 옮기거나 지울 수 있습니다."
                )
            ]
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
                    description: "4. Purchases: Taption's first public release is a paid upfront app. The initial public build does not include a separate in-app ad-removal purchase."
                ),
                (
                    imageName: nil,
                    description: "5. Advertising: The first public release does not show banner, interstitial, rewarded, export-gate, ATT, or ad-consent surfaces."
                ),
                (
                    imageName: nil,
                    description: "6. Permissions: Photo Library, Speech Recognition, and Microphone access are requested only when the related feature is used."
                ),
                (
                    imageName: nil,
                    description: "7. Auto Caption models: Downloaded model resources are local machine-learning resource files stored in the app container. They are not executable code and can be removed from the Auto Caption menu."
                ),
                (
                    imageName: nil,
                    description: "8. Diagnostics: Local debug logs may be stored on device for troubleshooting and are not transmitted by default."
                ),
                (
                    imageName: nil,
                    description: "9. Contact: For privacy-related questions, contact support@taption.app."
                )
            ]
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
                    description: "SwiftVLC and libVLC components may be used for AV1 compatibility conversion before native Apple playback."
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
