import Foundation
import LaiaSkillsKit
import LaiaSkillsTestSupport
import Testing
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

/// Ctrl-C in a menu ends the process inside Noora, so nothing in the call stack gets to clean up; while git is
/// working, git has to be stopped first. These run the binary on a pseudo-terminal, where it shows its menus.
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

    // MARK: while git is working

    /// `add` connects twice or more: first to clone, then, with the submodule staged, to list the tags.
    /// `browse` lists them first and then clones.
    @Test(arguments: ["add", "browse"], [1, 2])
    func whileGitDownloadsStopsGitAndLeavesNothing(_ command: String, connection: Int) throws {
        let setup = try SkillsRepoFixture()
        let url = try slowGammaOrigin(setup, stopsAt: connection)
        let before = try RepoState(setup)
        defer { _ = try? setup.fixture.write("ssh/go-on", "") }

        try runOnTerminal(setup, [command, url], interruptOnce: "ssh/waiting", status: 130)
        try expectEnded(setup, "ssh/waiting")
        #expect(try RepoState(setup) == before)
        #expect(!setup.fixture.exists("repo/tmp/laiaskills-browse"))
        for lock in ["index.lock", "config.lock"] { #expect(!setup.fixture.exists("repo/.git/\(lock)")) }
    }

    @Test func whileGitDownloadsIntoALeftoverGitFolderKeepsItAndItsWork() throws {
        let setup = try SkillsRepoFixture()
        let url = try slowGammaOrigin(setup, stopsAt: 1)
        try setup.fixture.write("ssh/go-on", "") // Not yet.
        #expect(try laiaskills(setup, "add", url, "--skill", "gamma").status == 0)
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        let mine = try SourceCleanupCLITests().leaveGitFolderBehind(setup)
        for file in ["go-on", "waiting", "connection-1"] { try FileManager.default.removeItem(at: setup.fixture.url("ssh/\(file)")) }
        let before = try RepoState(setup)
        defer { _ = try? setup.fixture.write("ssh/go-on", "") }

        try runOnTerminal(setup, ["add", url], interruptOnce: "ssh/waiting", status: 130)
        #expect(try RepoState(setup) == before)
        #expect(try setup.fixture.git("rev-parse", "mine", in: gitFolder) == mine)
    }

    // MARK: while upgrade works, or add installs

    @Test(arguments: ["checkout", "blob"])
    func whileUpgradeWorksPutsThePinBack(_ gitCommand: String) throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        let before = try RepoState(setup)
        try runOnTerminal(setup, ["upgrade", "beta", "--yes"], interruptOnce: "waiting", status: 130,
                          environment: try gitThatWaits(setup, at: gitCommand))
        #expect(try RepoState(setup) == before)
        #expect(try leftovers(setup) == [])

        #expect(try laiaskills(setup, "upgrade", "beta", "--yes", "--commit").status == 0)
        #expect(try lastSubject(setup) == "chore(third-party): bump o__beta to v1.1.0")
    }

    @Test func whileUpgradeWorksKeepsEditsInTheSource() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.write("repo/third-party/o__beta/MINE.md", "mine")
        let file = try setup.fixture.git("ls-files", in: "repo/third-party/o__beta").split(separator: "\n").first { $0.contains("README") }
        let edited = "repo/third-party/o__beta/\(try #require(file))"
        try setup.fixture.write(edited, "mine")
        try runOnTerminal(setup, ["upgrade", "beta", "--yes"], interruptOnce: "waiting", status: 130,
                          environment: try gitThatWaits(setup, at: "blob"))
        #expect(try setup.fixture.read(edited) == "mine")
        #expect(setup.fixture.exists("repo/third-party/o__beta/MINE.md"))
        #expect(try setup.fixture.git("diff", "--cached", "--name-only", in: "repo").isEmpty)
    }

    @Test func whileTheAgentWorksStopsItAndKeepsItsEdits() throws {
        let setup = try SkillsRepoFixture()
        try addFirstPartyUpstream(setup, validatorExit: 0)
        let agent = setup.fixture.url("agent.sh")
        try (String(contentsOf: agent, encoding: .utf8) + """

        echo $$ > "\(setup.fixture.url("writing").path)" && mv "\(setup.fixture.url("writing").path)" "\(setup.fixture.url("waiting").path)"
        while [ -d "\(setup.repo.path)" ]; do sleep 0.05; done

        """).write(to: agent, atomically: true, encoding: .utf8)

        try runOnTerminal(setup, ["upgrade", "first-party/alpha/upstream", "--yes"], interruptOnce: "waiting", status: 130)
        try expectEnded(setup, "waiting")
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo") == "M first-party/alpha/skills/alpha/SKILL.md")
        #expect(try setup.fixture.git("diff", "--cached", "--name-only", in: "repo").isEmpty)
        #expect(!setup.fixture.exists("repo/.git/laiaskills/pending.json"))
    }

    @Test func whileAddInstallsLeavesASkillThatSyncFinishes() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try runOnTerminal(setup, ["add", url, "--skill", "gamma"], interruptOnce: "waiting", status: 130,
                          environment: try gitThatWaits(setup, at: "blob"))
        #expect(try leftovers(setup) == [])

        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(setup.fixture.exists("home/.agents/skills/gamma/SKILL.md"))
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
    }

    /// A PATH whose `git` stops once, at the first use of `command`, after writing its process id to `waiting`.
    private func gitThatWaits(_ setup: SkillsRepoFixture, at command: String) throws -> [String: String] {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let git = try Shell.run(["which", "git"]).stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = setup.fixture.url("bin").path
        let script = try setup.fixture.write("bin/git", """
        #!/bin/sh
        for word; do
            if [ "$word" = \(command) ] && mkdir "\(folder)/once" 2>/dev/null; then
                echo $$ > "\(folder)/writing" && mv "\(folder)/writing" "\(setup.fixture.url("waiting").path)"
                while [ -d "\(folder)" ]; do sleep 0.05; done
            fi
        done
        exec "\(git)" "$@"

        """)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return ["PATH": "\(folder):\(path)"]
    }

    /// Temporary folders `laiaskills` left next to the installed skills.
    private func leftovers(_ setup: SkillsRepoFixture) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: setup.fixture.url("home/.agents/skills").path)
            .filter { $0.hasPrefix(".laiaskills-") }
    }

    /// Checks that the process whose id is in `file` has ended. In a container whose first process doesn't collect
    /// ended orphans, it stays as a zombie (state Z).
    private func expectEnded(_ setup: SkillsRepoFixture, _ file: String) throws {
        let process = try #require(pid_t(setup.fixture.read(file).trimmingCharacters(in: .whitespacesAndNewlines)))
        let state = (try? String(contentsOfFile: "/proc/\(process)/stat", encoding: .utf8)) ?? ""
        #expect(kill(process, 0) != 0 || state.contains(") Z "), "still running after the command ended: \(state)")
    }

    /// `gammaOrigin` over ssh, with a script for ssh that runs git's command on this machine. Connection number
    /// `stopsAt` writes its process id to `ssh/waiting` and waits for `ssh/go-on`.
    private func slowGammaOrigin(_ setup: SkillsRepoFixture, stopsAt connection: Int) throws -> String {
        _ = try gammaOrigin(setup)
        let folder = setup.fixture.url("ssh").path
        let script = try setup.fixture.write("ssh/ssh", """
        #!/bin/sh
        number=1
        while ! mkdir "\(folder)/connection-$number" 2>/dev/null; do number=$((number + 1)); done
        if [ $number = \(connection) ]; then
            echo $$ > "\(folder)/writing" && mv "\(folder)/writing" "\(folder)/waiting"
            while [ ! -e "\(folder)/go-on" ]; do sleep 0.05; done
        fi
        for command; do :; done
        exec sh -c "$command"

        """)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try setup.fixture.write("home/.gitconfig", """
        [core]
            sshCommand = '\(script.path)'
        [ssh]
            variant = ssh
        """)
        return "ssh://localhost\(setup.fixture.url("origins/acme/gamma").path)"
    }

    private typealias RepoState = SourceCleanupCLITests.RepoState
    private let gitFolder = "repo/.git/modules/\(SourceCleanupCLITests.gamma)"
}

private let ctrlC = "\u{03}"

private struct TerminalError: Error, CustomStringConvertible {
    let description: String
}

/// Runs the built binary with a pseudo-terminal of its own. Each step waits for its text to show up after
/// the previous step's, then types its keys; `interruptOnce` types Ctrl-C when that file shows up. Kills the
/// process and throws when it isn't done in time.
///
/// On Linux it is done, and killed, once `deletesLast` is gone: after Ctrl-C in a menu, glibc's `exit` runs the
/// cleanups and then waits for the lock on stdin, which Noora's read holds on another thread until a key is typed.
private func runOnTerminal(_ setup: SkillsRepoFixture, _ arguments: [String], _ steps: [(text: String, keys: String)] = [],
                           interruptOnce: String? = nil, deletesLast: String? = nil, status expected: Int32 = 0,
                           environment: [String: String] = [:], timeoutSeconds: Int = 180) throws {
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
        + isolatedEnvironment(setup, environment) + ["TERM=xterm", binary.path] + arguments + ["--repo", setup.repo.path]
    var argv = command.map { strdup($0) } + [nil]
    defer { argv.forEach { free($0) } }
    var pid = pid_t()
    let spawned = posix_spawn(&pid, "/bin/sh", nil, &attributes, &argv, environ)
    guard spawned == 0 else { throw TerminalError(description: "posix_spawn failed: \(spawned)") }

    let deadline = ContinuousClock.now + .seconds(timeoutSeconds)
    var steps = steps[...]
    var interruptOnce = interruptOnce
    var screen = Data()
    var searched = 0
    var buffer = [UInt8](repeating: 0, count: 4096)
    var status: Int32 = 0
    // Keep reading until it has ended: on macOS a process can't exit while its terminal has unread output.
    while waitpid(pid, &status, WNOHANG) == 0 {
        #if canImport(Glibc)
        if steps.isEmpty, let deletesLast, !setup.fixture.exists(deletesLast) {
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
        if let file = interruptOnce, setup.fixture.exists(file) {
            interruptOnce = nil
            _ = write(terminal, ctrlC, 1)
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
    guard steps.isEmpty, interruptOnce == nil else {
        throw TerminalError(description: "ended before \"\(steps.first?.text ?? interruptOnce!)\": \(String(decoding: screen, as: UTF8.self))")
    }
    // A wait status: the exit code is in the second byte, a signal that killed the process in the first.
    #expect(status == expected << 8, "\(String(decoding: screen, as: UTF8.self))")
}
