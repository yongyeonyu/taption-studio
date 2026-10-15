import CryptoKit
import Foundation

/// Keeps the collection checkpoint v2 byte stream and ordering stable.
public enum TaptionCheckpointDigest {
    public static func collection(project: [String: TaptionFileProof],
                                  subtitle: TaptionFileProof?, movie: TaptionFileProof?) -> String {
        var digest = SHA256()
        digest.update(data: Data("taption.collection.checkpoint.v2\0".utf8))
        var hasProof = false
        func append(_ path: String, _ proof: TaptionFileProof) {
            digest.update(data: Data("\(path)\0\(proof.byteCount)\0\(proof.sha256)\0".utf8))
            hasProof = true
        }
        for path in project.keys.sorted() {
            if let proof = project[path] { append(path, proof) }
        }
        if let subtitle { append("captions.srt", subtitle) }
        if let movie { append("captions.mov", movie) }
        return hasProof ? digest.finalize().map { String(format: "%02x", $0) }.joined() : "pending"
    }
}
