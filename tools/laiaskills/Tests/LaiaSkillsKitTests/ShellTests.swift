import LaiaSkillsKit
import Testing

@Suite struct ShellTests {
    @Test func capturedProcessTimesOut() throws {
        #expect(throws: ShellError.self) {
            try Shell.run(["sleep", "5"], timeoutSeconds: 1)
        }
    }
}
