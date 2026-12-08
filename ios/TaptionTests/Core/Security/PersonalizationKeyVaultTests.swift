import CryptoKit
import Foundation
import Testing
@testable import Taption

/// PERS1201A01 section 6. Every PIN, key and text here is made up for the
/// run; no key is written in this file.
@Suite struct PersonalizationKeyVaultTests {
    /// Fewer iterations so the suite stays quick. The standard figure is
    /// pinned by its own test.
    private static let fast = PersonalizationKeyVault(policy: PersonalizationKeyVaultPolicy(pinIterations: 2_000))
    private static let start = Date(timeIntervalSince1970: 1_800_000_000)

    private static func pin() -> String { String(format: "%06d", Int.random(in: 0 ... 999_999)) }
    private static func otherPIN(than pin: String) -> String {
        String(format: "%06d", (Int(pin)! + 1 + Int.random(in: 0 ... 999_990)) % 1_000_000)
    }
    private static func bytes(_ key: PersonalizationMasterKey) -> Data { key.key.withUnsafeBytes { Data($0) } }

    @Test func standardVaultUsesPBKDF2With600000IterationsAndSaysSoInTheRecord() throws {
        let pin = Self.pin()
        let created = try PersonalizationKeyVault().create(pin: pin)
        #expect(PersonalizationKeyVaultPolicy.standard.pinIterations == 600_000)
        #expect(created.record.pinKDF.algorithm == "pbkdf2-hmac-sha256")
        #expect(created.record.pinKDF.iterations == 600_000)
        #expect(created.record.pinKDF.salt.count == 16)
        #expect(created.record.recoveryKDF.algorithm == "hkdf-sha256")
        #expect(created.record.recoveryKDF.salt != created.record.pinKDF.salt)
        var record = created.record
        #expect(Self.bytes(try PersonalizationKeyVault().unlock(&record, pin: pin)) == Self.bytes(created.masterKey))
    }

    @Test func recordHoldsNoKeyAndNoPIN() throws {
        let pin = Self.pin()
        let created = try Self.fast.create(pin: pin)
        let stored = try JSONEncoder().encode(created.record)
        let text = String(decoding: stored, as: UTF8.self)
        #expect(!text.contains(Self.bytes(created.masterKey).base64EncodedString()))
        #expect(!text.contains(created.recoveryKey.bytes.base64EncodedString()))
        #expect(!text.contains(created.recoveryKey.displayString))
        #expect(!text.contains("\"\(pin)\""))
        #expect(created.record.pinWrap.range(of: Self.bytes(created.masterKey)) == nil)
        #expect(created.record.recoveryWrap.range(of: Self.bytes(created.masterKey)) == nil)
    }

    @Test func pinMustBeSixDigits() throws {
        for bad in ["", "12345", "1234567", "12345a", "１２３４５６", "12 456"] {
            #expect(throws: PersonalizationKeyVaultError.invalidPINFormat) { _ = try Self.fast.create(pin: bad) }
        }
    }

    @Test func wrongPINsCountThenDelayThenLock() throws {
        let pin = Self.pin()
        let wrong = Self.otherPIN(than: pin)
        var record = try Self.fast.create(pin: pin).record
        var now = Self.start
        for attempt in 1 ... 4 {
            #expect(throws: PersonalizationKeyVaultError.wrongPIN(attemptsBeforeLock: 10 - attempt)) {
                _ = try Self.fast.unlock(&record, pin: wrong, now: now)
            }
            #expect(record.pinNotBefore == nil)
        }
        // The fifth wrong PIN starts the delay: 1 second, then 2, 3, 4, 5.
        for (attempt, delay) in zip(5 ... 9, 1 ... 5) {
            #expect(throws: PersonalizationKeyVaultError.wrongPIN(attemptsBeforeLock: 10 - attempt)) {
                _ = try Self.fast.unlock(&record, pin: wrong, now: now)
            }
            // Even the right PIN waits.
            #expect(throws: PersonalizationKeyVaultError.retryAfter(seconds: delay)) {
                _ = try Self.fast.unlock(&record, pin: pin, now: now)
            }
            #expect(record.failedPINAttempts == attempt)
            now = now.addingTimeInterval(TimeInterval(delay))
        }
        #expect(throws: PersonalizationKeyVaultError.pinLocked) {
            _ = try Self.fast.unlock(&record, pin: wrong, now: now)
        }
        // Locked: the right PIN no longer opens it, however long one waits.
        #expect(throws: PersonalizationKeyVaultError.pinLocked) {
            _ = try Self.fast.unlock(&record, pin: pin, now: now.addingTimeInterval(86_400))
        }
    }

    @Test func rightPINClearsTheCounter() throws {
        let pin = Self.pin()
        var record = try Self.fast.create(pin: pin).record
        for _ in 1 ... 3 {
            _ = try? Self.fast.unlock(&record, pin: Self.otherPIN(than: pin), now: Self.start)
        }
        #expect(record.failedPINAttempts == 3)
        _ = try Self.fast.unlock(&record, pin: pin, now: Self.start)
        #expect(record.failedPINAttempts == 0)
        #expect(record.pinNotBefore == nil)
    }

    @Test func recoveryKeyOpensALockedVaultAndSetsANewPIN() throws {
        let pin = Self.pin()
        let created = try Self.fast.create(pin: pin)
        var record = created.record
        var now = Self.start
        for _ in 1 ... 10 {
            _ = try? Self.fast.unlock(&record, pin: Self.otherPIN(than: pin), now: now)
            now = now.addingTimeInterval(10)
        }
        #expect(throws: PersonalizationKeyVaultError.pinLocked) { _ = try Self.fast.unlock(&record, pin: pin, now: now) }

        let opened = try Self.fast.unlock(record, recoveryKey: created.recoveryKey)
        #expect(Self.bytes(opened) == Self.bytes(created.masterKey))
        #expect(throws: PersonalizationKeyVaultError.wrongRecoveryKey) {
            _ = try Self.fast.unlock(record, recoveryKey: try PersonalizationRecoveryKey.generate())
        }

        let newPIN = Self.otherPIN(than: pin)
        try Self.fast.resetPIN(&record, recoveryKey: created.recoveryKey, newPIN: newPIN)
        #expect(record.failedPINAttempts == 0)
        #expect(Self.bytes(try Self.fast.unlock(&record, pin: newPIN, now: now)) == Self.bytes(created.masterKey))
    }

    @Test func changingThePINRewrapsTheMasterKeyAndTouchesNothingElse() throws {
        let pin = Self.pin()
        let newPIN = Self.otherPIN(than: pin)
        let created = try Self.fast.create(pin: pin)
        let context = PersonalizationEnvelopeCrypto.Context(userID: "user-a", kind: .pair, id: UUID().uuidString)
        let plaintext = Data((0 ..< 256).map { _ in UInt8.random(in: 0 ... 255) })
        let envelope = try PersonalizationEnvelopeCrypto.seal(plaintext, with: created.masterKey, context: context)

        var record = created.record
        try Self.fast.changePIN(&record, currentPIN: pin, newPIN: newPIN, now: Self.start)
        #expect(record.recoveryWrap == created.record.recoveryWrap)
        #expect(record.recoveryKDF == created.record.recoveryKDF)
        #expect(record.pinWrap != created.record.pinWrap)
        #expect(record.pinKDF.salt != created.record.pinKDF.salt)

        #expect(throws: PersonalizationKeyVaultError.wrongPIN(attemptsBeforeLock: 9)) {
            _ = try Self.fast.unlock(&record, pin: pin, now: Self.start)
        }
        let reopened = try Self.fast.unlock(&record, pin: newPIN, now: Self.start)
        // Data sealed before the change opens without being rewritten.
        #expect(try PersonalizationEnvelopeCrypto.open(envelope, with: reopened, context: context) == plaintext)
        #expect(Self.bytes(try Self.fast.unlock(record, recoveryKey: created.recoveryKey)) == Self.bytes(reopened))
    }

    @Test func changingThePINNeedsTheCurrentPIN() throws {
        let pin = Self.pin()
        var record = try Self.fast.create(pin: pin).record
        let before = record.pinWrap
        #expect(throws: PersonalizationKeyVaultError.wrongPIN(attemptsBeforeLock: 9)) {
            try Self.fast.changePIN(&record, currentPIN: Self.otherPIN(than: pin), newPIN: pin, now: Self.start)
        }
        #expect(record.pinWrap == before)
    }

    @Test func weakenedOrChangedRecordIsRefused() throws {
        let pin = Self.pin()
        let created = try Self.fast.create(pin: pin)
        // A record made with fewer iterations than the policy asks for.
        var weak = created.record
        #expect(throws: PersonalizationKeyVaultError.unsupportedRecord) {
            _ = try PersonalizationKeyVault().unlock(&weak, pin: pin, now: Self.start)
        }
        var otherAlgorithm = created.record
        otherAlgorithm.pinKDF.algorithm = "none"
        #expect(throws: PersonalizationKeyVaultError.unsupportedRecord) {
            _ = try Self.fast.unlock(&otherAlgorithm, pin: pin, now: Self.start)
        }
        var changedWrap = created.record
        changedWrap.pinWrap[changedWrap.pinWrap.count - 1] ^= 0x01
        #expect(throws: PersonalizationKeyVaultError.wrongPIN(attemptsBeforeLock: 9)) {
            _ = try Self.fast.unlock(&changedWrap, pin: pin, now: Self.start)
        }
        // The PIN wrap cannot stand in for the recovery wrap.
        var swapped = created.record
        swapped.recoveryWrap = created.record.pinWrap
        #expect(throws: PersonalizationKeyVaultError.wrongRecoveryKey) {
            _ = try Self.fast.unlock(swapped, recoveryKey: created.recoveryKey)
        }
    }

    @Test func recoveryKeyIsShownAsFiftyTwoSymbolsAndReadBackForgivingly() throws {
        let key = try PersonalizationRecoveryKey.generate()
        #expect(key.bytes.count == 32)
        let shown = key.displayString
        let groups = shown.split(separator: "-")
        #expect(groups.count == 13)
        #expect(groups.allSatisfy { $0.count == 4 })
        #expect(shown.allSatisfy { "0123456789ABCDEFGHJKMNPQRSTVWXYZ-".contains($0) })
        #expect(PersonalizationRecoveryKey(displayString: shown) == key)
        let typed = shown.lowercased().replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "0", with: "o").replacingOccurrences(of: "1", with: "l")
        #expect(PersonalizationRecoveryKey(displayString: typed) == key)
        #expect(PersonalizationRecoveryKey(displayString: String(shown.dropLast())) == nil)
        #expect(PersonalizationRecoveryKey(displayString: shown + "0") == nil)
        #expect(PersonalizationRecoveryKey(displayString: "U" + shown.dropFirst()) == nil)
        #expect(PersonalizationRecoveryKey(bytes: Data(count: 16)) == nil)
        #expect(try PersonalizationRecoveryKey.generate() != key)
    }

    @Test func envelopeOpensOnlyWithItsKeyAndItsContext() throws {
        let vaultA = try Self.fast.create(pin: Self.pin())
        let vaultB = try Self.fast.create(pin: Self.pin())
        let id = UUID().uuidString
        let context = PersonalizationEnvelopeCrypto.Context(userID: "user-a", kind: .adapter, id: id)
        let plaintext = Data("synthetic adapter bytes \(UUID().uuidString)".utf8)

        let first = try PersonalizationEnvelopeCrypto.seal(plaintext, with: vaultA.masterKey, context: context)
        let second = try PersonalizationEnvelopeCrypto.seal(plaintext, with: vaultA.masterKey, context: context)
        #expect(first != second, "a fresh nonce for every file")
        #expect(first.range(of: plaintext) == nil)
        #expect(try PersonalizationEnvelopeCrypto.open(first, with: vaultA.masterKey, context: context) == plaintext)
        #expect(try PersonalizationEnvelopeCrypto.open(second, with: vaultA.masterKey, context: context) == plaintext)

        let cannotOpen = PersonalizationEnvelopeCrypto.Failure.cannotOpen
        #expect(throws: cannotOpen) {
            _ = try PersonalizationEnvelopeCrypto.open(first, with: vaultB.masterKey, context: context)
        }
        for other in [
            PersonalizationEnvelopeCrypto.Context(userID: "user-b", kind: .adapter, id: id),
            PersonalizationEnvelopeCrypto.Context(userID: "user-a", kind: .pair, id: id),
            PersonalizationEnvelopeCrypto.Context(userID: "user-a", kind: .adapter, id: UUID().uuidString)
        ] {
            #expect(throws: cannotOpen) {
                _ = try PersonalizationEnvelopeCrypto.open(first, with: vaultA.masterKey, context: other)
            }
        }
        var changed = first
        changed[changed.count / 2] ^= 0x80
        #expect(throws: cannotOpen) {
            _ = try PersonalizationEnvelopeCrypto.open(changed, with: vaultA.masterKey, context: context)
        }
        #expect(throws: PersonalizationEnvelopeCrypto.Failure.notAnEnvelope) {
            _ = try PersonalizationEnvelopeCrypto.open(plaintext, with: vaultA.masterKey, context: context)
        }
    }

    @Test func contextComponentsCannotCollide() throws {
        let key = try Self.fast.create(pin: Self.pin()).masterKey
        for bad in [
            PersonalizationEnvelopeCrypto.Context(userID: "a|pair", kind: .pair, id: "x"),
            PersonalizationEnvelopeCrypto.Context(userID: "a", kind: .pair, id: "x|y"),
            PersonalizationEnvelopeCrypto.Context(userID: "", kind: .pair, id: "x"),
            PersonalizationEnvelopeCrypto.Context(userID: "a", kind: .pair, id: "")
        ] {
            #expect(throws: PersonalizationEnvelopeCrypto.Failure.invalidContext) {
                _ = try PersonalizationEnvelopeCrypto.seal(Data([1]), with: key, context: bad)
            }
        }
        let context = PersonalizationEnvelopeCrypto.Context(userID: "u", kind: .profile, id: "p")
        #expect(context.authenticatedData == Data("taption-pers-v1|data|u|profile|p".utf8))
    }

    @Test func recordSurvivesTheStoreWithItsFailureCounter() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("pers-vault-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = PersonalizationKeyVaultStore(fileURL: directory.appendingPathComponent("key-vault.json"))
        #expect(try store.load() == nil)
        let pin = Self.pin()
        var record = try Self.fast.create(pin: pin).record
        _ = try? Self.fast.unlock(&record, pin: Self.otherPIN(than: pin), now: Self.start)
        try store.save(record)
        var loaded = try #require(try store.load())
        #expect(loaded == record)
        #expect(loaded.failedPINAttempts == 1)
        _ = try Self.fast.unlock(&loaded, pin: pin, now: Self.start)
    }
}
