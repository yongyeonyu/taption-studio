import CommonCrypto
import CryptoKit
import Foundation

// PERS1201A01 section 6: the key hierarchy of personalization data.
//
//   PIN (6 digits) --PBKDF2--> KEK --AES-256-GCM wrap--> MK
//   recovery key (32 random bytes) --HKDF, own salt--> RK --wrap--> MK
//   MK --AES-256-GCM--> every personal file (PersonalizationEnvelopeCrypto)
//
// The PIN is not a key: it opens the key. Changing it re-wraps the master
// key and touches no data file. The recovery key is an independent second
// wrap, so losing one of the two does not lock the other out.
//
// A 6-digit PIN has about 20 bits of entropy. The KDF cost and the attempt
// limit are the real line of defence, so the KDF parameters must not be
// lowered.
//
// Argon2id is the directive's first choice, but it is not in Apple's system
// libraries and this project adds no cryptography package. The directive's
// stated alternative is used: PBKDF2-HMAC-SHA256 with 600,000 iterations. The
// algorithm and its parameters are written into the record so a later
// version can move to another KDF.
//
// Nothing here logs. The PIN, the master key and the recovery key are never
// written to the Keychain, to preferences or to a log.

/// The master key while the vault is open. It has no description and is not
/// codable, so it cannot end up in a log line or a file by accident.
nonisolated struct PersonalizationMasterKey: Sendable {
    let key: SymmetricKey
}

nonisolated enum PersonalizationKeyVaultError: Error, Equatable, Sendable {
    /// Not exactly six digits.
    case invalidPINFormat
    case wrongPIN(attemptsBeforeLock: Int)
    /// Too many wrong PINs in a row: try again after this many seconds.
    case retryAfter(seconds: Int)
    /// Ten wrong PINs: only the recovery key opens the vault now.
    case pinLocked
    case wrongRecoveryKey
    case unsupportedRecord
    case keyDerivationFailed
    case randomSourceFailed
}

nonisolated struct PersonalizationKeyVaultPolicy: Equatable, Sendable {
    /// OWASP's 2023 figure for PBKDF2-HMAC-SHA256. A record with fewer
    /// iterations than the policy asks for is refused, never opened.
    static let standardPINIterations = 600_000
    static let standard = PersonalizationKeyVaultPolicy(pinIterations: standardPINIterations)

    let pinIterations: Int
    /// Wrong PINs allowed before each further one costs a growing delay.
    let attemptsBeforeDelay = 5
    /// Wrong PINs after which the PIN no longer opens the vault.
    let attemptsBeforeLock = 10
}

/// What is stored on disk, in the app container. It holds no key: only the
/// two wraps of the master key, the KDF parameters, and the failure counter.
nonisolated struct PersonalizationKeyVaultRecord: Codable, Equatable, Sendable {
    static let schema = "taption.personalization_key_vault.v1"
    static let pinKDFAlgorithm = "pbkdf2-hmac-sha256"
    static let recoveryKDFAlgorithm = "hkdf-sha256"

    struct PINKDF: Codable, Equatable, Sendable {
        var algorithm: String
        var iterations: Int
        var salt: Data
    }

    struct RecoveryKDF: Codable, Equatable, Sendable {
        var algorithm: String
        var salt: Data
    }

    var schema: String
    var pinKDF: PINKDF
    var pinWrap: Data
    var recoveryKDF: RecoveryKDF
    var recoveryWrap: Data
    var failedPINAttempts: Int
    var pinNotBefore: Date?
}

nonisolated struct PersonalizationKeyVault: Sendable {
    static let saltByteCount = 16
    static let pinWrapContext = Data("taption-pers-v1|wrap|pin".utf8)
    static let recoveryWrapContext = Data("taption-pers-v1|wrap|recovery".utf8)

    let policy: PersonalizationKeyVaultPolicy

    init(policy: PersonalizationKeyVaultPolicy = .standard) {
        self.policy = policy
    }

    struct Created: Sendable {
        let record: PersonalizationKeyVaultRecord
        let masterKey: PersonalizationMasterKey
        /// Shown to the user once and then dropped by the caller.
        let recoveryKey: PersonalizationRecoveryKey
    }

    static func isValidPIN(_ pin: String) -> Bool {
        pin.utf8.count == 6 && pin.utf8.allSatisfy { $0 >= 48 && $0 <= 57 }
    }

    /// A new vault: a random master key, wrapped once by the PIN and once by
    /// a new recovery key.
    func create(pin: String) throws -> Created {
        guard Self.isValidPIN(pin) else { throw PersonalizationKeyVaultError.invalidPINFormat }
        let masterKey = SymmetricKey(data: try random(32))
        let recoveryKey: PersonalizationRecoveryKey
        do { recoveryKey = try .generate() } catch { throw PersonalizationKeyVaultError.randomSourceFailed }
        let pinKDF = PersonalizationKeyVaultRecord.PINKDF(
            algorithm: PersonalizationKeyVaultRecord.pinKDFAlgorithm,
            iterations: policy.pinIterations,
            salt: try random(Self.saltByteCount)
        )
        let recoveryKDF = PersonalizationKeyVaultRecord.RecoveryKDF(
            algorithm: PersonalizationKeyVaultRecord.recoveryKDFAlgorithm,
            salt: try random(Self.saltByteCount)
        )
        let record = PersonalizationKeyVaultRecord(
            schema: PersonalizationKeyVaultRecord.schema,
            pinKDF: pinKDF,
            pinWrap: try Self.wrap(masterKey, with: try Self.pinKey(pin, kdf: pinKDF), context: Self.pinWrapContext),
            recoveryKDF: recoveryKDF,
            recoveryWrap: try Self.wrap(
                masterKey, with: Self.recoveryWrappingKey(recoveryKey, kdf: recoveryKDF),
                context: Self.recoveryWrapContext
            ),
            failedPINAttempts: 0,
            pinNotBefore: nil
        )
        return Created(record: record, masterKey: PersonalizationMasterKey(key: masterKey), recoveryKey: recoveryKey)
    }

    /// Opens the vault with the PIN. The record is changed on every outcome
    /// (the failure counter), so the caller stores it again before it does
    /// anything else, whether this returns or throws.
    func unlock(
        _ record: inout PersonalizationKeyVaultRecord, pin: String, now: Date = Date()
    ) throws -> PersonalizationMasterKey {
        try check(record)
        guard record.failedPINAttempts < policy.attemptsBeforeLock else {
            throw PersonalizationKeyVaultError.pinLocked
        }
        if let notBefore = record.pinNotBefore, now < notBefore {
            throw PersonalizationKeyVaultError.retryAfter(
                seconds: max(1, Int(notBefore.timeIntervalSince(now).rounded(.up)))
            )
        }
        guard Self.isValidPIN(pin) else { throw PersonalizationKeyVaultError.invalidPINFormat }
        guard let masterKey = Self.unwrap(
            record.pinWrap, with: try Self.pinKey(pin, kdf: record.pinKDF), context: Self.pinWrapContext
        ) else {
            record.failedPINAttempts += 1
            let overLimit = record.failedPINAttempts - policy.attemptsBeforeDelay
            // From the fifth wrong PIN each further one waits a second longer.
            record.pinNotBefore = overLimit >= 0 ? now.addingTimeInterval(TimeInterval(overLimit + 1)) : nil
            if record.failedPINAttempts >= policy.attemptsBeforeLock {
                throw PersonalizationKeyVaultError.pinLocked
            }
            throw PersonalizationKeyVaultError.wrongPIN(
                attemptsBeforeLock: policy.attemptsBeforeLock - record.failedPINAttempts
            )
        }
        record.failedPINAttempts = 0
        record.pinNotBefore = nil
        return PersonalizationMasterKey(key: masterKey)
    }

    /// Opens the vault with the recovery key. This does not clear a PIN lock:
    /// set a new PIN with `resetPIN` to do that.
    func unlock(
        _ record: PersonalizationKeyVaultRecord, recoveryKey: PersonalizationRecoveryKey
    ) throws -> PersonalizationMasterKey {
        try check(record)
        guard let masterKey = Self.unwrap(
            record.recoveryWrap, with: Self.recoveryWrappingKey(recoveryKey, kdf: record.recoveryKDF),
            context: Self.recoveryWrapContext
        ) else {
            throw PersonalizationKeyVaultError.wrongRecoveryKey
        }
        return PersonalizationMasterKey(key: masterKey)
    }

    /// PIN change: the master key is wrapped again under the new PIN. No data
    /// file is read or written, and the recovery wrap is untouched.
    func changePIN(
        _ record: inout PersonalizationKeyVaultRecord, currentPIN: String, newPIN: String, now: Date = Date()
    ) throws {
        guard Self.isValidPIN(newPIN) else { throw PersonalizationKeyVaultError.invalidPINFormat }
        let masterKey = try unlock(&record, pin: currentPIN, now: now)
        try rewrapPIN(&record, masterKey: masterKey, newPIN: newPIN)
    }

    /// Forgotten or locked PIN: the recovery key opens the master key and a
    /// new PIN wraps it. The failure counter starts again.
    func resetPIN(
        _ record: inout PersonalizationKeyVaultRecord, recoveryKey: PersonalizationRecoveryKey, newPIN: String
    ) throws {
        guard Self.isValidPIN(newPIN) else { throw PersonalizationKeyVaultError.invalidPINFormat }
        let masterKey = try unlock(record, recoveryKey: recoveryKey)
        try rewrapPIN(&record, masterKey: masterKey, newPIN: newPIN)
    }

    // MARK: Internals

    private func rewrapPIN(
        _ record: inout PersonalizationKeyVaultRecord, masterKey: PersonalizationMasterKey, newPIN: String
    ) throws {
        let kdf = PersonalizationKeyVaultRecord.PINKDF(
            algorithm: PersonalizationKeyVaultRecord.pinKDFAlgorithm,
            iterations: policy.pinIterations,
            salt: try random(Self.saltByteCount)
        )
        record.pinWrap = try Self.wrap(masterKey.key, with: try Self.pinKey(newPIN, kdf: kdf), context: Self.pinWrapContext)
        record.pinKDF = kdf
        record.failedPINAttempts = 0
        record.pinNotBefore = nil
    }

    private func check(_ record: PersonalizationKeyVaultRecord) throws {
        guard record.schema == PersonalizationKeyVaultRecord.schema,
              record.pinKDF.algorithm == PersonalizationKeyVaultRecord.pinKDFAlgorithm,
              record.pinKDF.iterations >= policy.pinIterations,
              record.pinKDF.iterations <= 10_000_000,
              record.pinKDF.salt.count >= Self.saltByteCount,
              record.recoveryKDF.algorithm == PersonalizationKeyVaultRecord.recoveryKDFAlgorithm,
              record.recoveryKDF.salt.count >= Self.saltByteCount,
              record.failedPINAttempts >= 0 else {
            throw PersonalizationKeyVaultError.unsupportedRecord
        }
    }

    private func random(_ count: Int) throws -> Data {
        do { return try PersonalizationRandom.bytes(count) } catch {
            throw PersonalizationKeyVaultError.randomSourceFailed
        }
    }

    private static func pinKey(_ pin: String, kdf: PersonalizationKeyVaultRecord.PINKDF) throws -> SymmetricKey {
        var derived = [UInt8](repeating: 0, count: 32)
        let status = kdf.salt.withUnsafeBytes { salt in
            CCKeyDerivationPBKDF(
                CCPBKDFAlgorithm(kCCPBKDF2),
                pin, pin.utf8.count,
                salt.bindMemory(to: UInt8.self).baseAddress, kdf.salt.count,
                CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                UInt32(kdf.iterations),
                &derived, derived.count
            )
        }
        guard status == kCCSuccess else { throw PersonalizationKeyVaultError.keyDerivationFailed }
        return SymmetricKey(data: derived)
    }

    /// The recovery key already has 256 bits of entropy, so it needs key
    /// separation, not stretching: HKDF with its own salt.
    private static func recoveryWrappingKey(
        _ recoveryKey: PersonalizationRecoveryKey, kdf: PersonalizationKeyVaultRecord.RecoveryKDF
    ) -> SymmetricKey {
        HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: recoveryKey.bytes),
            salt: kdf.salt,
            info: recoveryWrapContext,
            outputByteCount: 32
        )
    }

    private static func wrap(_ masterKey: SymmetricKey, with key: SymmetricKey, context: Data) throws -> Data {
        let plain = masterKey.withUnsafeBytes { Data($0) }
        guard let combined = try? AES.GCM.seal(plain, using: key, authenticating: context).combined else {
            throw PersonalizationKeyVaultError.keyDerivationFailed
        }
        return combined
    }

    private static func unwrap(_ wrapped: Data, with key: SymmetricKey, context: Data) -> SymmetricKey? {
        guard let box = try? AES.GCM.SealedBox(combined: wrapped),
              let plain = try? AES.GCM.open(box, using: key, authenticating: context),
              plain.count == 32 else { return nil }
        return SymmetricKey(data: plain)
    }
}

/// Where the record lives: one file in the app container, written atomically
/// with complete file protection. It stays in device backups together with
/// its salts, because the wraps are useless without the PIN or recovery key.
nonisolated struct PersonalizationKeyVaultStore: Sendable {
    let fileURL: URL

    static func defaultFileURL(fileManager: FileManager = .default) throws -> URL {
        try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("Personalization", isDirectory: true)
            .appendingPathComponent("key-vault.json", isDirectory: false)
    }

    func load() throws -> PersonalizationKeyVaultRecord? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        return try JSONDecoder().decode(PersonalizationKeyVaultRecord.self, from: Data(contentsOf: fileURL))
    }

    func save(_ record: PersonalizationKeyVaultRecord) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(record).write(to: fileURL, options: [.atomic, .completeFileProtection])
    }
}
