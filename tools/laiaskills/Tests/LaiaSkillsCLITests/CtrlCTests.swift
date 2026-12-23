import Foundation
import LaiaSkillsKit
import LaiaSkillsTestSupport
import Testing
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

/// Ctrl-C in a menu ends the process inside Noora, so nothing in the call stack gets to clean up.
/// These run the binary on a pseudo-terminal, where it shows its menus.
@Suite struct CtrlCTests {
    @Test func inTheSkillListOfAddTakesTheSourceOutAgain() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        let before = try RepoState(setup)
        try runOnTerminal(setup, ["add", url], [("Which skills from", ctrlC)], deletesLast: gitFolder)
        #expect(try RepoState(setup) == before)
    }

    @Test func inTheReplaceQuestionOfAddTakesTheSourceOutAgain() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try setup.fixture.skill("home/.agents/skills/gamma", name: "gamma")
        let before = try RepoState(setup)
        // Space marks the only skill, Return goes on.
        try runOnTerminal(setup, ["add", url], [("Which skills from", " \n"), ("Replace the current copies", ctrlC)],
                          deletesLast: gitFolder)
        #expect(try RepoState(setup) == before)
    }

    @Test func inBrowseDeletesThePreviewClone() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        let before = try RepoState(setup)
        try runOnTerminal(setup, ["browse", url], [("Skills in", ctrlC)], deletesLast: "repo/tmp/laiaskills-browse")
        #expect(!setup.fixture.exists("repo/tmp/laiaskills-browse"))
        #expect(try RepoState(setup) == before)
    }

    private typealias RepoState = SourceCleanupCLITests.RepoState
    private let ctrlC = "\u{03}"
    private let gitFolder = "repo/.git/modules/\(SourceCleanupCLITests.gamma)"
}

private struct TerminalError: Error, CustomStringConvertible {
    let description: String
}

/// Runs the built binary with a pseudo-terminal of its own. Each step waits for its text to show up after
/// the previous step's, then types its keys. Kills the process and throws when it isn't done in time.
///
/// On Linux it is done, and killed, once `deletesLast` is gone: after Ctrl-C in a menu, glibc's `exit` runs the
/// cleanups and then waits for the lock on stdin, which Noora's read holds on another thread until a key is typed.
private func runOnTerminal(_ setup: SkillsRepoFixture, _ arguments: [String], _ steps: [(text: String, keys: String)],
                           deletesLast: String, timeoutSeconds: Int = 180) throws {
    var terminal: Int32 = -1, childEnd: Int32 = -1
    var name = [CChar](repeating: 0, count: 128)
    guard openpty(&terminal, &childEnd, &name, nil, nil) == 0 else { throw TerminalError(description: "openpty failed: \(errno)") }
    defer { close(terminal) }
    close(childEnd) // The child opens it by name.
    _ = fcntl(terminal, F_SETFD, FD_CLOEXEC)

    #if canImport(Glibc)
    var attributes = posix_spawnattr_t()
    let newSession: Int16 = 0x80 // glibc's POSIX_SPAWN_SETSID, which its Swift module leaves out.
    #else
    var attributes: posix_spawnattr_t?
    let newSession = Int16(POSIX_SPAWN_SETSID)
    #endif
    posix_spawnattr_init(&attributes)
    defer { posix_spawnattr_destroy(&attributes) }
    // Tests run on threads that may block signals, which a child would inherit.
    posix_spawnattr_setflags(&attributes, newSession | Int16(POSIX_SPAWN_SETSIGMASK))
    var unblocked = sigset_t()
    sigemptyset(&unblocked)
    posix_spawnattr_setsigmask(&attributes, &unblocked)

    // The first terminal a new session opens becomes its controlling one, so Ctrl-C sends SIGINT as in a real
    // one. A shell opens it, because on macOS posix_spawn's own file actions don't have that effect.
    let device = name.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    let command = ["sh", "-c", #"exec "$@" <"$0" >"$0" 2>&1"#, device, "env"]
        + isolatedEnvironment(setup) + ["TERM=xterm", binary.path] + arguments + ["--repo", setup.repo.path]
    var argv = command.map { strdup($0) } + [nil]
    defer { argv.forEach { free($0) } }
    var pid = pid_t()
    let spawned = posix_spawn(&pid, "/bin/sh", nil, &attributes, &argv, environ)
    guard spawned == 0 else { throw TerminalError(description: "posix_spawn failed: \(spawned)") }

    let deadline = ContinuousClock.now + .seconds(timeoutSeconds)
    var steps = steps[...]
    var screen = Data()
    var searched = 0
    var buffer = [UInt8](repeating: 0, count: 4096)
    var status: Int32 = 0
    // Keep reading until it has ended: on macOS a process can't exit while its terminal has unread output.
    while waitpid(pid, &status, WNOHANG) == 0 {
        #if canImport(Glibc)
        if steps.isEmpty, !setup.fixture.exists(deletesLast) {
            kill(pid, SIGKILL)
            waitpid(pid, &status, 0)
            return
        }
        #endif
        guard ContinuousClock.now < deadline else {
            kill(pid, SIGKILL)
            waitpid(pid, &status, 0)
            throw TerminalError(description: "not done after \(timeoutSeconds) seconds: \(String(decoding: screen, as: UTF8.self))")
        }
        var descriptor = pollfd(fd: terminal, events: Int16(POLLIN), revents: 0)
        guard poll(&descriptor, 1, 50) > 0 else { continue }
        let count = read(terminal, &buffer, buffer.count)
        guard count > 0 else {
            usleep(10_000) // No one has the other end open: not yet, or not any more.
            continue
        }
        screen.append(contentsOf: buffer.prefix(count))
        if let step = steps.first, let shown = screen.range(of: Data(step.text.utf8), in: searched..<screen.count) {
            searched = shown.upperBound
            steps.removeFirst()
            let keys = Array(step.keys.utf8)
            guard write(terminal, keys, keys.count) == keys.count else {
                kill(pid, SIGKILL)
                waitpid(pid, &status, 0)
                throw TerminalError(description: "could not type: \(errno)")
            }
        }
    }
    guard steps.isEmpty else {
        throw TerminalError(description: "ended before showing \"\(steps.first!.text)\": \(String(decoding: screen, as: UTF8.self))")
    }
    #expect(status == 0, "\(String(decoding: screen, as: UTF8.self))")
}
