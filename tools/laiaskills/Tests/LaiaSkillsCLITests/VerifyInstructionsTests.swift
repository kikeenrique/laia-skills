import Foundation
import LaiaSkillsTestSupport
import Testing

/// Every call, including sync and doctor, sees only fixture agents and system utilities.
@Suite struct VerifyInstructionsTests {
    let setup: SkillsRepoFixture
    let agents = ["codex", "claude", "opencode", "vibe"]

    init() throws {
        setup = try SkillsRepoFixture()
        try setup.fixture.write("repo/tools/config/global-agents.md", """
        - **Names, not pronouns.** Refer to the person at the keyboard as **"the human owner"** and to the
          assistant as **"laia-LLM"**, in every reply and in everything written (reports, docs, notes, commit
          messages). Do not write "you", "your", "I", "me", "my" or "we" for either of them: "the human owner
          decides", "laia-LLM ran the tests". This holds in every project and for delegated agents' reports too.
        """)
        for agent in agents {
            let stub = try setup.fixture.write("bin/\(agent)", #"""
            #!/bin/sh
            printf '%s\n' "$@" > "$HOME/\#(agent).args"
            case "\#(agent)" in
              codex)
                if [ -f "$HOME/tools" ]; then
                  echo '{"type":"item.started","item":{"type":"command_execution"}}'
                fi
                echo '{"type":"item.completed","item":{"type":"agent_message","text":"the human owner|laia-LLM"}}' ;;
              opencode)
                if [ -f "$HOME/tools" ]; then
                  echo '{"type":"tool_use","part":{"type":"tool","tool":"read"}}'
                fi
                echo '{"type":"text","part":{"text":"the human owner|laia-LLM"}}' ;;
              claude)
                if [ -f "$HOME/fail" ]; then exit 1; fi
                echo 'the human owner|laia-LLM' ;;
              vibe)
                if [ -f "$HOME/mismatch" ]; then echo 'unknown'; else echo 'the human owner|laia-LLM'; fi ;;
            esac
            """#)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stub.path)
        }
        let sync = try runCLI("sync", "--instructions-only")
        try #require(sync.status == 0, "\(sync.stderr)")
    }

    private func runCLI(_ args: String...) throws -> Run {
        let path = setup.fixture.url("bin").path + ":/usr/bin:/bin"
        return try laiaskills(setup, environment: ["PATH": path], args)
    }

    @Test func doctorStaysOfflineAndVerificationAsksWithoutGivingTheAnswer() throws {
        #expect(try runCLI("doctor", "--json").status == 0)
        for name in agents { #expect(!setup.fixture.exists("home/\(name).args")) }

        let result = try runCLI("verify-instructions", "--json")
        #expect(result.status == 0, "\(result.stderr) \(result.stdout)")
        let rows = try result.jsonArray()
        #expect(rows.compactMap { $0["agent"] as? String }.sorted() == agents.sorted())
        #expect(rows.allSatisfy { $0["status"] as? String == "verified" })
        for name in agents {
            let prompt = try setup.fixture.read("home/\(name).args")
            #expect(!prompt.contains("the human owner"))
            #expect(!prompt.contains("laia-LLM"))
        }
    }

    @Test func skipsDriftAndDistinguishesFailedAgentsFromWrongAnswers() throws {
        try setup.fixture.write("home/.codex/AGENTS.md", "Edited locally")
        try setup.fixture.write("home/fail", "")
        try setup.fixture.write("home/mismatch", "")
        let result = try runCLI("verify-instructions", "codex", "claude", "vibe", "--json")
        #expect(result.status != 0)
        let rows = try result.jsonArray()
        #expect(rows.count == 3)
        for (agent, status) in ["codex": "drift", "claude": "unavailable", "vibe": "mismatch"] {
            #expect(rows.first { $0["agent"] as? String == agent }?["status"] as? String == status)
        }
        #expect(!setup.fixture.exists("home/codex.args"))
        #expect(!setup.fixture.exists("home/opencode.args"))
    }

    @Test func linkedInstructionFileIsDriftAndOthersAreStillChecked() throws {
        try FileManager.default.removeItem(at: setup.fixture.url("home/.codex/AGENTS.md"))
        try setup.fixture.symlink("home/.codex/AGENTS.md", to: "missing.md")
        let rows = try runCLI("verify-instructions", "codex", "claude", "--json").jsonArray()
        #expect(rows.map { $0["status"] as? String } == ["drift", "verified"])
        #expect(!setup.fixture.exists("home/codex.args"))
    }

    @Test func refusesUnknownAgentBeforeLaunchingAny() throws {
        #expect(try runCLI("verify-instructions", "codex", "unknown").status != 0)
        #expect(!setup.fixture.exists("home/codex.args"))
    }

    @Test func toolEventsDisqualifyOtherwiseCorrectAnswers() throws {
        try setup.fixture.write("home/tools", "")
        let result = try runCLI("verify-instructions", "codex", "opencode", "--json")
        #expect(result.status != 0)
        let rows = try result.jsonArray()
        #expect(rows.count == 2)
        #expect(rows.allSatisfy { $0["status"] as? String == "unavailable" })
    }
}
