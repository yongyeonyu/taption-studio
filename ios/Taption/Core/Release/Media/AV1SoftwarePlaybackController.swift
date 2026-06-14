import Foundation
import SwiftVLC
import UIKit
import SwiftUI
import ObjectiveC

typealias AV1SoftwarePlaybackLogHandler = @Sendable (String, [String: AutomationLogValue]) -> Void

@MainActor
final class AV1SoftwarePlaybackController {
    private static let pausedFirstFrameWarmUpTimeoutNanoseconds: UInt64 = 800_000_000

    private(set) var player: SwiftVLC.Player?
    private(set) var sourceURL: URL?
    private(set) var localSourceURL: URL?
    private var pausedFirstFrameWarmUpTask: Task<Void, Never>?
    private var pendingSeekTask: Task<Void, Never>?
    private var isPerformingSeek = false
    private var pendingSeekTarget: (time: TimeInterval, exact: Bool, renderPausedFrame: Bool, log: AV1SoftwarePlaybackLogHandler)?

    var isActive: Bool {
        player != nil && sourceURL != nil
    }

    func configureIfNeeded(
        metadata: VideoFileMetadata,
        sourceURL: URL?,
        sourceName: String,
        currentTime: TimeInterval,
        isPlaying: Bool,
        log: @escaping AV1SoftwarePlaybackLogHandler
    ) -> SwiftVLC.Player? {
        guard VideoPlaybackCodecRegistration.isAV1CodecLabel(metadata.details.codec),
              let sourceURL else {
            return clear()
        }

        guard self.sourceURL != sourceURL || player == nil else {
            return player
        }

        clear()

        // Copy sourceURL to a local container temp directory so SwiftVLC (libVLC C thread) can read it directly under sandbox
        let fileManager = FileManager.default
        let localDirectory = TaptionTemporaryWorkspace.videoCompatibilityDirectory()
        let localURL: URL
        do {
            try TaptionTemporaryWorkspace.ensureDirectory(localDirectory)
            let tempFileName = "av1_playback_\(UUID().uuidString).mp4"
            localURL = localDirectory.appendingPathComponent(tempFileName)
            
            let isAccessing = sourceURL.startAccessingSecurityScopedResource()
            if fileManager.fileExists(atPath: localURL.path) {
                try? fileManager.removeItem(at: localURL)
            }
            try fileManager.copyItem(at: sourceURL, to: localURL)
            if isAccessing {
                sourceURL.stopAccessingSecurityScopedResource()
            }
            self.localSourceURL = localURL
        } catch {
            log(
                "av1_software_playback_enabled",
                [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "reason": .string("Copy failed: \(error)"),
                    "status": .string("failed")
                ]
            )
            return clear()
        }

        let softwarePlayer = SwiftVLC.Player()
        _ = softwarePlayer.persistentVideoView // Pre-warm the persistent view hierarchy
        do {
            let media = try SwiftVLC.Media(url: localURL)
            softwarePlayer.load(media)
            try softwarePlayer.setAudioVolume(.muted)
            self.sourceURL = sourceURL
            player = softwarePlayer
            seek(to: currentTime, exact: true, renderPausedFrame: !isPlaying, debounce: false, log: log)
            if isPlaying {
                _ = sync(playing: true, log: log)
            } else {
                startPausedFirstFrameWarmUp(
                    player: softwarePlayer,
                    sourceURL: localURL,
                    targetTime: currentTime,
                    log: log
                )
            }
            log(
                "av1_software_playback_enabled",
                [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "hardware_av1": .bool(VideoPlaybackCodecRegistration.supportsHardwareAV1Decode()),
                    "status": .string("ok")
                ]
            )
        } catch {
            clear()
            log(
                "av1_software_playback_enabled",
                [
                    "codec": .string(metadata.details.codec ?? "unknown"),
                    "filename": .string(sourceName),
                    "reason": .string(String(describing: error)),
                    "status": .string("failed")
                ]
            )
        }

        return player
    }

    @discardableResult
    func clear() -> SwiftVLC.Player? {
        pausedFirstFrameWarmUpTask?.cancel()
        pausedFirstFrameWarmUpTask = nil
        pendingSeekTask?.cancel()
        pendingSeekTask = nil
        isPerformingSeek = false
        pendingSeekTarget = nil
        player?.stop()
        player = nil
        sourceURL = nil
        
        if let localURL = localSourceURL {
            try? FileManager.default.removeItem(at: localURL)
            localSourceURL = nil
        }
        
        return nil
    }

    func sync(
        playing: Bool,
        log: AV1SoftwarePlaybackLogHandler
    ) -> SwiftVLC.Player? {
        guard let softwarePlayer = player else { return nil }

        do {
            if playing {
                pausedFirstFrameWarmUpTask?.cancel()
                pausedFirstFrameWarmUpTask = nil
            }
            try softwarePlayer.setAudioVolume(.muted)
            if playing {
                if softwarePlayer.currentMedia == nil, let localURL = localSourceURL ?? sourceURL {
                    try softwarePlayer.play(url: localURL)
                } else {
                    try softwarePlayer.play()
                }
            } else {
                softwarePlayer.pause()
            }
        } catch {
            log(
                "av1_software_playback_sync_failed",
                [
                    "is_playing": .bool(playing),
                    "reason": .string(String(describing: error))
                ]
            )
        }

        return player
    }

    private func startPausedFirstFrameWarmUp(
        player softwarePlayer: SwiftVLC.Player,
        sourceURL: URL,
        targetTime: TimeInterval,
        log: @escaping AV1SoftwarePlaybackLogHandler
    ) {
        pausedFirstFrameWarmUpTask?.cancel()
        let events = softwarePlayer.events(
            policy: .newest(16),
            filter: { event in
                if let voutCount = event.voutChanged {
                    return voutCount > 0
                }
                if let state = event.stateChanged {
                    return state.isPlaying || state.isPaused || state == .error
                }
                return false
            }
        )
        pausedFirstFrameWarmUpTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                try softwarePlayer.setAudioVolume(.muted)
                try softwarePlayer.play()
            } catch {
                guard !Task.isCancelled else { return }
                self.pausedFirstFrameWarmUpTask = nil
                log(
                    "av1_software_playback_warmup_failed",
                    [
                        "target_sec": .double(targetTime),
                        "reason": .string(String(describing: error))
                    ]
                )
                return
            }

            let warmUpSignal = await Self.waitForPausedFirstFrameWarmUpSignal(
                events: events,
                timeoutNanoseconds: Self.pausedFirstFrameWarmUpTimeoutNanoseconds
            )
            guard !Task.isCancelled,
                  self.sourceURL == sourceURL,
                  self.player === softwarePlayer else {
                return
            }

            softwarePlayer.pause()
            self.seek(to: targetTime, exact: true, renderPausedFrame: true, debounce: false, log: log)
            self.pausedFirstFrameWarmUpTask = nil
            log(
                "av1_software_playback_warmup_completed",
                [
                    "target_sec": .double(targetTime),
                    "signal": .string(warmUpSignal),
                    "vout_count": .int(softwarePlayer.activeVideoOutputs)
                ]
            )
        }
    }

    private nonisolated static func waitForPausedFirstFrameWarmUpSignal(
        events: AsyncStream<SwiftVLC.PlayerEvent>,
        timeoutNanoseconds: UInt64
    ) async -> String {
        await withTaskGroup(of: String?.self) { group in
            group.addTask {
                for await event in events {
                    if Task.isCancelled { return nil }
                    if let voutCount = event.voutChanged, voutCount > 0 {
                        return "vout"
                    }
                    if let state = event.stateChanged {
                        if state.isPlaying {
                            return "playing"
                        }
                        if state.isPaused {
                            return "paused"
                        }
                        if state == .error {
                            return "error"
                        }
                    }
                }
                return nil
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: timeoutNanoseconds)
                return "timeout"
            }
            let signal = await group.next() ?? nil
            group.cancelAll()
            return signal ?? "cancelled"
        }
    }

    func seek(
        to time: TimeInterval,
        exact: Bool,
        renderPausedFrame: Bool = false,
        log: @escaping AV1SoftwarePlaybackLogHandler
    ) {
        seek(to: time, exact: exact, renderPausedFrame: renderPausedFrame, debounce: true, log: log)
    }

    func seek(
        to time: TimeInterval,
        exact: Bool,
        renderPausedFrame: Bool = false,
        debounce: Bool,
        log: @escaping AV1SoftwarePlaybackLogHandler
    ) {
        guard player != nil else { return }

        pendingSeekTask?.cancel()
        pendingSeekTask = nil

        if debounce {
            pendingSeekTask = Task { @MainActor [weak self] in
                guard let self else { return }
                do {
                    try await Task.sleep(nanoseconds: 60_000_000) // 60ms debounce to prevent seek queue clogging
                } catch {
                    return // Cancelled
                }
                self.queueActualSeek(to: time, exact: exact, renderPausedFrame: renderPausedFrame, log: log)
            }
        } else {
            queueActualSeek(to: time, exact: exact, renderPausedFrame: renderPausedFrame, log: log)
        }
    }

    private func queueActualSeek(
        to time: TimeInterval,
        exact: Bool,
        renderPausedFrame: Bool,
        log: @escaping AV1SoftwarePlaybackLogHandler
    ) {
        guard let softwarePlayer = player else { return }

        if isPerformingSeek {
            pendingSeekTarget = (time, exact, renderPausedFrame, log)
            return
        }

        isPerformingSeek = true
        let player = softwarePlayer
        let capturedSourceURL = localSourceURL ?? sourceURL

        Task { [weak self] in
            let task = Task.detached(priority: .userInitiated) {
                await Self.performActualSeekOnMainActor(
                    player: player,
                    sourceURL: capturedSourceURL,
                    to: time,
                    exact: exact,
                    renderPausedFrame: renderPausedFrame,
                    log: log
                )
            }
            _ = await task.result

            guard let self else { return }
            self.isPerformingSeek = false

            if let pending = self.pendingSeekTarget {
                self.pendingSeekTarget = nil
                self.queueActualSeek(
                    to: pending.time,
                    exact: pending.exact,
                    renderPausedFrame: pending.renderPausedFrame,
                    log: pending.log
                )
            }
        }
    }

    @MainActor
    private static func performActualSeekOnMainActor(
        player: SwiftVLC.Player,
        sourceURL: URL?,
        to time: TimeInterval,
        exact: Bool,
        renderPausedFrame: Bool,
        log: @escaping AV1SoftwarePlaybackLogHandler
    ) {
        if player.currentMedia == nil, let sourceURL {
            do {
                let media = try SwiftVLC.Media(url: sourceURL)
                player.load(media)
            } catch {
                log(
                    "av1_software_playback_seek_failed",
                    [
                        "target_sec": .double(time),
                        "exact": .bool(exact),
                        "reason": .string(String(describing: error))
                    ]
                )
                return
            }
        }

        let milliseconds = Int64((max(0, time) * 1000).rounded())
        do {
            try player.seek(to: .milliseconds(milliseconds), fast: !exact)
            if renderPausedFrame, !player.state.isPlaying {
                player.nextFrame()
            }
        } catch {
            log(
                "av1_software_playback_seek_failed",
                [
                    "target_sec": .double(time),
                    "exact": .bool(exact),
                    "reason": .string(String(describing: error))
                ]
            )
        }
    }
}

private var hostingControllerKey: UInt8 = 0

extension SwiftVLC.Player {
    @MainActor
    var persistentVideoView: UIView {
        if let vc = objc_getAssociatedObject(self, &hostingControllerKey) as? UIViewController {
            return vc.view
        }
        let videoView = SwiftVLC.VideoView(self)
        let vc = UIHostingController(rootView: videoView)
        vc.view.backgroundColor = .black
        objc_setAssociatedObject(self, &hostingControllerKey, vc, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return vc.view
    }
}

