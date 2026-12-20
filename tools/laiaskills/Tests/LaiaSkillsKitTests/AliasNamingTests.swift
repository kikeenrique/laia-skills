import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

@Suite struct AliasNamingTests {
    @Test func manifestNamesRoundTripAndReserveDisabledNames() throws {
        let fixture = try Fixture()
        var manifest = SkillsManifest(skills: [
            "alpha": SkillEntry(source: "first-party", installAs: "alpha-local"),
            "beta": SkillEntry(source: "first-party", disabled: true, installAs: "beta-local"),
        ])
        let url = fixture.url("skills.json")
        try manifest.write(to: url)
        let decoded = try JSONDecoder().decode(SkillsManifest.self, from: Data(contentsOf: url))
        #expect(decoded.skills == manifest.skills)
        #expect(decoded.installedName(for: "beta") == "beta-local")
        #expect(decoded.aliases == ["alpha": "alpha-local"])
        manifest.skills["alpha"]?.installAs = "beta"
        #expect(throws: ConfigError.self) { try manifest.validateInstallNames() }
        manifest.skills["alpha"]?.installAs = "beta-local"
        #expect(throws: ConfigError.self) { try manifest.write(to: url) }
        manifest.skills["alpha"]?.installAs = "../bad"
        #expect(throws: ConfigError.self) { try manifest.validateInstallNames() }
    }

    @Test func renderRenamesStandaloneTokensOnly() throws {
        let fixture = try Fixture()
        let original = """
        ---
        name: alpha
        description: Invoke alpha.
        ---
        Use `$alpha`, `beta` and alpha.
        alpha-plus, pre-alpha, alpha.md, prefix_alpha, alpha_suffix
        [alpha](references/alpha.md)
        https://example.com/alpha?q=beta owner/alpha alpha/asset.png
        """
        try fixture.write("skill/SKILL.md", original)
        try fixture.write("skill/agents/openai.yaml", "default_prompt: Use $alpha and $beta")
        try fixture.write("skill/assets/alpha.txt", "alpha")
        try fixture.write("outside.md", "alpha")
        try fixture.symlink("skill/LINK.md", to: "../outside.md")
        let aliases = ["alpha": "alpha-local", "beta": "beta-local"]
        try SkillNaming.render(fixture.url("skill"), aliases: aliases)
        let rendered = try fixture.read("skill/SKILL.md")
        #expect(rendered.contains("name: alpha-local"))
        #expect(rendered.contains("Use `$alpha-local`, `beta-local` and alpha-local."))
        #expect(rendered.contains("alpha-plus, pre-alpha, alpha.md, prefix_alpha, alpha_suffix"))
        #expect(rendered.contains("[alpha-local](references/alpha.md)"))
        #expect(rendered.contains("https://example.com/alpha?q=beta owner/alpha alpha/asset.png"))
        #expect(try fixture.read("skill/agents/openai.yaml") == "default_prompt: Use $alpha-local and $beta-local")
        #expect(try fixture.read("skill/assets/alpha.txt") == "alpha")
        #expect(try fixture.read("outside.md") == "alpha")
        try SkillNaming.render(fixture.url("skill"), aliases: ["alpha-local": "alpha", "beta-local": "beta"])
        #expect(try fixture.read("skill/SKILL.md") == original)
    }

    @Test func patchSaveCanonicalizesRecordedNames() throws {
        let setup = try SkillsRepoFixture()
        let (repository, _) = try setup.load()
        var manifest = repository.manifest
        manifest.skills["beta"]?.installAs = "beta-local"
        try manifest.write(to: setup.repo.appendingPathComponent("skills.json"))
        var (installer, skills) = try setup.installer()
        let beta = try #require(skills["beta"])
        try installer.install(beta)
        let installed = "home/.agents/skills/beta-local/SKILL.md"
        let before = try setup.fixture.read(installed)
        try setup.fixture.write(installed, before + "\nUse beta-local for this operation.\n")
        let newRepository = try Repository(root: setup.repo)
        let file = try Patches.save(skill: beta, reason: "instructions", from: nil, repo: newRepository,
                                    hub: installer.hub, date: "2026-10-04", record: installer.state.skills["beta"])
        let patch = try String(contentsOf: file, encoding: .utf8)
        #expect(patch.contains("+Use beta for this operation."))
        #expect(!patch.contains("beta-local"))
        try installer.install(beta)
        #expect(try setup.fixture.read(installed).contains("Use beta-local for this operation."))
    }

    @Test func patchSaveRejectsAmbiguousReversal() throws {
        let setup = try SkillsRepoFixture()
        let submodule = "repo/third-party/o__beta"
        let source = "\(submodule)/skills/beta/SKILL.md"
        try setup.fixture.write(source, try setup.fixture.read(source) + "\nThe beta-local identifier is unrelated.\n")
        try setup.fixture.git("add", ".", in: submodule)
        try setup.fixture.git("commit", "-m", "add unrelated name", in: submodule)
        try setup.fixture.git("add", "third-party/o__beta", in: "repo")
        var manifest = try Repository(root: setup.repo).manifest
        manifest.skills["beta"]?.installAs = "beta-local"
        try manifest.write(to: setup.repo.appendingPathComponent("skills.json"))
        var (installer, skills) = try setup.installer()
        let beta = try #require(skills["beta"])
        try installer.install(beta)
        let installed = "home/.agents/skills/beta-local/SKILL.md"
        try setup.fixture.write(installed, try setup.fixture.read(installed) + "\nA real edit.\n")
        let repository = try Repository(root: setup.repo)
        #expect(throws: PatchError.self) {
            try Patches.save(skill: beta, reason: "instructions", from: nil, repo: repository,
                             hub: installer.hub, date: "2026-10-04", record: installer.state.skills["beta"])
        }
        #expect(Patches.list(for: "beta", repo: setup.repo).isEmpty)
    }
}
