import Foundation

/// Small shared numeric helpers for the TTS subsystem. Namespaced (rather than a
/// global `Comparable.clamped`) to avoid colliding with helpers other phases may
/// introduce when their branches land.
public nonisolated enum TTSMath {
    public static func clamp<T: Comparable>(_ value: T, to range: ClosedRange<T>) -> T {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
