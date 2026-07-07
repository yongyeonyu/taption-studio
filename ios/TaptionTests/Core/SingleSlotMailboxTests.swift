import Testing
@testable import Taption

@Suite struct SingleSlotMailboxTests {

    @Test func emptyTakeReturnsNil() {
        let mailbox = SingleSlotMailbox<Int>()
        #expect(mailbox.hasPending == false)
        #expect(mailbox.takeLatest() == nil)
        #expect(mailbox.peek() == nil)
    }

    @Test func postThenTakeReturnsValueAndClears() {
        let mailbox = SingleSlotMailbox<Int>()
        mailbox.post(42)
        #expect(mailbox.hasPending)
        #expect(mailbox.takeLatest() == 42)
        // Cleared after take.
        #expect(mailbox.hasPending == false)
        #expect(mailbox.takeLatest() == nil)
    }

    @Test func postOverwritesUntakenValue() {
        let mailbox = SingleSlotMailbox<Int>()
        mailbox.post(1)
        mailbox.post(2)
        mailbox.post(3)
        // Only the newest survives.
        #expect(mailbox.takeLatest() == 3)
        #expect(mailbox.takeLatest() == nil)
    }

    @Test func peekDoesNotClear() {
        let mailbox = SingleSlotMailbox<String>()
        mailbox.post("a")
        #expect(mailbox.peek() == "a")
        #expect(mailbox.peek() == "a") // still there
        #expect(mailbox.hasPending)
        #expect(mailbox.takeLatest() == "a")
    }

    @Test func clearEmptiesWithoutReading() {
        let mailbox = SingleSlotMailbox<Int>()
        mailbox.post(7)
        mailbox.clear()
        #expect(mailbox.hasPending == false)
        #expect(mailbox.takeLatest() == nil)
    }

    @Test func initialValueIsPending() {
        let mailbox = SingleSlotMailbox<Int>(initialValue: 99)
        #expect(mailbox.hasPending)
        #expect(mailbox.takeLatest() == 99)
    }

    @Test func concurrentPostsConvergeToAValidValueWithoutCrashing() async {
        let mailbox = SingleSlotMailbox<Int>()
        // Many producers post concurrently while a consumer drains; the mailbox
        // must never crash or return a value that was never posted.
        await withTaskGroup(of: Void.self) { group in
            for value in 1...500 {
                group.addTask { mailbox.post(value) }
            }
            group.addTask {
                for _ in 0..<500 {
                    if let taken = mailbox.takeLatest() {
                        #expect(taken >= 1 && taken <= 500)
                    }
                }
            }
        }
        // After all posts complete, any final pending value is in range.
        if let final = mailbox.takeLatest() {
            #expect(final >= 1 && final <= 500)
        }
    }
}
