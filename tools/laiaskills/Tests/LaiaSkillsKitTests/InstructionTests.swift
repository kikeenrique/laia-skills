import Foundation
import LaiaSkillsKit
import LaiaSkillsTestSupport
import Testing

@Suite struct InstructionTests {
    @Test func customAgentDirectoriesAndAgentSpecificUpdates() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let repo = try Repository(root: setup.repo)
        let environment = Environment(home: setup.home, variables: [
            "CODEX_HOME": fixture.url("custom/codex").path,
            "CLAUDE_CONFIG_DIR": fixture.url("custom/claude").path,
            "XDG_CONFIG_HOME": fixture.url("custom/config").path,
            "VIBE_HOME": fixture.url("custom/vibe").path,
        ])
        func plan() throws -> [InstructionChange] {
            try Instructions.plan(repo: repo, environment: environment)
        }

        #expect(try plan().isEmpty)
        try fixture.write("repo/tools/config/global-agents.md", "Shared\n")
        for change in try plan() {
            #expect(change.action == "install")
            try change.apply()
        }
        for path in ["codex/AGENTS.md", "claude/CLAUDE.md", "config/opencode/AGENTS.md", "vibe/AGENTS.md"] {
            #expect(try fixture.read("custom/\(path)") == "Shared\n")
        }
        try fixture.write("repo/tools/config/instructions/claude.md", "Claude only\n")
        let changes = try plan()
        #expect(changes.map(\.name) == ["claude"])
        let update = try #require(changes.first)
        #expect(update.action == "update")
        try update.apply()
        #expect(try fixture.read("custom/claude/CLAUDE.md") == "Shared\n\nClaude only\n")
        #expect(try plan().isEmpty)
    }

    @Test func adoptionRejectsCollidingTargets() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let repo = try Repository(root: setup.repo)
        try fixture.write("repo/tools/config/global-agents.md", "Shared\n")
        let collision = Environment(home: setup.home, variables: ["VIBE_HOME": fixture.url("home/.codex").path])
        #expect(throws: (any Error).self) {
            try Instructions.plan(repo: repo, environment: collision, adopt: true)
        }
    }

    @Test(arguments: [false, true])
    func destinationsThatAreNotRegularFilesBlockOnlyTheirAgent(adopt: Bool) throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let repo = try Repository(root: setup.repo)
        try fixture.write("repo/tools/config/global-agents.md", "Shared\n")
        try fixture.write("home/dotfiles/CLAUDE.md", "Personal\n")
        try fixture.symlink("home/.claude/CLAUDE.md", to: "../dotfiles/CLAUDE.md")
        try fixture.symlink("home/.codex/AGENTS.md", to: "missing.md")
        try fixture.mkdir("home/.vibe/AGENTS.md")

        let changes = try Instructions.plan(repo: repo, environment: setup.environment, adopt: adopt)
        #expect(changes.map(\.name) == ["codex", "claude", "opencode", "vibe"])
        #expect(changes.map(\.action) == ["conflict", "conflict", "install", "conflict"])
        for (name, path) in ["codex": ".codex/AGENTS.md", "claude": ".claude/CLAUDE.md", "vibe": ".vibe/AGENTS.md"] {
            let change = try #require(changes.first { $0.name == name })
            #expect(change.detail.contains("\(fixture.url("home/\(path)").path) is not a regular file."))
            #expect(!change.detail.contains("--adopt-instructions"))
            #expect(throws: (any Error).self) { try change.apply() }
        }
        try #require(changes.first { $0.name == "opencode" }).apply()

        #expect(try fixture.read("home/.config/opencode/AGENTS.md") == "Shared\n")
        let manager = FileManager.default
        #expect(try manager.destinationOfSymbolicLink(atPath: fixture.url("home/.claude/CLAUDE.md").path)
            == "../dotfiles/CLAUDE.md")
        #expect(try fixture.read("home/dotfiles/CLAUDE.md") == "Personal\n")
        #expect(try manager.destinationOfSymbolicLink(atPath: fixture.url("home/.codex/AGENTS.md").path) == "missing.md")
        #expect(!fixture.exists("home/.codex/missing.md"))
    }

    @Test(arguments: [false, true])
    func unusableInstallRecordsBlockOnlyTheirAgent(adopt: Bool) throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let repo = try Repository(root: setup.repo)
        let records = "home/.agents/.laiaskills/instructions"
        try fixture.write("repo/tools/config/global-agents.md", "Shared\n")
        for change in try Instructions.plan(repo: repo, environment: setup.environment) { try change.apply() }
        try fixture.write("\(records)/codex.json", "not JSON")
        try FileManager.default.removeItem(at: fixture.url("\(records)/vibe.json"))
        try fixture.symlink("\(records)/vibe.json", to: "missing.json")
        try fixture.write("repo/tools/config/global-agents.md", "Revised\n")

        let changes = try Instructions.plan(repo: repo, environment: setup.environment, adopt: adopt)
        #expect(changes.map(\.name) == ["codex", "claude", "opencode", "vibe"])
        #expect(changes.map(\.action) == ["conflict", "update", "update", "conflict"])
        for change in changes where change.action == "conflict" {
            #expect(change.detail.contains(fixture.url("\(records)/\(change.name).json").path))
            #expect(!change.detail.contains("--adopt-instructions"))
        }
        #expect(try fixture.read("home/.codex/AGENTS.md") == "Shared\n")
        #expect(try fixture.read("\(records)/codex.json") == "not JSON")
    }

    @Test func editsAfterPlanningArePreservedEvenDuringAdoption() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let path = "home/.codex/AGENTS.md"
        try fixture.write("repo/tools/config/global-agents.md", "Shared\n")
        try fixture.write(path, "Earlier instructions")
        let repo = try Repository(root: setup.repo)
        let changes = try Instructions.plan(repo: repo, environment: setup.environment, adopt: true)
        let adoption = try #require(changes.first { $0.name == "codex" })
        #expect(adoption.action == "adopt")
        try fixture.write(path, "Newer instructions")
        #expect(throws: (any Error).self) { try adoption.apply() }
        #expect(try fixture.read(path) == "Newer instructions")
    }
}
