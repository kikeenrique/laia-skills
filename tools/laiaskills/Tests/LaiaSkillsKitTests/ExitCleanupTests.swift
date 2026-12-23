@testable import LaiaSkillsKit
import Testing

/// Run on a list of their own, without ending the test process; `CtrlCTests` covers a real exit.
@Suite struct ExitCleanupTests {
    @Test func finishingRunsACleanupOnce() {
        let cleanups = ExitCleanup()
        var ran: [String] = []
        let token = cleanups.register { ran.append("one") }
        #expect(ran.isEmpty)
        token.finish()
        token.finish()
        cleanups.runAll()
        #expect(ran == ["one"])
    }

    @Test func exitRunsWhatIsLeftNewestFirstAndOnce() {
        let cleanups = ExitCleanup()
        var ran: [String] = []
        let first = cleanups.register { ran.append("first") }
        let second = cleanups.register { ran.append("second") }
        _ = cleanups.register { ran.append("third") }
        second.finish()
        cleanups.runAll()
        cleanups.runAll()
        first.finish()
        #expect(ran == ["second", "third", "first"])
    }

    /// Would deadlock if a cleanup ran with the lock held.
    @Test func aCleanupCanUseTheList() {
        let cleanups = ExitCleanup()
        var ran: [String] = []
        let outer = cleanups.register {
            cleanups.register { ran.append("inner") }.finish()
            ran.append("outer")
        }
        outer.finish()
        #expect(ran == ["inner", "outer"])
    }
}
