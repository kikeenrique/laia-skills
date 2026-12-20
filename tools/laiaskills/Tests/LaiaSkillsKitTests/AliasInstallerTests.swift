import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

@Suite struct AliasInstallerTests {
    private func configure(_ setup: SkillsRepoFixture, alpha: String? = nil, beta: String? = nil,
                           disabledAlpha: Bool = false) throws {
        let manifest = SkillsManifest(skills: [
            "alpha": SkillEntry(source: "first-party", disabled: disabledAlpha, installAs: alpha),
            "beta": SkillEntry(source: "third-party/o__beta", installAs: beta),
        ])
        try manifest.write(to: setup.repo.appendingPathComponent("skills.json"))
    }

    @Test func migratesLegacyCopyAndRevertsThroughRenames() throws {
        let setup = try SkillsRepoFixture()
        var (installer, skills) = try setup.installer()
        let original = try installer.install(try #require(skills["alpha"]))
        #expect(original.installedName == nil)

        for alias in ["local-alpha", "renamed-alpha", "alpha"] {
            let previous = installer.installedName(for: "alpha")
            try configure(setup, alpha: alias == "alpha" ? nil : alias)
            (installer, skills) = try setup.installer()
            let alpha = try #require(skills["alpha"])
            #expect(installer.status(of: alpha) == .notSynced)
            #expect(installer.installedName(for: "alpha") == previous)
            let record = try installer.install(alpha)
            #expect(record.tree == original.tree)
            #expect(installer.status(of: alpha) == .upToDate)
            #expect(installer.installedName(for: "alpha") == alias)
            #expect(try setup.fixture.read("home/.agents/skills/\(alias)/SKILL.md").contains("name: \(alias)\n"))
            #expect(!setup.fixture.exists("home/.agents/skills/\(previous)"))
            #expect(!setup.fixture.exists("home/.claude/skills/\(previous)"))
            #expect(try FileManager.default.destinationOfSymbolicLink(
                atPath: setup.fixture.url("home/.claude/skills/\(alias)").path) == "../../.agents/skills/\(alias)")
            #expect(InstallState.load(setup.environment)?.skills["alpha"] == record)
        }
    }

    @Test func editedLegacyCopyNeedsForceAndForeignTargetNeedsConsent() throws {
        let setup = try SkillsRepoFixture()
        var (installer, skills) = try setup.installer()
        try installer.install(try #require(skills["alpha"]))
        try setup.fixture.write("home/.agents/skills/alpha/SKILL.md", "local edit")
        try setup.fixture.skill("home/.agents/skills/local-alpha", name: "foreign")
        try configure(setup, alpha: "local-alpha")
        (installer, skills) = try setup.installer()
        let alpha = try #require(skills["alpha"])
        #expect(installer.status(of: alpha) == .modified(["SKILL.md"]))
        #expect(installer.plan([alpha], force: false).first?.action == .skipModified(["SKILL.md"]))
        #expect(installer.plan([alpha], force: true).first?.action == .replaceForeign)
        #expect(throws: PinError.self) { try installer.install(alpha) }
        #expect(try setup.fixture.read("home/.agents/skills/alpha/SKILL.md") == "local edit")
        #expect(try setup.fixture.read("home/.agents/skills/local-alpha/SKILL.md").contains("name: foreign"))
        try installer.install(alpha, allowForeignMigration: true)
        #expect(installer.status(of: alpha) == .upToDate)
        #expect(try FileManager.default.contentsOfDirectory(atPath: installer.backups.path).count == 2)
    }

    @Test func freshAliasPreservesUnmanagedCanonicalAndRequiresForeignMirrorConsent() throws {
        let setup = try SkillsRepoFixture()
        try configure(setup, alpha: "local-alpha")
        try setup.fixture.skill("home/.agents/skills/alpha", name: "foreign")
        try setup.fixture.symlink("home/.claude/skills/alpha", to: "../../.agents/skills/alpha")
        try setup.fixture.symlink("home/.claude/skills/local-alpha", to: "../../.agents/skills/alpha")
        var (installer, skills) = try setup.installer()
        let alpha = try #require(skills["alpha"])
        #expect(installer.status(of: alpha) == .foreign)
        #expect(throws: PinError.self) { try installer.install(alpha) }
        try installer.install(alpha, allowForeignMigration: true)
        #expect(try setup.fixture.read("home/.agents/skills/alpha/SKILL.md").contains("name: foreign"))
        #expect(setup.fixture.exists("home/.claude/skills/alpha"))
        #expect(installer.mirrorsLinked(alpha))
        #expect(try FileManager.default.contentsOfDirectory(atPath: installer.backups.path).count == 1)

        // Disable after a manifest rename: removal still uses the physical recorded name.
        try configure(setup, alpha: "other-alpha", disabledAlpha: true)
        (installer, skills) = try setup.installer()
        #expect(installer.plan([try #require(skills["alpha"])], force: false).first?.action == .remove)
        try installer.uninstall("alpha")
        #expect(!setup.fixture.exists("home/.agents/skills/local-alpha"))
        #expect(!setup.fixture.exists("home/.claude/skills/local-alpha"))
        #expect(setup.fixture.exists("home/.agents/skills/alpha"))
        #expect(setup.fixture.exists("home/.claude/skills/alpha"))
    }

    @Test func stalePhysicalOwnerCannotBeOverwrittenEvenWithConsent() throws {
        let setup = try SkillsRepoFixture()
        try configure(setup, alpha: "shared-alias")
        var (installer, skills) = try setup.installer()
        try installer.install(try #require(skills["alpha"]))
        try configure(setup, beta: "shared-alias")
        (installer, skills) = try setup.installer()
        let beta = try #require(skills["beta"])
        guard case .error = installer.status(of: beta) else {
            Issue.record("Expected a recorded folder ownership conflict")
            return
        }
        #expect(throws: PinError.self) { try installer.install(beta, allowForeignMigration: true) }
        #expect(try setup.fixture.read("home/.agents/skills/shared-alias/SKILL.md").contains("# shared-alias"))
        try installer.install(try #require(skills["alpha"]))
        try installer.install(beta)
        #expect(installer.status(of: beta) == .upToDate)
        #expect(installer.installedName(for: "alpha") == "alpha")
        #expect(installer.installedName(for: "beta") == "shared-alias")
    }

    @Test func aliasesRerenderReferencesWithoutChangingPinsAndFollowSubmoduleUpdates() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.write("repo/first-party/alpha/skills/alpha/references/notes.md", "Use beta. Keep beta.md and skills/beta.")
        try setup.fixture.git("add", ".", in: "repo")
        try setup.fixture.git("commit", "--quiet", "-m", "reference beta", in: "repo")
        var (installer, skills) = try setup.installer()
        let original = try installer.install(try #require(skills["alpha"]))
        try configure(setup, beta: "local-beta")
        (installer, skills) = try setup.installer()
        let alpha = try #require(skills["alpha"])
        let beta = try #require(skills["beta"])
        #expect(installer.status(of: alpha) == .notSynced)
        let rendered = try installer.install(alpha)
        #expect(rendered.tree == original.tree)
        #expect(rendered.renderedAliases == ["beta": "local-beta"])
        #expect(try setup.fixture.read("home/.agents/skills/alpha/references/notes.md") == "Use local-beta. Keep beta.md and skills/beta.")
        #expect(try installer.install(beta).tag == "v1.0.0")
        try setup.fixture.git("checkout", "--quiet", "v1.1.0", in: "repo/third-party/o__beta")
        try setup.fixture.git("add", "third-party/o__beta", in: "repo")
        (installer, skills) = try setup.installer()
        let updatedBeta = try #require(skills["beta"])
        #expect(installer.status(of: updatedBeta) == .notSynced)
        #expect(try installer.install(updatedBeta).tag == "v1.1.0")
        #expect(setup.fixture.exists("home/.agents/skills/local-beta/references/notes.md"))
    }
}
