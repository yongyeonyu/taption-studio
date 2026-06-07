import AVFoundation
import Foundation

final class AudioSessionVolumeObserver: NSObject {
    static let shared = AudioSessionVolumeObserver()

    private let session = AVAudioSession.sharedInstance()
    private var observation: NSKeyValueObservation?

    var onVolumeChanged: ((Float) -> Void)?

    private override init() {
        super.init()
    }

    func startObserving() {
        // Clear any existing observation
        observation = nil

        // Start KVO observation on the outputVolume property of AVAudioSession
        observation = session.observe(\.outputVolume, options: [.initial, .new]) { [weak self] _, change in
            guard let self = self, let newVolume = change.newValue else { return }
            DispatchQueue.main.async {
                self.onVolumeChanged?(newVolume)
            }
        }
    }

    func stopObserving() {
        observation = nil
    }
}
