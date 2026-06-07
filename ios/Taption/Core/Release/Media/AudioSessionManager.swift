import AVFoundation

enum AudioSessionManager {
    static func activatePlaybackSession() {
        #if os(iOS)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .moviePlayback, options: [])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            try? session.setCategory(.playback, mode: .default, options: [])
            try? session.setActive(true, options: .notifyOthersOnDeactivation)
        }
        #endif
    }
}
