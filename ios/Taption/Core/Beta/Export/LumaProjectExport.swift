import CoreGraphics
import CoreText
import Foundation
import UniformTypeIdentifiers
import UIKit
import zlib

enum LumaProjectAction: String, CaseIterable, Equatable, Sendable {
    case addToProject = "add_to_project"
    case newProject = "new_project"
}

enum LumaProjectFileKind: String, Equatable, Sendable {
    case lfarchive
}

struct LumaProjectTrackOption: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let detail: String
    let targetTrackOffset: Int?
    let createsNewTrack: Bool
}

struct LumaProjectTrackPromptState: Equatable, Sendable {
    let projectTitle: String
    let workingProjectURL: URL
    let workingDirectoryURL: URL
    let fileKind: LumaProjectFileKind
    let cueCount: Int
    let options: [LumaProjectTrackOption]
    let suggestedOptionID: String?
}

struct LumaProjectInspectionSummary: Equatable, Sendable {
    let projectTitle: String
    let fileKind: LumaProjectFileKind
    let emptyOverlayTrackOffsets: [Int]
    let occupiedOverlayTrackOffsets: [Int]
}

enum LumaProjectExportError: LocalizedError, Equatable {
    case unsupportedProjectType
    case invalidProject
    case noSubtitles
    case noVideo
    case photoLibraryVideoUnsupported
    case missingTargetTrack
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedProjectType:
            return AppUIStrings.lumaProjectUnsupportedMessage
        case .invalidProject:
            return AppUIStrings.lumaProjectInvalidMessage
        case .noSubtitles:
            return AppUIStrings.lumaProjectNoSubtitleMessage
        case .noVideo:
            return AppUIStrings.lumaProjectNoVideoMessage
        case .photoLibraryVideoUnsupported:
            return AppUIStrings.lumaProjectPhotosUnsupportedMessage
        case .missingTargetTrack:
            return AppUIStrings.lumaProjectNoOverlayTrackMessage
        case .writeFailed(let reason):
            return AppUIStrings.lumaProjectFailed(reason)
        }
    }
}

enum LumaProjectExport {
    nonisolated static let fileExtension = "lfarchive"

    private typealias JSONObject = [String: Any]

    private enum Constants {
        nonisolated static let titleAssetURL = "file://~BUNDLE~/Content/Titles/01%20-%20Standard%20Titles/02-Subtitle.titleData"
        nonisolated static let titleSourceLocationName = "albumTitles"
        nonisolated static let titleAssetID = 3
        nonisolated static let videoTimescale = 600
        nonisolated static let overlayMediaType = 3
    }

    nonisolated static var supportedImportTypes: [UTType] {
        [UTType(filenameExtension: fileExtension) ?? .data]
    }

    nonisolated static func makeTemporaryExportDirectory() throws -> URL {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("TaptionLumaExports", isDirectory: true)
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        let directory = tempRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    nonisolated static func duplicateSelectedProject(
        from sourceURL: URL,
        into directoryURL: URL
    ) throws -> URL {
        guard fileKind(for: sourceURL) == .lfarchive else {
            throw LumaProjectExportError.unsupportedProjectType
        }
        let targetURL = directoryURL.appendingPathComponent(sourceURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: targetURL.path) {
            try FileManager.default.removeItem(at: targetURL)
        }
        try FileManager.default.copyItem(at: sourceURL, to: targetURL)
        return targetURL
    }

    nonisolated static func inspectProject(at projectURL: URL) throws -> LumaProjectInspectionSummary {
        switch fileKind(for: projectURL) {
        case .lfarchive:
            let payload = try loadArchive(from: projectURL)
            let tracks = overlayTracks(in: payload)
            let empty = tracks.filter { ($0["clips"] as? [Any])?.isEmpty != false }
                .compactMap { $0["trackOffset"] as? Int }
                .sorted()
            let occupied = tracks.filter { !(($0["clips"] as? [Any])?.isEmpty ?? true) }
                .compactMap { $0["trackOffset"] as? Int }
                .sorted()
            return LumaProjectInspectionSummary(
                projectTitle: (payload["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "LumaFusion Project",
                fileKind: .lfarchive,
                emptyOverlayTrackOffsets: empty,
                occupiedOverlayTrackOffsets: occupied
            )
        case nil:
            throw LumaProjectExportError.unsupportedProjectType
        }
    }

    nonisolated static func injectSubtitles(
        into workingProjectURL: URL,
        targetTrackOffset: Int?,
        createNewTrackIfNeeded: Bool,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings
    ) throws {
        guard fileKind(for: workingProjectURL) == .lfarchive else {
            throw LumaProjectExportError.unsupportedProjectType
        }
        let cues = normalizedCues(from: subtitles)
        guard !cues.isEmpty else {
            throw LumaProjectExportError.noSubtitles
        }

        var payload = try loadArchive(from: workingProjectURL)
        let namespace = coreDataNamespace(in: payload) ?? UUID().uuidString.uppercased()
        var tracks = (payload["tracks"] as? [JSONObject]) ?? []

        let visualIndices = tracks.indices.filter { (tracks[$0]["trackType"] as? Int) == 0 }
        let overlayIndices = visualIndices.filter { (tracks[$0]["trackOffset"] as? Int ?? 0) > 0 }

        var targetIndex: Int?
        if let targetTrackOffset {
            targetIndex = overlayIndices.first { (tracks[$0]["trackOffset"] as? Int) == targetTrackOffset }
        } else if let firstEmpty = overlayIndices.first(where: { ((tracks[$0]["clips"] as? [Any]) ?? []).isEmpty }) {
            targetIndex = firstEmpty
        }

        if targetIndex == nil, createNewTrackIfNeeded {
            let newTrackOffset = ((overlayIndices.map { tracks[$0]["trackOffset"] as? Int ?? 0 }.max()) ?? 0) + 1
            let newTrack = makeOverlayTrack(
                namespace: namespace,
                trackNumber: nextNumericID(in: payload, entity: "SpryTrack"),
                trackOffset: newTrackOffset
            )
            tracks.append(newTrack)
            targetIndex = tracks.count - 1
        }

        guard let targetIndex else {
            throw LumaProjectExportError.missingTargetTrack
        }

        let projectResolution = projectFrameSize(from: payload)
        let trackOffset = tracks[targetIndex]["trackOffset"] as? Int ?? 1
        let nextClipIDStart = nextNumericID(in: payload, entity: "SpryClip")
        let nextStreamIDStart = nextNumericID(in: payload, entity: "SpryStream")

        var generatedClips: [JSONObject] = []
        var nextClipID = nextClipIDStart
        var nextStreamID = nextStreamIDStart
        for cue in cues {
            generatedClips.append(
                makeSubtitleClip(
                    namespace: namespace,
                    clipNumber: nextClipID,
                    streamNumber: nextStreamID,
                    cue: cue,
                    styleSettings: styleSettings.normalized,
                    renderWidth: projectResolution.width,
                    renderHeight: projectResolution.height
                )
            )
            nextClipID += 1
            nextStreamID += 1
        }

        var targetTrack = tracks[targetIndex]
        targetTrack["clips"] = generatedClips
        tracks[targetIndex] = targetTrack
        payload["tracks"] = tracks
        updateTopLevelProjectMetadata(&payload, namespace: namespace, trackIDs: tracks.compactMap { $0["trackID"] as? String })

        try saveArchive(payload, to: workingProjectURL)
        _ = trackOffset
    }

    nonisolated static func createNewProjectPackage(
        video: FinalCutProjectExportVideo,
        subtitles: [SubtitleSegment],
        styleSettings: SubtitleStyleSettings,
        outputDirectoryURL: URL
    ) throws -> [URL] {
        guard let sourceVideoURL = video.fileURL else {
            throw LumaProjectExportError.noVideo
        }
        let cues = normalizedCues(from: subtitles)
        guard !cues.isEmpty else {
            throw LumaProjectExportError.noSubtitles
        }

        let projectTitle = video.displayName.deletingPathExtensionIfNeeded
        let videoFilename = sourceVideoURL.lastPathComponent

        let namespace = UUID().uuidString.uppercased()
        let payload = makeFreshProjectArchive(
            namespace: namespace,
            projectTitle: projectTitle,
            packagedVideoFilename: videoFilename,
            video: video,
            cues: cues,
            styleSettings: styleSettings.normalized
        )

        let archiveData: Data
        do {
            archiveData = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        } catch {
            throw LumaProjectExportError.writeFailed(error.localizedDescription)
        }

        let archiveEntry = try ZipEntry(name: "\(projectTitle).lfarchive", data: archiveData)
        let videoEntry = try ZipEntry(name: videoFilename, fileURL: sourceVideoURL)

        let packageURL = outputDirectoryURL.appendingPathComponent("\(projectTitle).lfpackage")
        if FileManager.default.fileExists(atPath: packageURL.path) {
            try FileManager.default.removeItem(at: packageURL)
        }

        do {
            try StoreZipCreator.writeZip(entries: [archiveEntry, videoEntry], to: packageURL)
        } catch {
            try? FileManager.default.removeItem(at: packageURL)
            throw LumaProjectExportError.writeFailed(error.localizedDescription)
        }

        return [packageURL]
    }

    private nonisolated static func fileKind(for url: URL) -> LumaProjectFileKind? {
        switch url.pathExtension.lowercased() {
        case fileExtension:
            return .lfarchive
        default:
            return nil
        }
    }

    private nonisolated static func loadArchive(from url: URL) throws -> JSONObject {
        let data = try Data(contentsOf: url)
        let object = try JSONSerialization.jsonObject(with: data)
        guard let payload = object as? JSONObject else {
            throw LumaProjectExportError.invalidProject
        }
        return payload
    }

    private nonisolated static func saveArchive(_ payload: JSONObject, to url: URL) throws {
        do {
            let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: url, options: .atomic)
        } catch {
            throw LumaProjectExportError.writeFailed(error.localizedDescription)
        }
    }

    private nonisolated static func visualTracks(in payload: JSONObject) -> [JSONObject] {
        ((payload["tracks"] as? [JSONObject]) ?? []).filter { ($0["trackType"] as? Int) == 0 }
    }

    private nonisolated static func overlayTracks(in payload: JSONObject) -> [JSONObject] {
        visualTracks(in: payload).filter { ($0["trackOffset"] as? Int ?? 0) > 0 }
    }

    private nonisolated static func projectFrameSize(from payload: JSONObject) -> CGSize {
        if let resolution = payload["resolution"] as? [NSNumber], resolution.count >= 2 {
            return CGSize(width: resolution[0].doubleValue, height: resolution[1].doubleValue)
        }
        return CGSize(width: 1920, height: 1080)
    }

    private nonisolated static func normalizedCues(from subtitles: [SubtitleSegment]) -> [LumaCue] {
        subtitles
            .filter { !$0.isGap }
            .compactMap { segment -> LumaCue? in
                let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !text.isEmpty else { return nil }
                return LumaCue(
                    startSeconds: segment.start,
                    endSeconds: max(segment.end, segment.start + 0.001),
                    text: text
                )
            }
    }

    private nonisolated static func updateTopLevelProjectMetadata(
        _ payload: inout JSONObject,
        namespace: String,
        trackIDs: [String]
    ) {
        var attributes = (payload["attributes"] as? JSONObject) ?? [:]
        attributes["modifiedDate"] = ISO8601DateFormatter().string(from: Date())
        var markers = (attributes["trackMarkers"] as? JSONObject) ?? [:]
        for id in trackIDs {
            markers[id] = []
        }
        attributes["trackMarkers"] = markers
        payload["attributes"] = attributes
    }

    private nonisolated static func coreDataNamespace(in payload: JSONObject) -> String? {
        func inspect(_ value: Any) -> String? {
            switch value {
            case let dict as JSONObject:
                for item in dict.values {
                    if let found = inspect(item) {
                        return found
                    }
                }
            case let array as [Any]:
                for item in array {
                    if let found = inspect(item) {
                        return found
                    }
                }
            case let string as String:
                let prefix = "x-coredata://"
                guard string.hasPrefix(prefix) else { return nil }
                let rest = String(string.dropFirst(prefix.count))
                return rest.split(separator: "/").first.map(String.init)
            default:
                break
            }
            return nil
        }

        return inspect(payload)
    }

    private nonisolated static func nextNumericID(in payload: JSONObject, entity: String) -> Int {
        let pattern = "x-coredata://"
        var maxValue = 0

        func inspect(_ value: Any) {
            switch value {
            case let dict as JSONObject:
                dict.values.forEach(inspect)
            case let array as [Any]:
                array.forEach(inspect)
            case let string as String:
                guard string.contains("/\(entity)/p"), let suffix = string.split(separator: "p").last, let numeric = Int(suffix) else {
                    return
                }
                maxValue = max(maxValue, numeric)
            default:
                break
            }
        }

        inspect(payload)
        return max(maxValue + 1, pattern.isEmpty ? 1 : 1)
    }

    private nonisolated static func makeFreshProjectArchive(
        namespace: String,
        projectTitle: String,
        packagedVideoFilename: String,
        video: FinalCutProjectExportVideo,
        cues: [LumaCue],
        styleSettings: SubtitleStyleSettings
    ) -> JSONObject {
        let durationValue = max(1, Int(round(video.duration * Double(Constants.videoTimescale))))
        let stepValue = max(1, Int(round(Double(Constants.videoTimescale) / max(video.fps, 1))))
        let videoTrackID = "x-coredata://\(namespace)/SpryTrack/p2"
        let overlayTrackID = "x-coredata://\(namespace)/SpryTrack/p3"
        var payload: JSONObject = [
            "attributes": [
                "appVersion": "5.4.4.3486",
                "assetMarkers": [:],
                "colorTag": "00-grey",
                "compositionMarkers": [],
                "createdDate": ISO8601DateFormatter().string(from: Date()),
                "editAppVersion": "5.4.4.3486",
                "exportInfoArray": [],
                "mediaMap": [:],
                "modifiedDate": ISO8601DateFormatter().string(from: Date()),
                "notes": "",
                "pixelsPerSecond": 120,
                "snapDistance": 20,
                "snapping": true,
                "trackMarkers": [
                    "x-coredata://\(namespace)/SpryTrack/p1": [],
                    videoTrackID: [],
                    overlayTrackID: []
                ]
            ],
            "backgroundColor": "0.0 0.0 0.0 1.0",
            "duckEndDuration": timeValue(600, timescale: Constants.videoTimescale),
            "duckEndTime": ["epoch": 0, "flags": 1, "timescale": Constants.videoTimescale, "value": -300],
            "duckStartDuration": timeValue(600, timescale: Constants.videoTimescale),
            "duckStartTime": ["epoch": 0, "flags": 1, "timescale": Constants.videoTimescale, "value": -300],
            "duckThreshold": 0,
            "duckVolume": 0.10000000149011612,
            "duration": timeValue(durationValue, timescale: Constants.videoTimescale),
            "flags": 0,
            "multicamSyncMode": 0,
            "needsCloudMedia": false,
            "primaryVolume": 1,
            "resolution": [video.width, video.height],
            "stepTime": timeValue(stepValue, timescale: Constants.videoTimescale),
            "title": projectTitle,
            "videoColorspace": 0
        ]

        let audioTrack = makeAudioTrack(namespace: namespace)
        let videoClip = makeVideoClip(
            namespace: namespace,
            clipNumber: 1,
            packagedVideoFilename: packagedVideoFilename,
            video: video
        )
        let videoTrack = makeVideoTrack(namespace: namespace, clip: videoClip, stepValue: stepValue)
        let subtitleClips = cues.enumerated().map { index, cue in
            makeSubtitleClip(
                namespace: namespace,
                clipNumber: index + 2,
                streamNumber: index + 3,
                cue: cue,
                styleSettings: styleSettings,
                renderWidth: CGFloat(video.width),
                renderHeight: CGFloat(video.height)
            )
        }
        let overlayTrack = makeOverlayTrack(
            namespace: namespace,
            trackNumber: 3,
            trackOffset: 1,
            clips: subtitleClips
        )
        payload["tracks"] = [audioTrack, videoTrack, overlayTrack]
        return payload
    }

    private nonisolated static func makeAudioTrack(namespace: String) -> JSONObject {
        [
            "attributes": ["notes": ""],
            "audioPitchAlgorithm": "Varispeed",
            "clips": [],
            "colorTag": "00-grey",
            "duration": timeValue(0, timescale: 1),
            "editType": 1,
            "flags": 0,
            "hidden": false,
            "isAnchorTrack": false,
            "languageCode": "",
            "locked": false,
            "stepTime": timeValue(20, timescale: Constants.videoTimescale),
            "title": "",
            "trackID": "x-coredata://\(namespace)/SpryTrack/p1",
            "trackOffset": -1,
            "trackType": 1,
            "trackVolume": 1,
            "visualIndex": 35
        ]
    }

    private nonisolated static func makeVideoTrack(
        namespace: String,
        clip: JSONObject,
        stepValue: Int
    ) -> JSONObject {
        [
            "attributes": ["notes": ""],
            "audioPitchAlgorithm": "Varispeed",
            "clips": [clip],
            "colorTag": "00-grey",
            "duration": timeValue(0, timescale: 1),
            "editType": 1,
            "flags": 0,
            "hidden": false,
            "isAnchorTrack": false,
            "languageCode": "",
            "locked": false,
            "stepTime": timeValue(stepValue, timescale: Constants.videoTimescale),
            "title": "",
            "trackID": "x-coredata://\(namespace)/SpryTrack/p2",
            "trackOffset": 0,
            "trackType": 0,
            "trackVolume": 1,
            "visualIndex": 21
        ]
    }

    private nonisolated static func makeOverlayTrack(
        namespace: String,
        trackNumber: Int,
        trackOffset: Int,
        clips: [JSONObject] = []
    ) -> JSONObject {
        [
            "attributes": ["notes": ""],
            "audioPitchAlgorithm": "Varispeed",
            "clips": clips,
            "colorTag": "00-grey",
            "duration": timeValue(0, timescale: 1),
            "editType": 1,
            "flags": 0,
            "hidden": false,
            "isAnchorTrack": false,
            "languageCode": "",
            "locked": false,
            "stepTime": timeValue(20, timescale: Constants.videoTimescale),
            "title": "",
            "trackID": "x-coredata://\(namespace)/SpryTrack/p\(trackNumber)",
            "trackOffset": trackOffset,
            "trackType": 0,
            "trackVolume": 1,
            "visualIndex": 22 + max(trackOffset - 1, 0)
        ]
    }

    private nonisolated static func makeVideoClip(
        namespace: String,
        clipNumber: Int,
        packagedVideoFilename: String,
        video: FinalCutProjectExportVideo
    ) -> JSONObject {
        let durationValue = max(1, Int(round(video.duration * Double(Constants.videoTimescale))))
        let videoAssetURL = "file://~DOC~/UserMedia/Finder/\(percentEncodedFileComponent(packagedVideoFilename))"
        let title = video.displayName.deletingPathExtensionIfNeeded
        let normalizedFPS = max(video.fps, 1)
        let videoStep = max(1, Int(round(15360.0 / normalizedFPS)))
        let audioStep = max(1, Int(round(Double(Constants.videoTimescale) / normalizedFPS / 2)))

        return [
            "anchorFromClipIDs": [],
            "anchorToSourceTime": ["epoch": 0, "flags": 0, "timescale": 0, "value": 0],
            "assetFlags": 0,
            "assetIsBlank": false,
            "assetMaxDuration": timeValue(max(1, Int(round(video.duration * 15360.0))), timescale: 15360),
            "assetType": 0,
            "assetURL": videoAssetURL,
            "attributes": [
                "assetID": "x-coredata://\(namespace)/SpryAsset/p192",
                "audioSamplerate": 48000,
                "colorTag": "00-grey",
                "flags": 0,
                "naturalSize": [video.width, video.height],
                "notes": "",
                "originalFilename": "",
                "sourceLocationName": "albumUserMedia",
                "sourceObjectID": videoAssetURL,
                "sourceRealPath": "",
                "title": packagedVideoFilename,
                "videoBitrate": 26000
            ],
            "clipID": "x-coredata://\(namespace)/SpryClip/p\(clipNumber)",
            "colorTag": "00-grey",
            "flags": 0,
            "hasNotes": false,
            "localStatus": 3,
            "reverseURL": NSNull(),
            "reversed": false,
            "selected": false,
            "shortMediaA": false,
            "shortMediaB": false,
            "streams": [
                makeVideoStream(
                    namespace: namespace,
                    streamNumber: 1,
                    durationValue: durationValue,
                    originalStepTimescale: 15360,
                    originalStepValue: videoStep,
                    width: video.width,
                    height: video.height,
                    aspect: CGFloat(video.width) / max(CGFloat(video.height), 1)
                ),
                makeAudioStream(
                    namespace: namespace,
                    streamNumber: 2,
                    durationValue: durationValue,
                    originalStepValue: audioStep
                )
            ],
            "title": title,
            "trackDuration": timeValue(durationValue, timescale: Constants.videoTimescale),
            "trackStart": timeValue(0, timescale: Constants.videoTimescale),
            "transitionType": 0,
            "useAudioTrackID": 2,
            "useVideoTrackID": 1
        ]
    }

    private nonisolated static func makeSubtitleClip(
        namespace: String,
        clipNumber: Int,
        streamNumber: Int,
        cue: LumaCue,
        styleSettings: SubtitleStyleSettings,
        renderWidth: CGFloat,
        renderHeight: CGFloat
    ) -> JSONObject {
        let startValue = max(0, Int(round(cue.startSeconds * Double(Constants.videoTimescale))))
        let durationValue = max(1, Int(round(cue.durationSeconds * Double(Constants.videoTimescale))))
        let runtimeTitle = makeRuntimeTitle(
            text: cue.text,
            settings: styleSettings,
            renderWidth: renderWidth,
            renderHeight: renderHeight
        )

        return [
            "anchorFromClipIDs": [],
            "anchorToSourceTime": ["epoch": 0, "flags": 0, "timescale": 0, "value": 0],
            "assetFlags": 0,
            "assetIsBlank": false,
            "assetMaxDuration": timeValue(362800000, timescale: Constants.videoTimescale),
            "assetType": 4,
            "assetURL": Constants.titleAssetURL,
            "attributes": [
                "assetID": "x-coredata://\(namespace)/SpryAsset/p\(Constants.titleAssetID)",
                "audioSamplerate": 48000,
                "colorTag": "00-grey",
                "flags": 0,
                "naturalSize": [Int(renderWidth.rounded()), Int(renderHeight.rounded())],
                "notes": "",
                "originalFilename": "",
                "sourceLocationName": Constants.titleSourceLocationName,
                "sourceObjectID": Constants.titleAssetURL,
                "sourceRealPath": "",
                "title": "02-Subtitle.titleData",
                "videoBitrate": 8000000
            ],
            "clipID": "x-coredata://\(namespace)/SpryClip/p\(clipNumber)",
            "colorTag": "00-grey",
            "flags": 0,
            "hasNotes": false,
            "localStatus": 3,
            "reverseURL": NSNull(),
            "reversed": false,
            "runtimeTitle": runtimeTitle,
            "selected": false,
            "shortMediaA": false,
            "shortMediaB": false,
            "streams": [
                makeOverlayStream(
                    namespace: namespace,
                    streamNumber: streamNumber,
                    durationValue: durationValue,
                    renderWidth: renderWidth,
                    renderHeight: renderHeight
                )
            ],
            "title": cue.label,
            "trackDuration": timeValue(durationValue, timescale: Constants.videoTimescale),
            "trackStart": timeValue(startValue, timescale: Constants.videoTimescale),
            "transitionType": 0,
            "useAudioTrackID": -1,
            "useVideoTrackID": 0
        ]
    }

    private nonisolated static func makeVideoStream(
        namespace: String,
        streamNumber: Int,
        durationValue: Int,
        originalStepTimescale: Int,
        originalStepValue: Int,
        width: Int,
        height: Int,
        aspect: CGFloat
    ) -> JSONObject {
        [
            "assetTrackID": 1,
            "audioFormatID": "none-none-none",
            "effects": [],
            "fullSourceRange": makeSourceRange(durationValue: durationValue),
            "mediaType": 0,
            "originalStepTime": timeValue(originalStepValue, timescale: originalStepTimescale),
            "sourceRange": makeSourceRange(durationValue: durationValue),
            "sourceSpeed": 0,
            "sourceStart": timeValue(0, timescale: 1),
            "streamAttributes": videoStreamAttributes(width: width, height: height, aspect: aspect),
            "streamID": "x-coredata://\(namespace)/SpryStream/p\(streamNumber)"
        ]
    }

    private nonisolated static func makeAudioStream(
        namespace: String,
        streamNumber: Int,
        durationValue: Int,
        originalStepValue: Int
    ) -> JSONObject {
        [
            "assetTrackID": 2,
            "audioFormatID": "AAC-48.0 kHz-Mono",
            "effects": [],
            "fullSourceRange": makeSourceRange(durationValue: durationValue),
            "mediaType": 1,
            "originalStepTime": timeValue(originalStepValue, timescale: Constants.videoTimescale),
            "sourceRange": makeSourceRange(durationValue: durationValue),
            "sourceSpeed": 0,
            "sourceStart": timeValue(0, timescale: 1),
            "streamAttributes": [
                "audioDuck": scalarValue(0, type: 1),
                "audioFill": scalarValue(0, type: 1),
                "audioPan": scalarValue(0, type: 2),
                "audioVolume": scalarValue(1, type: 2),
                "speed": scalarValue(1, type: 2)
            ],
            "streamID": "x-coredata://\(namespace)/SpryStream/p\(streamNumber)"
        ]
    }

    private nonisolated static func makeOverlayStream(
        namespace: String,
        streamNumber: Int,
        durationValue: Int,
        renderWidth: CGFloat,
        renderHeight: CGFloat
    ) -> JSONObject {
        [
            "assetTrackID": 0,
            "audioFormatID": "none-none-none",
            "effects": [],
            "fullSourceRange": makeSourceRange(durationValue: durationValue),
            "mediaType": Constants.overlayMediaType,
            "originalStepTime": timeValue(20, timescale: Constants.videoTimescale),
            "sourceRange": makeSourceRange(durationValue: durationValue),
            "sourceSpeed": 0,
            "sourceStart": timeValue(0, timescale: 1),
            "streamAttributes": videoStreamAttributes(
                width: Int(renderWidth.rounded()),
                height: Int(renderHeight.rounded()),
                aspect: renderWidth / max(renderHeight, 1)
            ),
            "streamID": "x-coredata://\(namespace)/SpryStream/p\(streamNumber)"
        ]
    }

    nonisolated struct RuntimeTitleLayoutSnapshot: Equatable, Sendable {
        let backgroundRect: CGRect
        let contentRect: CGRect
        let backgroundAutoSizeForText: Bool
        let textRunBackgroundColor: String
    }

    private struct RuntimeTitleLayout {
        let normalizedSettings: SubtitleStyleSettings
        let fontSize: CGFloat
        let lineSpacing: CGFloat
        let borderWidth: CGFloat
        let paragraphAlignment: Int
        let backgroundCornerRadius: CGFloat
        let backgroundRect: CGRect
        let contentRect: CGRect
    }

    private nonisolated static func makeRuntimeTitleLayout(
        text: String,
        settings: SubtitleStyleSettings,
        renderWidth: CGFloat,
        renderHeight: CGFloat
    ) -> RuntimeTitleLayout {
        let normalized = settings.normalized
        let baseFontSize: Int = Int((Double(normalized.fontSize) * 1.3333333).rounded())
        let baseVerticalOffset: Int = normalized.verticalOffset + 44
        let baseBackgroundMargin: Int = Int((Double(normalized.backgroundMargin) * 4.6).rounded())
        let baseBackgroundCornerRadius: Int = Int((Double(normalized.backgroundCornerRadius) * 1.8).rounded())

        let fontSize = SubtitleOverlayPresentationMetrics.fontSize(
            baseFontSize: baseFontSize,
            containerWidth: renderWidth,
            containerHeight: renderHeight
        )
        let lineSpacing = SubtitleOverlayPresentationMetrics.lineSpacing(
            baseLineSpacing: normalized.lineSpacing,
            containerWidth: renderWidth,
            containerHeight: renderHeight
        )
        let borderWidth = SubtitleOverlayPresentationMetrics.borderWidth(
            baseBorderWidth: normalized.borderWidth,
            containerWidth: renderWidth,
            containerHeight: renderHeight
        )
        let backgroundMargin = normalized.isBackgroundEnabled
            ? SubtitleOverlayPresentationMetrics.backgroundMargin(
                baseMargin: baseBackgroundMargin,
                containerWidth: renderWidth,
                containerHeight: renderHeight
            )
            : CGFloat(0)
        let backgroundCornerRadius = SubtitleOverlayPresentationMetrics.backgroundCornerRadius(
            baseCornerRadius: baseBackgroundCornerRadius,
            containerWidth: renderWidth,
            containerHeight: renderHeight
        )
        let backgroundExtraWidth = normalized.backgroundWidthMode == .manual
            ? SubtitleOverlayPresentationMetrics.manualBackgroundExtraWidth(
                baseWidth: normalized.backgroundWidth,
                containerWidth: renderWidth,
                containerHeight: renderHeight
            )
            : 0
        let fitBackgroundWidth = normalized.backgroundWidthMode == .fit
            ? (normalized.backgroundFitFraction ?? 0.5) * renderWidth
            : nil
        let paragraphAlignment = paragraphAlignmentValue(for: normalized.alignment)
        let measured = measureText(
            text,
            fontName: resolvedLumaFontName(for: normalized),
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            maxWidth: renderWidth * 0.92
        )
        let contentWidth = min(renderWidth * 0.92, max(24, measured.width))
        let contentHeight = max(24, measured.height)
        let contentX: CGFloat
        if fitBackgroundWidth != nil {
            contentX = max(0, (renderWidth - contentWidth) / 2)
        } else {
            switch normalized.alignment {
            case .left:
                contentX = SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                    containerWidth: renderWidth,
                    containerHeight: renderHeight
                )
            case .right:
                contentX = renderWidth - contentWidth - SubtitleOverlayPresentationMetrics.textHorizontalMargin(
                    containerWidth: renderWidth,
                    containerHeight: renderHeight
                )
            case .center:
                contentX = max(0, (renderWidth - contentWidth) / 2)
            }
        }
        let contentY = SubtitleOverlayPresentationMetrics.bottomAlignedTextOriginY(
            renderHeight: renderHeight,
            textHeight: contentHeight,
            backgroundMargin: backgroundMargin,
            verticalOffset: SubtitleOverlayPresentationMetrics.verticalOffset(
                baseOffset: baseVerticalOffset,
                containerWidth: renderWidth,
                containerHeight: renderHeight
            )
        ) as CGFloat
        let marginY = max(4, backgroundMargin / 2)
        let backgroundRect: CGRect
        if let fitBackgroundWidth {
            let bgX: CGFloat = max(0, (renderWidth - fitBackgroundWidth) / 2)
            let bgY: CGFloat = max(0, contentY - marginY)
            let bgW: CGFloat = min(renderWidth, fitBackgroundWidth)
            let bgH: CGFloat = min(renderHeight, contentHeight + marginY * 2)
            backgroundRect = CGRect(x: bgX, y: bgY, width: bgW, height: bgH).integral
        } else {
            let backgroundMinX: CGFloat = max(0, contentX - backgroundMargin - backgroundExtraWidth / 2)
            let backgroundMaxX: CGFloat = min(renderWidth, contentX + contentWidth + backgroundMargin + backgroundExtraWidth / 2)
            let bgY: CGFloat = max(0, contentY - marginY)
            let bgW: CGFloat = max(0, backgroundMaxX - backgroundMinX)
            let bgH: CGFloat = min(renderHeight, contentHeight + marginY * 2)
            backgroundRect = CGRect(x: backgroundMinX, y: bgY, width: bgW, height: bgH).integral
        }
        let contentRect = CGRect(
            x: contentX.rounded(FloatingPointRoundingRule.down),
            y: contentY.rounded(FloatingPointRoundingRule.down),
            width: contentWidth.rounded(FloatingPointRoundingRule.up),
            height: contentHeight.rounded(FloatingPointRoundingRule.up)
        )

        return RuntimeTitleLayout(
            normalizedSettings: normalized,
            fontSize: fontSize,
            lineSpacing: lineSpacing,
            borderWidth: borderWidth,
            paragraphAlignment: paragraphAlignment,
            backgroundCornerRadius: backgroundCornerRadius,
            backgroundRect: backgroundRect,
            contentRect: contentRect
        )
    }

    private nonisolated static func runtimeTextRunBackgroundColor(
        for settings: SubtitleStyleSettings
    ) -> String {
        let normalized = settings.normalized
        guard normalized.isBackgroundEnabled else {
            return rgbaString("#000000", alpha: 0.0)
        }

        return rgbaString(
            normalized.backgroundColorHex,
            alpha: Double(normalized.backgroundOpacityPercent) / 100.0
        )
    }

    nonisolated static func runtimeTitleLayoutSnapshot(
        text: String,
        settings: SubtitleStyleSettings,
        renderWidth: CGFloat,
        renderHeight: CGFloat
    ) -> RuntimeTitleLayoutSnapshot {
        let layout = makeRuntimeTitleLayout(
            text: text,
            settings: settings,
            renderWidth: renderWidth,
            renderHeight: renderHeight
        )
        return RuntimeTitleLayoutSnapshot(
            backgroundRect: layout.backgroundRect,
            contentRect: layout.contentRect,
            backgroundAutoSizeForText: false,
            textRunBackgroundColor: runtimeTextRunBackgroundColor(for: settings)
        )
    }

    private nonisolated static func makeRuntimeTitle(
        text: String,
        settings: SubtitleStyleSettings,
        renderWidth: CGFloat,
        renderHeight: CGFloat
    ) -> JSONObject {
        let layout = makeRuntimeTitleLayout(
            text: text,
            settings: settings,
            renderWidth: renderWidth,
            renderHeight: renderHeight
        )

        let backgroundLayer: JSONObject = [
            "anchor": pointParameter([0.5, 0.5]),
            "autoSizeForText": false,
            "flags": 2,
            "hidden": !layout.normalizedSettings.isBackgroundEnabled,
            "imageURL": NSNull(),
            "keepAspectRatioForShape": false,
            "layerID": UUID().uuidString.uppercased(),
            "layerOpacity": layout.normalizedSettings.isBackgroundEnabled ? Double(layout.normalizedSettings.backgroundOpacityPercent) / 100.0 : 0.0,
            "layerRect": [
                [layout.backgroundRect.origin.x, layout.backgroundRect.origin.y],
                [layout.backgroundRect.width, layout.backgroundRect.height]
            ],
            "layerRotation": 0,
            "linkURL": NSNull(),
            "opacity": scalarValue(1, type: 2),
            "rotation": scalarValue(0, type: 2),
            "scale": pointValue([1, 1], type: 14),
            "shadowAttributes": [
                "shadowBlurRadius": 0,
                "shadowColor": "0.0 0.0 0.0 0.5",
                "shadowOffset": [5.497787143782138, 0]
            ],
            "shapeAttributes": [
                "runs": [[
                    "attributes": [
                        "foregroundColor": rgbaString(layout.normalizedSettings.backgroundColorHex, alpha: 1),
                        "strokeWidth": 0
                    ],
                    "length": 5,
                    "start": 0
                ]],
                "string": "shape"
            ],
            "shapeFrameAspect": 1,
            "shapePath": [
                "elements": roundedRectElements(
                    radius: layout.backgroundCornerRadius,
                    width: layout.backgroundRect.width,
                    height: layout.backgroundRect.height
                ),
                "properties": [
                    "flatness": 0.6,
                    "lineCapStyle": 0,
                    "lineJoinStyle": 0,
                    "lineWidth": 1,
                    "miterLimit": 10,
                    "usesEvenOddFillRule": false
                ]
            ],
            "text": ["string": NSNull()],
            "translation": translationParameter(),
            "type": 0,
            "verticalTextAlignment": 1
        ]

        let textLayer: JSONObject = [
            "anchor": pointParameter([0.5, 0.5]),
            "autoSizeForText": false,
            "flags": 2,
            "hidden": false,
            "imageURL": NSNull(),
            "keepAspectRatioForShape": false,
            "layerID": UUID().uuidString.uppercased(),
            "layerOpacity": 1,
            "layerRect": [
                [layout.contentRect.origin.x, layout.contentRect.origin.y],
                [layout.contentRect.width, layout.contentRect.height]
            ],
            "layerRotation": 0,
            "linkURL": NSNull(),
            "opacity": scalarValue(1, type: 2),
            "rotation": scalarValue(0, type: 2),
            "scale": pointValue([1, 1], type: 14),
            "shadowAttributes": [
                "shadowBlurRadius": 0,
                "shadowColor": "0.000000 0.000000 0.000000 0.000000",
                "shadowOffset": [9.0, 9.0]
            ],
            "shapeAttributes": [
                "runs": [[
                    "attributes": [
                        "font": [
                            "fontName": "ArialMT",
                            "pointSize": layout.fontSize * 1.4
                        ],
                        "foregroundColor": "1.0 1.0 1.0 1.0",
                        "paragraphStyle": paragraphStyle(alignment: layout.paragraphAlignment, lineSpacing: 0),
                        "strokeColor": "0.0 0.0 0.0 1.0",
                        "strokeWidth": 0
                    ],
                    "length": 5,
                    "start": 0
                ]],
                "string": "shape"
            ],
            "shapeFrameAspect": 1,
            "shapePath": ["properties": NSNull()],
            "text": [
                "runs": [[
                    "attributes": [
                        "font": [
                            "fontName": resolvedLumaFontName(for: layout.normalizedSettings),
                            "pointSize": layout.fontSize
                        ],
                        "foregroundColor": rgbaString(layout.normalizedSettings.textColorHex, alpha: 1),
                        "paragraphStyle": paragraphStyle(alignment: layout.paragraphAlignment, lineSpacing: layout.lineSpacing),
                        "strokeColor": rgbaString(layout.normalizedSettings.borderColorHex, alpha: 1),
                        "strokeWidth": layout.borderWidth > 0 ? -layout.borderWidth : 0,
                        "backgroundColor": runtimeTextRunBackgroundColor(for: layout.normalizedSettings)
                    ],
                    "length": text.count,
                    "start": 0
                ]],
                "string": text
            ],
            "translation": translationParameter(),
            "type": 1,
            "verticalTextAlignment": 1
        ]

        return [
            "fileArray": [],
            "frameSize": [renderWidth, renderHeight],
            "layers": [backgroundLayer, textLayer]
        ]
    }

    private nonisolated static func measureText(
        _ text: String,
        fontName: String,
        fontSize: CGFloat,
        lineSpacing: CGFloat,
        maxWidth: CGFloat
    ) -> CGSize {
        let font = makeFont(fontName: fontName, size: fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = lineSpacing
        let attributed = NSAttributedString(
            string: text,
            attributes: [
                .font: font,
                .paragraphStyle: paragraph
            ]
        )
        let rect = attributed.boundingRect(
            with: CGSize(width: max(24, maxWidth), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        ).integral
        return CGSize(width: max(24, rect.width), height: max(fontSize, rect.height))
    }

    private nonisolated static func makeFont(fontName: String, size: CGFloat) -> UIFont {
        if let custom = UIFont(name: fontName, size: size) {
            return custom
        }
        return UIFont.systemFont(ofSize: size, weight: .bold)
    }

    private nonisolated static func resolvedLumaFontName(for settings: SubtitleStyleSettings) -> String {
        switch settings.fontFamily {
        case "Apple SD Gothic Neo":
            return settings.isBold ? "AppleSDGothicNeo-Bold" : "AppleSDGothicNeo-Regular"
        case "Helvetica Neue":
            return settings.isBold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        case "Avenir Next":
            return settings.isBold ? "AvenirNext-Bold" : "AvenirNext-Regular"
        case "Courier New":
            return settings.isBold ? "CourierNewPS-BoldMT" : "CourierNewPSMT"
        case "System":
            return settings.isBold ? "HelveticaNeue-Bold" : "HelveticaNeue"
        default:
            return settings.isBold ? settings.fontFamily.replacingOccurrences(of: " ", with: "") + "-Bold" : settings.fontFamily.replacingOccurrences(of: " ", with: "")
        }
    }

    private nonisolated static func videoStreamAttributes(width: Int, height: Int, aspect: CGFloat) -> JSONObject {
        [
            "speed": scalarValue(1, type: 2),
            "videoAlpha": scalarValue(1, type: 2),
            "videoAnchor": translationParameter(),
            "videoAspect": scalarValue(aspect, type: 2),
            "videoBlendMode": scalarValue(0, type: 1),
            "videoCrop": [
                "conversionType": 11,
                "identityValue": NSNull(),
                "keyframes": [],
                "value": [
                    "type": 9,
                    "value": [[0, 0], [1, 1]]
                ]
            ],
            "videoCropCorner": scalarValue(0, type: 2, conversionType: 1),
            "videoCropInverted": boolValue(false),
            "videoCropSoftness": scalarValue(0, type: 2, conversionType: 1),
            "videoFitMode": scalarValue(1, type: 1),
            "videoFlipH": boolValue(false),
            "videoFlipV": boolValue(false),
            "videoONSize": [
                "conversionType": 0,
                "identityValue": NSNull(),
                "keyframes": [],
                "value": [
                    "type": 4,
                    "value": [width, height]
                ]
            ],
            "videoOrientation": scalarValue(0, type: 2),
            "videoRotation": scalarValue(0, type: 2),
            "videoScale": pointValue([1, 1], type: 14),
            "videoTransformRotation": scalarValue(0, type: 2, conversionType: 5),
            "videoTranslation": translationParameter()
        ]
    }

    private nonisolated static func timeValue(_ value: Int, timescale: Int) -> JSONObject {
        [
            "epoch": 0,
            "flags": 1,
            "timescale": timescale,
            "value": value
        ]
    }

    private nonisolated static func makeSourceRange(durationValue: Int) -> JSONObject {
        [
            "duration": timeValue(durationValue, timescale: Constants.videoTimescale),
            "start": timeValue(0, timescale: 1)
        ]
    }

    private nonisolated static func scalarValue(
        _ value: Any,
        type: Int,
        conversionType: Int = 0
    ) -> JSONObject {
        [
            "conversionType": conversionType,
            "identityValue": NSNull(),
            "keyframes": [],
            "value": [
                "type": type,
                "value": value
            ]
        ]
    }

    private nonisolated static func boolValue(_ value: Bool) -> JSONObject {
        scalarValue(value, type: 0)
    }

    private nonisolated static func pointValue(_ value: [CGFloat], type: Int) -> JSONObject {
        [
            "conversionType": 0,
            "identityValue": NSNull(),
            "keyframes": [],
            "value": [
                "type": type,
                "value": value
            ]
        ]
    }

    private nonisolated static func translationParameter() -> JSONObject {
        [
            "conversionType": 0,
            "identityValue": NSNull(),
            "keyframes": [],
            "value": [
                "type": 13,
                "value": [
                    "path": [
                        ["interpolation": 0, "type": 2, "value": [0, 0]],
                        ["interpolation": 0, "type": 3, "value": [0, 0]]
                    ],
                    "point": [0, 0]
                ]
            ]
        ]
    }

    private nonisolated static func pointParameter(_ point: [CGFloat]) -> JSONObject {
        [
            "conversionType": 0,
            "identityValue": NSNull(),
            "keyframes": [],
            "value": [
                "type": 14,
                "value": point
            ]
        ]
    }

    private nonisolated static func paragraphAlignmentValue(for alignment: SubtitleStyleAlignment) -> Int {
        switch alignment {
        case .left: return 0
        case .center: return 1
        case .right: return 2
        }
    }

    private nonisolated static func paragraphStyle(alignment: Int, lineSpacing: CGFloat) -> JSONObject {
        [
            "alignment": alignment,
            "baseWritingDirection": 0,
            "firstLineHeadIndent": 0,
            "headIndent": 0,
            "hyphenationFactor": 0,
            "lineBreakMode": 0,
            "lineBreakStrategy": 0,
            "lineHeightMultiple": 1,
            "lineSpacing": lineSpacing,
            "maximumLineHeight": 0,
            "minimumLineHeight": 0,
            "paragraphSpacing": 0,
            "paragraphSpacingBefore": 0,
            "tailIndent": 0
        ]
    }

    private nonisolated static func roundedRectElements(radius: CGFloat, width: CGFloat, height: CGFloat) -> [[String: Any]] {
        let r = max(0, min(radius, min(width, height) / 2))
        let x1 = max(0, width - r)
        let y1 = max(0, height - r)
        return [
            ["type": "moveTo", "x": r, "y": 0],
            ["type": "lineTo", "x": x1, "y": 0],
            ["type": "cubeCurveTo", "x": width, "y": r, "x1": x1 + r * 0.45, "y1": 0, "x2": width, "y2": r * 0.45],
            ["type": "lineTo", "x": width, "y": y1],
            ["type": "cubeCurveTo", "x": x1, "y": height, "x1": width, "y1": y1 + r * 0.45, "x2": x1 + r * 0.45, "y2": height],
            ["type": "lineTo", "x": r, "y": height],
            ["type": "cubeCurveTo", "x": 0, "y": y1, "x1": r * 0.45, "y1": height, "x2": 0, "y2": y1 + r * 0.45],
            ["type": "lineTo", "x": 0, "y": r],
            ["type": "cubeCurveTo", "x": r, "y": 0, "x1": 0, "y1": r * 0.45, "x2": r * 0.45, "y2": 0],
            ["type": "closePath"]
        ]
    }

    private nonisolated static func rgbaString(_ hex: String, alpha: CGFloat) -> String {
        let normalized = SubtitleStyleSettings.normalizedHex(hex, fallback: "#FFFFFF")
        let raw = String(normalized.dropFirst())
        guard raw.count == 6,
              let value = Int(raw, radix: 16) else {
            return String(format: "1.000000 1.000000 1.000000 %.6f", alpha)
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return String(format: "%.6f %.6f %.6f %.6f", r, g, b, Double(alpha))
    }

    private nonisolated static func percentEncodedFileComponent(_ filename: String) -> String {
        filename.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? filename
    }
}

private struct LumaCue: Equatable, Sendable {
    let startSeconds: TimeInterval
    let endSeconds: TimeInterval
    let text: String

    nonisolated var durationSeconds: TimeInterval {
        max(0.001, endSeconds - startSeconds)
    }

    nonisolated var label: String {
        text.split(whereSeparator: \.isNewline).first?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty?.prefix(80).description ?? "Subtitle"
    }
}

private extension String {
    nonisolated var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    nonisolated var deletingPathExtensionIfNeeded: String {
        (self as NSString).deletingPathExtension
    }
}

private enum ZipPayload: Sendable {
    case data(Data)
    case file(URL)
}

private struct ZipEntry: Sendable {
    let name: String
    let payload: ZipPayload
    let size: UInt32
    let time: UInt16
    let date: UInt16
    let crc: UInt32
    
    nonisolated init(name: String, data: Data) throws {
        guard data.count <= Int(UInt32.max) else {
            throw LumaProjectExportError.writeFailed("Luma package entries over 4 GB are not supported yet.")
        }
        self.name = name
        self.payload = .data(data)
        self.size = UInt32(data.count)
        let stamp = ZipTimestamp()
        self.time = stamp.time
        self.date = stamp.date
        self.crc = Self.crc32(for: data)
    }

    nonisolated init(name: String, fileURL: URL) throws {
        let checksum = try Self.crc32AndSize(for: fileURL)
        self.name = name
        self.payload = .file(fileURL)
        self.size = checksum.size
        let stamp = ZipTimestamp()
        self.time = stamp.time
        self.date = stamp.date
        self.crc = checksum.crc
    }

    private nonisolated static func crc32(for data: Data) -> UInt32 {
        data.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> UInt32 in
            guard let baseAddress = ptr.baseAddress, !data.isEmpty else {
                return 0
            }
            return UInt32(zlib.crc32(0, baseAddress.assumingMemoryBound(to: UInt8.self), uInt(data.count)))
        }
    }

    private nonisolated static func crc32AndSize(for fileURL: URL) throws -> (crc: UInt32, size: UInt32) {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }

        var crcValue: UInt32 = 0
        var totalSize: UInt64 = 0
        while true {
            let chunk = try handle.read(upToCount: StoreZipCreator.chunkSize) ?? Data()
            if chunk.isEmpty {
                break
            }

            totalSize += UInt64(chunk.count)
            guard totalSize <= UInt64(UInt32.max) else {
                throw LumaProjectExportError.writeFailed("Luma package entries over 4 GB are not supported yet.")
            }
            crcValue = chunk.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> UInt32 in
                guard let baseAddress = ptr.baseAddress else {
                    return crcValue
                }
                return UInt32(zlib.crc32(uLong(crcValue), baseAddress.assumingMemoryBound(to: UInt8.self), uInt(chunk.count)))
            }
        }

        return (crcValue, UInt32(totalSize))
    }
}

private struct ZipTimestamp: Sendable {
    let time: UInt16
    let date: UInt16

    nonisolated init(date sourceDate: Date = Date()) {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: sourceDate)
        let month = calendar.component(.month, from: sourceDate)
        let day = calendar.component(.day, from: sourceDate)
        let hour = calendar.component(.hour, from: sourceDate)
        let minute = calendar.component(.minute, from: sourceDate)
        let second = calendar.component(.second, from: sourceDate)

        let zipYear = max(0, year - 1980) & 0x7F
        self.date = UInt16((zipYear << 9) | (month << 5) | day)
        self.time = UInt16((hour << 11) | (minute << 5) | (second / 2))
    }
}

private struct StoreZipCreator {
    nonisolated static let chunkSize = 1024 * 1024

    private struct CentralDirectoryEntry {
        let entry: ZipEntry
        let nameData: Data
        let localHeaderOffset: UInt32
    }

    nonisolated static func writeZip(entries: [ZipEntry], to url: URL) throws {
        guard entries.count <= Int(UInt16.max) else {
            throw LumaProjectExportError.writeFailed("Luma package contains too many entries.")
        }
        guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
            throw LumaProjectExportError.writeFailed("Unable to create Luma package file.")
        }

        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }

        var currentOffset: UInt64 = 0
        var centralEntries: [CentralDirectoryEntry] = []
        for entry in entries {
            guard currentOffset <= UInt64(UInt32.max) else {
                throw LumaProjectExportError.writeFailed("Luma package is too large for the current ZIP writer.")
            }
            let nameData = try zipNameData(for: entry.name)
            let localHeaderOffset = UInt32(currentOffset)
            try writeLocalHeader(entry: entry, nameData: nameData, to: handle, currentOffset: &currentOffset)
            let writtenSize = try writePayload(entry.payload, to: handle, currentOffset: &currentOffset)
            guard writtenSize == UInt64(entry.size) else {
                throw LumaProjectExportError.writeFailed("Luma package source changed while writing.")
            }
            centralEntries.append(CentralDirectoryEntry(
                entry: entry,
                nameData: nameData,
                localHeaderOffset: localHeaderOffset
            ))
        }

        guard currentOffset <= UInt64(UInt32.max) else {
            throw LumaProjectExportError.writeFailed("Luma package is too large for the current ZIP writer.")
        }
        let centralDirectoryOffset = UInt32(currentOffset)
        for centralEntry in centralEntries {
            try writeCentralDirectoryHeader(centralEntry, to: handle, currentOffset: &currentOffset)
        }

        let centralDirectorySize = currentOffset - UInt64(centralDirectoryOffset)
        guard centralDirectorySize <= UInt64(UInt32.max) else {
            throw LumaProjectExportError.writeFailed("Luma package central directory is too large.")
        }
        try writeEndOfCentralDirectory(
            recordCount: UInt16(entries.count),
            centralDirectorySize: UInt32(centralDirectorySize),
            centralDirectoryOffset: centralDirectoryOffset,
            to: handle,
            currentOffset: &currentOffset
        )
    }

    private nonisolated static func writeLocalHeader(
        entry: ZipEntry,
        nameData: Data,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        try write(UInt32(0x04034B50), to: handle, currentOffset: &currentOffset)
        try write(UInt16(10), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(entry.time, to: handle, currentOffset: &currentOffset)
        try write(entry.date, to: handle, currentOffset: &currentOffset)
        try write(entry.crc, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(UInt16(nameData.count), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(nameData, to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func writeCentralDirectoryHeader(
        _ centralEntry: CentralDirectoryEntry,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        let entry = centralEntry.entry
        try write(UInt32(0x02014B50), to: handle, currentOffset: &currentOffset)
        try write(UInt16(20), to: handle, currentOffset: &currentOffset)
        try write(UInt16(10), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(entry.time, to: handle, currentOffset: &currentOffset)
        try write(entry.date, to: handle, currentOffset: &currentOffset)
        try write(entry.crc, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(entry.size, to: handle, currentOffset: &currentOffset)
        try write(UInt16(centralEntry.nameData.count), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt32(0), to: handle, currentOffset: &currentOffset)
        try write(centralEntry.localHeaderOffset, to: handle, currentOffset: &currentOffset)
        try write(centralEntry.nameData, to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func writeEndOfCentralDirectory(
        recordCount: UInt16,
        centralDirectorySize: UInt32,
        centralDirectoryOffset: UInt32,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        try write(UInt32(0x06054B50), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
        try write(recordCount, to: handle, currentOffset: &currentOffset)
        try write(recordCount, to: handle, currentOffset: &currentOffset)
        try write(centralDirectorySize, to: handle, currentOffset: &currentOffset)
        try write(centralDirectoryOffset, to: handle, currentOffset: &currentOffset)
        try write(UInt16(0), to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func writePayload(
        _ payload: ZipPayload,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws -> UInt64 {
        var writtenSize: UInt64 = 0
        switch payload {
        case .data(let data):
            try write(data, to: handle, currentOffset: &currentOffset)
            writtenSize += UInt64(data.count)
        case .file(let url):
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            while true {
                let chunk = try input.read(upToCount: chunkSize) ?? Data()
                if chunk.isEmpty {
                    break
                }
                try write(chunk, to: handle, currentOffset: &currentOffset)
                writtenSize += UInt64(chunk.count)
            }
        }
        return writtenSize
    }

    private nonisolated static func zipNameData(for name: String) throws -> Data {
        guard let nameData = name.data(using: .utf8), nameData.count <= Int(UInt16.max) else {
            throw LumaProjectExportError.writeFailed("Luma package entry name is too long.")
        }
        return nameData
    }

    private nonisolated static func write<T: FixedWidthInteger>(
        _ value: T,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        var littleEndian = value.littleEndian
        let data = withUnsafeBytes(of: &littleEndian) { Data($0) }
        try write(data, to: handle, currentOffset: &currentOffset)
    }

    private nonisolated static func write(
        _ data: Data,
        to handle: FileHandle,
        currentOffset: inout UInt64
    ) throws {
        try handle.write(contentsOf: data)
        currentOffset += UInt64(data.count)
    }
}
