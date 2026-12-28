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
              *"Inspect the guide"*)
                [ "$(cat Guide.md)" = "Example project" ] || exit 2
                [ ! -e marker ] || exit 3
                touch marker
                trigger=yes ;;
              *"Draft a runbook"*) trigger=yes ;;
              *) [ ! -e Guide.md ] || exit 4; trigger=no ;;
            esac
            if [ -f "$HOME/skip" ]; then trigger=no; fi
            if [ -f "$HOME/always" ]; then trigger=yes; fi
            if [ "$trigger" = yes ] && [ -f "$HOME/once" ]; then
              if [ -f "$HOME/seen" ]; then trigger=no; else touch "$HOME/seen"; fi
            fi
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
                if [ -f "$HOME/overlap" ]; then
                  echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"call2","name":"Skill","input":{"skill":"beta"}}]}}'
                  echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"call2","is_error":false}]}}'
                fi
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
        for value in ["0", "21", "many"] {
            #expect(try runCLI("verify-skills", "--trials", value).status != 0)
        }
        #expect(!setup.fixture.exists("home/calls"))
    }

    private func configureProject(_ fixture: String) throws {
        try setup.fixture.write("repo/tools/config/skill-probes.json", """
        [
          {"id":"guide","skill":"alpha","shouldTrigger":true,"prompt":"Inspect the guide.","fixture":"\(fixture)"},
          {"id":"note","skill":"alpha","shouldTrigger":false,"prompt":"Rewrite a greeting."},
          {"id":"other","skill":"beta","shouldTrigger":true,"prompt":"Check available flags."}
        ]
        """)
    }

    @Test func repeatedPreviewAndFreshProjectsHonorTheSkillFilter() throws {
        try sync()
        try configureProject("example")
        try setup.fixture.write("repo/tools/config/skill-fixtures/example/Guide.md", "Example project")
        let text = try runCLI("verify-skills", "alpha", "--trials", "2", "--dry-run")
        #expect(text.stdout.contains("4 planned codex sessions"))
        #expect(text.stdout.contains("example"))
        let preview = try runCLI("verify-skills", "alpha", "--trials", "2", "--dry-run", "--json")
        let cases = try preview.jsonArray()
        #expect(cases.compactMap { $0["trial"] as? Int } == [1, 1, 2, 2])
        #expect(cases.compactMap { $0["id"] as? String } == ["guide", "note", "guide", "note"])
        #expect(cases.compactMap { $0["fixture"] as? String } == ["example", "example"])
        #expect(!setup.fixture.exists("home/calls"))
        let live = try runCLI("verify-skills", "alpha", "--trials", "2", "--json")
        try #require(live.status == 0, "\(live.stdout) \(live.stderr)")
        #expect(try live.jsonArray().compactMap { $0["trial"] as? Int } == [1, 1, 2, 2])
        #expect(try setup.fixture.read("home/calls") == "codex\ncodex\ncodex\ncodex\n")
        #expect(!setup.fixture.exists("repo/tools/config/skill-fixtures/example/marker"))
    }

    @Test func oneCaseRunsAloneAndItsRawOutputIsKept() throws {
        try sync()
        let folder = setup.fixture.url("kept").path
        let result = try runCLI("verify-skills", "--case", "runbook", "--keep-output", folder, "--json")
        try #require(result.status == 0, "\(result.stdout) \(result.stderr)")
        #expect(try result.jsonArray().compactMap { $0["id"] as? String } == ["runbook"])
        #expect(try setup.fixture.read("home/calls") == "codex\n")
        #expect(try setup.fixture.read("kept/codex-runbook-1.jsonl").contains("alpha/SKILL.md"))
        #expect(try runCLI("verify-skills", "--case", "unknown", "--dry-run").status != 0)
    }

    @Test func filteredSkillsStillCountAsOverlaps() throws {
        try #require(try runCLI("sync", "alpha", "beta").status == 0)
        try configureProject("example")
        try setup.fixture.write("repo/tools/config/skill-fixtures/example/Guide.md", "Example project")
        try setup.fixture.write("home/overlap", "")
        let result = try runCLI("verify-skills", "alpha", "--agent", "claude", "--trials", "2", "--summary", "--json")
        #expect(result.status == 1)
        let report = try result.jsonObject()
        let rows = try #require(report["results"] as? [[String: Any]])
        #expect(rows.compactMap { $0["extras"] as? [String] } == [["beta"], [], ["beta"], []])
        let summary = try #require(report["summary"] as? [[String: Any]])
        try #require(summary.count == 1)
        let row = summary[0]
        #expect(row["skill"] as? String == "alpha")
        #expect(row["hits"] as? Int == 2)
        #expect(row["positives"] as? Int == 2)
        #expect(row["negatives"] as? Int == 2)
        #expect(row["falseHits"] as? Int == 0)
        #expect(row["overlaps"] as? Int == 2)
        #expect(row["excluded"] as? Int == 0)
        #expect(row["selectionRate"] as? Double == 1)
        #expect(row["falsePositiveRate"] as? Double == 0)
    }

    @Test func invalidFixtureStopsBeforeAnyProviderCall() throws {
        try sync()
        let root = "repo/tools/config/skill-fixtures"
        try setup.fixture.write("\(root)/unsafe/script.sh", "exit 1")
        try setup.fixture.write("\(root)/linked/guide.md", "Example project")
        try setup.fixture.symlink("\(root)/linked/alias.md", to: "guide.md")
        try setup.fixture.write("\(root)/large/guide.md", String(repeating: "a", count: 64 * 1024))
        try setup.fixture.write("\(root)/large/extra.txt", "b")
        try setup.fixture.write("\(root)/hidden/guide.md", "Example project")
        try setup.fixture.write("\(root)/hidden/.private.txt", "Hidden")
        let invalid = try setup.fixture.write("\(root)/invalid/guide.md", "")
        try Data([0xff]).write(to: invalid)
        for name in ["../escape", "missing", "unsafe", "linked", "large", "hidden", "invalid"] {
            try configureProject(name)
            #expect(try runCLI("verify-skills", "alpha", "--dry-run").status != 0)
            #expect(try runCLI("verify-skills", "alpha").status != 0)
        }
        #expect(!setup.fixture.exists("home/calls"))
    }

    @Test func selectionRateCountsOneHitAcrossTwoTrials() throws {
        try sync()
        try setup.fixture.write("home/once", "")
        let result = try runCLI("verify-skills", "--trials", "2", "--summary", "--json")
        #expect(result.status == 1)
        let report = try result.jsonObject()
        let summary = try #require(report["summary"] as? [[String: Any]])
        #expect(summary.first?["hits"] as? Int == 1)
        #expect(summary.first?["positives"] as? Int == 2)
        #expect(summary.first?["selectionRate"] as? Double == 0.5)
    }

    @Test func textSummaryShowsDenominatorsAndExclusions() throws {
        try sync()
        try setup.fixture.write("home/skip", "")
        let text = try runCLI("verify-skills")
        #expect(text.status == 1)
        #expect(text.stdout.contains("0/1 (0.0%)"))
        #expect(text.stdout.contains("0/0 (n/a)"))
        #expect(text.stdout.contains("Excluded"))
        let report = try runCLI("verify-skills", "--json", "--summary").jsonObject()
        let summary = try #require(report["summary"] as? [[String: Any]])
        #expect(summary.first?["excluded"] as? Int == 1)
        #expect(summary.first?["negatives"] as? Int == 0)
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
