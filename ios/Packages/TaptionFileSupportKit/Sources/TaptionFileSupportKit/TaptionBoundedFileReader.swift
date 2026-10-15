import Foundation

public enum TaptionBoundedFileReader {
    public enum ReadError: Error, Equatable { case invalidLimit, exceedsLimit }

    /// Bounds the actual read rather than trusting a metadata size precheck.
    public static func read(at url: URL, maximumBytes: Int) throws -> Data {
        guard maximumBytes >= 0, maximumBytes < Int.max else { throw ReadError.invalidLimit }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var result = Data()
        while result.count <= maximumBytes {
            try Task.checkCancellation()
            let count = min(65_536, maximumBytes - result.count + 1)
            guard let data = try handle.read(upToCount: count), !data.isEmpty else { return result }
            result.append(data)
        }
        throw ReadError.exceedsLimit
    }
}
