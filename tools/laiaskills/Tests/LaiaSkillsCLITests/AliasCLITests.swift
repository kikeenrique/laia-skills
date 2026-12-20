import Foundation
import LaiaSkillsKit
import LaiaSkillsTestSupport
import Testing

@Suite struct AliasCLITests {
    @Test func syncMovesManagedNamesAndPatchCaptureUsesCanonicalNames() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        try #require(try laiaskills(setup, "sync", "--yes").status == 0)
        var manifest = try Repository(root: setup.repo).manifest
        manifest.skills["beta"]?.installAs = "beta-local"
        let manifestURL = setup.repo.appendingPathComponent("skills.json")
        try manifest.write(to: manifestURL)
        let sync = try laiaskills(setup, "sync", "--yes")
        try #require(sync.status == 0, "\(sync.stderr)")
        #expect(!fixture.exists("home/.agents/skills/beta"))
        #expect(!fixture.exists("home/.claude/skills/beta"))
        #expect(try fixture.read("home/.agents/skills/beta-local/SKILL.md").contains("name: beta-local"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url("home/.claude/skills/beta-local").path)
            == "../../.agents/skills/beta-local")

        let rows = try laiaskills(setup, "list", "--all", "--json").jsonArray()
        #expect(rows.compactMap { $0["name"] as? String } == ["alpha", "beta"])
        let beta = rows.first { $0["name"] as? String == "beta" }
        #expect(beta?["installAs"] as? String == "beta-local")
        #expect(beta?["hub"] as? String == "up to date")
        let shown = try laiaskills(setup, "show", "beta", "--json").jsonObject()
        #expect(shown["name"] as? String == "beta")
        #expect(shown["installAs"] as? String == "beta-local")
        #expect((shown["hub"] as? String)?.hasSuffix("/beta-local") == true)
        let doctor = try laiaskills(setup, "doctor", "--json").jsonArray()
        #expect(!doctor.contains { ($0["message"] as? String)?.contains("beta-local") == true })

        let installed = "home/.agents/skills/beta-local/SKILL.md"
        try fixture.write(installed, try fixture.read(installed) + "\nUse beta-local explicitly.\n")
        let patch = try laiaskills(setup, "patch", "beta", "-m", "add notes", "--json")
        try #require(patch.status == 0, "\(patch.stderr)")
        #expect(try fixture.read("repo/patches/beta/0001-add-notes.patch").contains("+Use beta explicitly."))
        #expect(try fixture.read(installed).contains("Use beta-local explicitly."))

        manifest.skills["beta"]?.installAs = nil
        try manifest.write(to: manifestURL)
        try #require(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(!fixture.exists("home/.agents/skills/beta-local"))
        #expect(try fixture.read("home/.agents/skills/beta/SKILL.md").contains("Use beta explicitly."))
        manifest.skills["beta"]?.installAs = "beta-local"
        try manifest.write(to: manifestURL)
        try #require(try laiaskills(setup, "sync", "--yes").status == 0)
        let removal = try laiaskills(setup, "remove", "beta", "--yes")
        try #require(removal.status == 0, "\(removal.stderr)")
        #expect(!fixture.exists("home/.agents/skills/beta-local"))
        #expect(!fixture.exists("home/.claude/skills/beta-local"))
    }

    @Test func verifySkillsScoresInstalledAliasAsCanonicalSkill() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        var manifest = try Repository(root: setup.repo).manifest
        manifest.skills["alpha"]?.installAs = "alpha-local"
        try manifest.write(to: setup.repo.appendingPathComponent("skills.json"))
        try fixture.write("repo/tools/config/skill-probes.json", """
        [{"id":"runbook","skill":"alpha","shouldTrigger":true,"prompt":"Draft a runbook."}]
        """)
        let script = try fixture.write("bin/codex", #"""
        #!/bin/sh
        printf '{"type":"item.completed","item":{"type":"command_execution","command":"cat %s/.agents/skills/alpha-local/SKILL.md","exit_code":0,"status":"completed","aggregated_output":"---\\nname: alpha-local\\ndescription: \\"Test skill.\\"\\n---\\n\\n# alpha-local\\n"}}\n' "$HOME"
        echo '{"type":"item.completed","item":{"type":"agent_message","text":"Done"}}'
        echo '{"type":"turn.completed","usage":{}}'
        """#)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        try #require(try laiaskills(setup, "sync", "alpha").status == 0)
        let path = fixture.url("bin").path + ":/usr/bin:/bin"
        let result = try laiaskills(setup, environment: ["PATH": path], ["verify-skills", "alpha", "--json"])
        try #require(result.status == 0, "\(result.stdout) \(result.stderr)")
        let rows = try result.jsonArray()
        #expect(rows.compactMap { $0["status"] as? String } == ["verified"])
        #expect(rows.compactMap { $0["observed"] as? [String] } == [["alpha"]])
    }
}
