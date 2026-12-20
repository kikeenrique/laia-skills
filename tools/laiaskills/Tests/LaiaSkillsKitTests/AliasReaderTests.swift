import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

@Suite struct AliasReaderTests {
    @Test func inspectorUsesRecordedNameUntilMigration() throws {
        let setup = try SkillsRepoFixture()
        var (installer, skills) = try setup.installer()
        try installer.install(try #require(skills["beta"]))
        try setup.fixture.write("repo/skills.json", """
        {"skills": {"alpha": {"source": "first-party"}, "beta": {"source": "third-party/o__beta", "installAs": "local-beta"}}}
        """)
        let (repo, resolved) = try setup.load()
        let inspector = InstallInspector(agents: repo.agents, environment: setup.environment, manifest: repo.manifest)
        let mirror = try #require(inspector.mirrors.first?.url)

        #expect(inspector.installedName(for: "beta") == "beta")
        #expect(inspector.recordedSkill(for: "beta") == "beta")
        #expect(inspector.hubState("beta") == .managed)
        #expect(inspector.mirrorState("beta", in: mirror) == .linked)
        #expect(inspector.hubState(physicalName: "local-beta") == .missing)
        #expect(inspector.mirrorState(physicalName: "local-beta", in: mirror) == .missing)

        let findings = Doctor.run(repo: repo, submodules: try Submodules.load(repo: repo.root), skills: resolved,
                                  inspector: inspector, environment: setup.environment)
        #expect(findings.contains { $0.message.contains("needs migration to `local-beta`") })
    }

    @Test func localNamesInDoctorAndLockPruning() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.write("repo/skills.json", """
        {"skills": {"alpha": {"source": "first-party"}, "beta": {"source": "third-party/o__beta", "installAs": "local-beta"}}}
        """)
        var (installer, skills) = try setup.installer()
        try installer.install(try #require(skills["beta"]))
        try setup.fixture.skill("home/.agents/skills/beta", name: "beta")
        try setup.fixture.write("home/.agents/.skill-lock.json", """
        {"skills": {"beta": {}, "local-beta": {}, "missing": {}}}
        """)
        let (repo, resolved) = try setup.load()
        let inspector = InstallInspector(agents: repo.agents, environment: setup.environment, manifest: repo.manifest)
        let mirror = try #require(inspector.mirrors.first?.url)

        #expect(inspector.installedName(for: "beta") == "local-beta")
        #expect(inspector.recordedSkill(for: "local-beta") == "beta")
        #expect(inspector.hubState("beta") == .managed)
        #expect(inspector.hubState(physicalName: "beta") == .foreign)
        #expect(inspector.hubState(physicalName: "local-beta") == .managed)
        #expect(inspector.mirrorState("beta", in: mirror) == .linked)
        #expect(inspector.mirrorState(physicalName: "beta", in: mirror) == .missing)

        let imports = Importer.plan(environment: setup.environment, repo: repo)
        #expect(imports.first { $0.name == "local-beta" }?.disposition == .managed)
        #expect(LockPruner.plan(repo: repo, inspector: inspector, environment: setup.environment) == [
            PruneItem(name: "local-beta", reason: .managed),
            PruneItem(name: "missing", reason: .notInstalled),
        ])

        try FileManager.default.removeItem(at: mirror.appendingPathComponent("local-beta"))
        let findings = Doctor.run(repo: repo, submodules: try Submodules.load(repo: repo.root), skills: resolved,
                                  inspector: inspector, environment: setup.environment)
        #expect(findings.contains { $0.message.contains("original folder `beta` still exists") })
        #expect(findings.contains { $0.message.contains("`local-beta` has no link to the hub copy") })
        #expect(!findings.contains { $0.message.contains("needs migration") })
    }

    @Test func catalogReservesAliasedName() {
        let result = CatalogResult(source: "other/source", skillId: "local-beta")
        let skills = ["beta": SkillEntry(source: "third-party/o__beta", installAs: "local-beta")]
        #expect(Catalog.status(of: result, skills: skills, submodules: []) == "name taken")
    }
}
