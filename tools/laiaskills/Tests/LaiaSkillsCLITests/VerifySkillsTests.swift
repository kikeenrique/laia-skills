import Foundation
import LaiaSkillsTestSupport
import Testing

@Suite struct VerifySkillsTests {
    let setup: SkillsRepoFixture

    init() throws {
        setup = try SkillsRepoFixture()
        try setup.fixture.write("repo/tools/config/skill-probes.json", """
        [
          {"id":"runbook","skill":"alpha","shouldTrigger":true,"prompt":"Draft a runbook for restoring a database."},
          {"id":"sentence","skill":"alpha","shouldTrigger":false,"prompt":"Rewrite a greeting as one sentence."}
        ]
        """)
        for agent in ["codex", "claude"] {
            let script = try setup.fixture.write("bin/\(agent)", #"""
            #!/bin/sh
            echo "\#(agent)" >> "$HOME/calls"
            if [ -f "$HOME/fail" ]; then
              echo 'private-provider-diagnostic' >&2
              exit 1
            fi
            case "$*" in
              *"Draft a runbook"*) trigger=yes ;;
              *) trigger=no ;;
            esac
            if [ -f "$HOME/skip" ]; then trigger=no; fi
            if [ -f "$HOME/always" ]; then trigger=yes; fi
            if [ "\#(agent)" = codex ]; then
              if [ "$trigger" = yes ]; then
                printf '{"type":"item.completed","item":{"type":"command_execution","command":"cat %s/.agents/skills/alpha/SKILL.md","exit_code":0,"status":"completed","aggregated_output":"---\\nname: alpha\\ndescription: \\"Test skill.\\"\\n---\\n\\n# alpha\\n"}}\n' "$HOME"
              fi
              echo '{"type":"item.completed","item":{"type":"agent_message","text":"Done"}}'
              echo '{"type":"turn.completed","usage":{}}'
            else
              if [ "$trigger" = yes ]; then
                echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"call1","name":"Skill","input":{"skill":"alpha"}}]}}'
                echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"call1","is_error":false,"content":"Launching skill: alpha"}]}}'
              fi
              echo '{"type":"result","subtype":"success","is_error":false,"result":"Done"}'
            fi
            """#)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        }
    }

    private func runCLI(_ args: String...) throws -> Run {
        let path = setup.fixture.url("bin").path + ":/usr/bin:/bin"
        return try laiaskills(setup, environment: ["PATH": path], args)
    }

    private func sync() throws {
        let result = try runCLI("sync", "alpha")
        try #require(result.status == 0, "\(result.stderr)")
    }

    @Test func previewAndInvalidFiltersNeverLaunchAgents() throws {
        try sync()
        let preview = try runCLI("verify-skills", "alpha", "--dry-run", "--json")
        try #require(preview.status == 0)
        let rows = try preview.jsonArray()
        #expect(rows.compactMap { $0["shouldTrigger"] as? Bool } == [true, false])
        #expect(rows.first?["prompt"] as? String == "Draft a runbook for restoring a database.")
        #expect(try runCLI("verify-skills", "alpha", "unknown").status != 0)
        #expect(try runCLI("verify-skills", "alpha", "alpha").status != 0)
        #expect(try runCLI("verify-skills", "--agent", "unknown").status != 0)
        #expect(!setup.fixture.exists("home/calls"))
    }

    @Test func missingAndEditedCopiesBlockBothCases() throws {
        for installed in [false, true] {
            if installed {
                try sync()
                try setup.fixture.write("home/.agents/skills/alpha/SKILL.md", "Edited locally")
            }
            let result = try runCLI("verify-skills", "--json")
            #expect(result.status == 1)
            #expect(try result.jsonArray().compactMap { $0["status"] as? String } == ["drift", "drift"])
            #expect(!setup.fixture.exists("home/calls"))
        }
    }

    @Test func eachAgentPassesPositiveAndNegativeCases() throws {
        try sync()
        for agent in ["codex", "claude"] {
            let result = try runCLI("verify-skills", "alpha", "--agent", agent, "--json")
            try #require(result.status == 0, "\(result.stdout) \(result.stderr)")
            let rows = try result.jsonArray()
            #expect(rows.compactMap { $0["agent"] as? String } == [agent, agent])
            #expect(rows.compactMap { $0["status"] as? String } == ["verified", "verified"])
            #expect(rows.compactMap { $0["observed"] as? [String] } == [["alpha"], []])
        }
        #expect(try setup.fixture.read("home/calls") == "codex\ncodex\nclaude\nclaude\n")
    }

    @Test func unexpectedActivationFailsTheNegativeCase() throws {
        try sync()
        try setup.fixture.write("home/always", "")
        let result = try runCLI("verify-skills", "--json")
        #expect(result.status == 1)
        let rows = try result.jsonArray()
        #expect(rows.compactMap { $0["agent"] as? String } == ["codex", "codex"])
        #expect(rows.compactMap { $0["status"] as? String } == ["verified", "mismatch"])
        #expect(rows.compactMap { $0["observed"] as? [String] } == [["alpha"], ["alpha"]])
    }

    @Test func missedTriggerAndProviderFailureAreDistinct() throws {
        try sync()
        try setup.fixture.write("home/skip", "")
        let mismatch = try runCLI("verify-skills", "--json")
        #expect(mismatch.status == 1)
        #expect(try mismatch.jsonArray().compactMap { $0["status"] as? String } == ["mismatch", "inconclusive"])
        try setup.fixture.write("home/fail", "")
        let failure = try runCLI("verify-skills", "--json")
        #expect(failure.status == 1)
        #expect(try failure.jsonArray().compactMap { $0["status"] as? String } == ["unavailable", "unavailable"])
        #expect(!(failure.stdout + failure.stderr).contains("private-provider-diagnostic"))
        // Two checks for the mismatch, then stop after the first provider failure.
        #expect(try setup.fixture.read("home/calls") == "codex\ncodex\ncodex\n")
    }
}
