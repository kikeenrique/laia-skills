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

    @Test func adoptionRejectsCollidingTargetsAndSymlinks() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let repo = try Repository(root: setup.repo)
        try fixture.write("repo/tools/config/global-agents.md", "Shared\n")
        let collision = Environment(home: setup.home, variables: ["VIBE_HOME": fixture.url("home/.codex").path])
        #expect(throws: (any Error).self) {
            try Instructions.plan(repo: repo, environment: collision, adopt: true)
        }
        try fixture.symlink("home/.codex/AGENTS.md", to: "missing.md")
        #expect(throws: (any Error).self) {
            try Instructions.plan(repo: repo, environment: setup.environment, adopt: true)
        }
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
