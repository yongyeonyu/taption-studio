import Foundation

/// Pairs camera proxy clips with their full-resolution MP4 originals and maps
/// cuts only when both boundary times land exactly on the original frame grid.
nonisolated enum BatchCaptionQueueOriginalMediaResolver {
    nonisolated struct MediaDescriptor: Sendable, Equatable {
        let url: URL
        let duration: Double
        let fps: Double
        let width: Int
        let height: Int
    }

    nonisolated enum Rejection: Error, Equatable, Sendable {
        case notProxy
        case missingOriginal
        case ambiguousOriginal
        case incompatibleDuration
        case invalidMedia
        case unrepresentableCut
    }

    static func candidateURLs(for proxyURL: URL, in urls: [URL]) -> [URL] {
        guard isProxy(proxyURL), proxyURL.isFileURL else { return [] }
        let proxy = proxyURL.standardizedFileURL
        let proxyParent = proxy.deletingLastPathComponent().path
        let proxyStem = proxy.deletingPathExtension().lastPathComponent

        return urls.filter { candidateURL in
            guard candidateURL.isFileURL else { return false }
            let candidate = candidateURL.standardizedFileURL
            return candidate.pathExtension.lowercased() == "mp4"
                && candidate.deletingLastPathComponent().path == proxyParent
                && candidate.deletingPathExtension().lastPathComponent
                    .compare(proxyStem, options: [.caseInsensitive]) == .orderedSame
        }
    }

    static func resolve(
        proxy: MediaDescriptor,
        candidates: [MediaDescriptor]
    ) throws -> MediaDescriptor {
        guard isProxy(proxy.url) else { throw Rejection.notProxy }
        guard proxy.url.isFileURL, isValid(proxy) else { throw Rejection.invalidMedia }

        let matches = candidateURLs(for: proxy.url, in: candidates.map(\.url))
        guard !matches.isEmpty else { throw Rejection.missingOriginal }
        guard matches.count == 1, let original = candidates.first(where: { $0.url == matches[0] }) else {
            throw Rejection.ambiguousOriginal
        }
        guard isValid(original) else { throw Rejection.invalidMedia }

        let durationTolerance = max(1 / proxy.fps, 1 / original.fps) + 1e-9
        guard abs(proxy.duration - original.duration) <= durationTolerance else {
            throw Rejection.incompatibleDuration
        }
        return original
    }

    static func mapSourceFrames(
        start: Int,
        end: Int,
        proxyFPS: Double,
        originalFPS: Double
    ) throws -> Range<Int> {
        guard proxyFPS.isFinite, originalFPS.isFinite,
              (1...240).contains(proxyFPS), (1...240).contains(originalFPS) else {
            throw Rejection.invalidMedia
        }
        guard start >= 0, end > start else { throw Rejection.unrepresentableCut }

        let proxyRate = FrameTimeQuantizer.rate(for: proxyFPS)
        let originalRate = FrameTimeQuantizer.rate(for: originalFPS)
        guard proxyRate.numerator > 0, proxyRate.denominator > 0,
              originalRate.numerator > 0, originalRate.denominator > 0 else {
            throw Rejection.invalidMedia
        }

        guard let mappedStart = exactOriginalBoundary(
            start, proxyRate: proxyRate, originalRate: originalRate
        ), let mappedEnd = exactOriginalBoundary(
            end, proxyRate: proxyRate, originalRate: originalRate
        ), mappedEnd > mappedStart else {
            throw Rejection.unrepresentableCut
        }
        return mappedStart..<mappedEnd
    }

    private static func isProxy(_ url: URL) -> Bool {
        ["lrf", "lrv"].contains(url.pathExtension.lowercased())
    }

    private static func isValid(_ media: MediaDescriptor) -> Bool {
        media.duration.isFinite && media.duration > 0
            && media.fps.isFinite && (1...240).contains(media.fps)
            && media.width > 0 && media.height > 0
    }

    /// Converts a proxy frame index to the original frame index using reduced
    /// rational rates. A non-unit denominator means the boundary would need
    /// rounding, which would alter the cut's time.
    private static func exactOriginalBoundary(
        _ frame: Int,
        proxyRate: FrameTimeRate,
        originalRate: FrameTimeRate
    ) -> Int? {
        guard let frameValue = Int64(exactly: frame) else { return nil }

        var numeratorFactors = [
            frameValue,
            Int64(proxyRate.denominator),
            Int64(originalRate.numerator)
        ]
        var denominatorFactors = [
            Int64(proxyRate.numerator),
            Int64(originalRate.denominator)
        ]

        for numeratorIndex in numeratorFactors.indices {
            for denominatorIndex in denominatorFactors.indices {
                let divisor = greatestCommonDivisor(
                    numeratorFactors[numeratorIndex], denominatorFactors[denominatorIndex]
                )
                numeratorFactors[numeratorIndex] /= divisor
                denominatorFactors[denominatorIndex] /= divisor
            }
        }
        guard denominatorFactors.allSatisfy({ $0 == 1 }) else { return nil }

        var product: Int64 = 1
        for factor in numeratorFactors {
            let (next, overflow) = product.multipliedReportingOverflow(by: factor)
            guard !overflow else { return nil }
            product = next
        }
        return Int(exactly: product)
    }

    private static func greatestCommonDivisor(_ lhs: Int64, _ rhs: Int64) -> Int64 {
        var a = lhs
        var b = rhs
        while b != 0 {
            (a, b) = (b, a % b)
        }
        return max(1, a)
    }
}
