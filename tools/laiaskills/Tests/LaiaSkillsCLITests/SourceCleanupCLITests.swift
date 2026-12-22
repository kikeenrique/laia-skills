import Foundation
import LaiaSkillsKit
import LaiaSkillsTestSupport
import Testing

/// What `add` and `remove` leave behind: submodules, git folders in `.git/modules`, and local work in them.
@Suite struct SourceCleanupCLITests {
    static let gamma = "third-party/acme__gamma"

    // MARK: remove

    @Test func removedSourceCanBeAddedAgain() throws {
        let setup = try SkillsRepoFixture()
        let url = try addGamma(setup)
        let remove = try laiaskills(setup, "remove", "gamma", "--yes")
        #expect(remove.status == 0, "\(remove.stderr)")
        #expect(!setup.fixture.exists("repo/.git/modules/\(Self.gamma)"))
        #expect(setup.fixture.exists("repo/.git/modules/third-party/o__beta/HEAD"))

        let again = try laiaskills(setup, "add", url, "--skill", "gamma", "--json")
        #expect(again.status == 0, "\(again.stderr)")
        #expect(try again.jsonObject()["tag"] as? String == "v2.0.0")
    }

    @Test(arguments: LocalChange.allCases)
    func removeStopsOverLocalWork(_ change: LocalChange) throws {
        let setup = try SkillsRepoFixture()
        try addGamma(setup)
        try change.make(setup.fixture, in: "repo/\(Self.gamma)")
        let before = try RepoState(setup)

        let remove = try laiaskills(setup, "remove", "gamma", "--yes")
        #expect(remove.status != 0)
        #expect(remove.stderr.contains(Self.gamma) && remove.stderr.contains("--keep-source"), "\(remove.stderr)")
        #expect(!remove.stderr.contains("Usage:"))
        #expect(try RepoState(setup) == before)
        #expect(setup.fixture.exists("home/.agents/skills/gamma/SKILL.md"))

        let keep = try laiaskills(setup, "remove", "gamma", "--yes", "--keep-source")
        #expect(keep.status == 0, "\(keep.stderr)")
        #expect(setup.fixture.exists("repo/\(Self.gamma)/skills/gamma/SKILL.md"))
    }

    // MARK: add over a git folder an earlier remove left

    @Test(arguments: [false, true])
    func addReusesALeftoverGitFolder(shallow: Bool) throws {
        let setup = try SkillsRepoFixture()
        let url = try addGamma(setup, flags: shallow ? ["--shallow"] : [])
        let mine = try leaveGitFolderBehind(setup)
        try setup.fixture.git("commit", "--quiet", "--allow-empty", "-m", "newer", in: "origins/acme/gamma")
        try setup.fixture.git("tag", "v3.0.0", in: "origins/acme/gamma")

        let add = try laiaskills(setup, environment: [:], ["add", url, "--skill", "gamma", "--json"] + (shallow ? ["--shallow"] : []))
        #expect(add.status == 0, "\(add.stderr)")
        #expect(try add.jsonObject()["tag"] as? String == "v3.0.0")
        let pin = try setup.fixture.git("rev-parse", ":\(Self.gamma)", in: "repo")
        #expect(try setup.fixture.git("rev-parse", "v3.0.0^{commit}", in: "origins/acme/gamma") == pin)
        #expect(try setup.fixture.git("rev-parse", "mine", in: "repo/\(Self.gamma)") == mine)
        #expect(try setup.fixture.read("repo/.gitmodules").contains("shallow = true") == shallow)
    }

    @Test func addStopsWhenTheLeftoverIsFromAnotherURL() throws {
        let setup = try SkillsRepoFixture()
        try addGamma(setup)
        try leaveGitFolderBehind(setup)
        try setup.fixture.git("clone", "--quiet", "origins/acme/gamma", "elsewhere/acme/gamma")
        let before = try RepoState(setup)

        let add = try laiaskills(setup, "add", "file://\(setup.fixture.url("elsewhere/acme/gamma").path)", "--skill", "gamma")
        #expect(add.status != 0)
        #expect(add.stderr.contains(".git/modules/\(Self.gamma)") && add.stderr.contains("origins/acme/gamma"), "\(add.stderr)")
        #expect(try RepoState(setup) == before)
    }

    @Test func failedAddKeepsTheLeftoverAndItsWork() throws {
        let setup = try SkillsRepoFixture()
        let url = try addGamma(setup)
        let mine = try leaveGitFolderBehind(setup)
        let before = try RepoState(setup)

        let add = try laiaskills(setup, "add", url, "--skill", "nope")
        #expect(add.stderr.contains("no skill `nope`"), "\(add.stderr)")
        #expect(try RepoState(setup) == before)
        #expect(try setup.fixture.git("rev-parse", "mine", in: "repo/.git/modules/\(Self.gamma)") == mine)
    }

    // MARK: failing add

    @Test(arguments: [
        (["--skill", "nope"], "no skill `nope`"),
        (["--skill", "gamma", "--path", "nope"], "No skill `gamma` at `nope`"),
        ([], "Pass --skill"),
        (["--skill", "beta"], "`beta` is already in skills.json"),
    ])
    func failedAddLeavesTheRepoAsItWas(_ arguments: [String], _ message: String) throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try setup.fixture.skill("origins/acme/gamma/skills/beta", name: "beta")
        try setup.fixture.git("add", ".", in: "origins/acme/gamma")
        try setup.fixture.git("commit", "--quiet", "-m", "beta", in: "origins/acme/gamma")
        try setup.fixture.git("tag", "v2.1.0", in: "origins/acme/gamma")
        let before = try RepoState(setup)

        let add = try laiaskills(setup, environment: [:], ["add", url, "--no-install"] + arguments)
        #expect(add.status != 0)
        #expect(add.stderr.contains(message), "\(add.stderr)")
        #expect(try RepoState(setup) == before)
    }

    /// The source itself is the problem: no skills in it, no commits, a release tag that is not a commit, no repo.
    @Test(arguments: ["no skills", "empty", "bad tag", "missing"])
    func addOfABrokenSourceLeavesTheRepoAsItWas(_ kind: String) throws {
        let setup = try SkillsRepoFixture()
        let path = "origins/acme/broken"
        if kind != "missing" { try setup.fixture.originRepo(path, commits: kind == "empty" ? [] : [("README", "v1.0.0")]) }
        if kind == "bad tag" {
            try setup.fixture.git("tag", "v2.0.0", setup.fixture.git("rev-parse", "HEAD:README", in: path), in: path)
        }
        let before = try RepoState(setup)
        let add = try laiaskills(setup, "add", "file://\(setup.fixture.url(path).path)", "--skill", "gamma")
        #expect(add.status != 0)
        #expect(add.stderr.contains(kind == "no skills" ? "no skills found" : "exited with"), "\(add.stderr)")
        #expect(try RepoState(setup) == before)
    }

    @Test func failedAddKeepsASourceThatWasThereBefore() throws {
        let setup = try SkillsRepoFixture()
        let url = try addGamma(setup)
        let before = try RepoState(setup)
        #expect(try laiaskills(setup, "add", url, "--skill", "nope").status != 0)
        #expect(try RepoState(setup) == before)
        #expect(setup.fixture.exists("repo/\(Self.gamma)/skills/gamma/SKILL.md"))
    }

    @Test func addNeverTouchesAFolderAlreadyInTheWay() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try setup.fixture.git("clone", "--quiet", "origins/acme/gamma", "repo/\(Self.gamma)")
        try setup.fixture.write("repo/\(Self.gamma)/notes.md", "mine")
        let before = try RepoState(setup)
        let add = try laiaskills(setup, "add", url, "--skill", "nope")
        #expect(add.status != 0)
        #expect(add.stderr.contains(Self.gamma), "\(add.stderr)")
        #expect(try RepoState(setup) == before)
        #expect(try setup.fixture.read("repo/\(Self.gamma)/notes.md") == "mine")
    }

    @Test func importSkipsASourceWithoutTheSkillsAndLeavesNoSubmodule() throws {
        let setup = try SkillsRepoFixture()
        _ = try gammaOrigin(setup)
        try setup.fixture.write("home/.gitconfig", """
        [url "file://\(setup.fixture.url("origins/acme/gamma").path)"]
            insteadOf = https://github.com/acme/gamma.git
        """)
        try setup.fixture.write("home/.agents/.skill-lock.json",
                                #"{"skills": {"nope": {"sourceType": "github", "source": "acme/gamma"}}}"#)
        let before = try RepoState(setup)
        let run = try laiaskills(setup, "import", "--apply")
        #expect(run.status == 0, "\(run.stderr)")
        #expect((run.stdout + run.stderr).contains("not found upstream"))
        #expect(try RepoState(setup) == before)
    }

    // MARK: a source already added with another casing

    @Test(arguments: [
        ["add", "ACME/Gamma", "--skill", "delta"],
        ["import", "--apply"],
    ])
    func otherCasingReusesTheSourceAlreadyAdded(_ arguments: [String]) throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try setup.fixture.skill("origins/acme/gamma/skills/delta", name: "delta")
        try setup.fixture.git("add", ".", in: "origins/acme/gamma")
        try setup.fixture.git("commit", "--quiet", "-m", "delta", in: "origins/acme/gamma")
        try setup.fixture.git("tag", "v2.1.0", in: "origins/acme/gamma")
        #expect(try laiaskills(setup, "add", url, "--skill", "gamma").status == 0)
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        // The other casing can be cloned too, so only the lookup keeps a second submodule out.
        try setup.fixture.write("home/.gitconfig", """
        [url "\(url)"]
            insteadOf = https://github.com/ACME/Gamma.git
        """)
        try setup.fixture.write("home/.agents/.skill-lock.json",
                                #"{"skills": {"delta": {"sourceType": "github", "source": "ACME/Gamma"}}}"#)
        let before = try RepoState(setup)

        let run = try laiaskills(setup, environment: [:], arguments)
        #expect(run.status == 0, "\(run.stderr)")
        let after = try RepoState(setup)
        #expect(after.gitmodules == before.gitmodules)
        #expect(after.sources == before.sources && after.gitFolders == before.gitFolders)
        #expect(try Repository(root: setup.repo).manifest.skills["delta"] == SkillEntry(source: Self.gamma))
        #expect(PendingChanges.load(repo: setup.repo).changes.map(\.source) == [Self.gamma])
    }

    // MARK: Helpers

    /// Adds, installs and commits `gamma`. Returns the source's URL.
    @discardableResult
    private func addGamma(_ setup: SkillsRepoFixture, flags: [String] = []) throws -> String {
        let url = try gammaOrigin(setup)
        let add = try laiaskills(setup, environment: [:], ["add", url, "--skill", "gamma"] + flags)
        #expect(add.status == 0, "\(add.stderr)")
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        return url
    }

    /// Drops gamma the way `remove` used to, with a local branch `mine` in the git folder it leaves.
    /// Returns the branch's commit.
    @discardableResult
    private func leaveGitFolderBehind(_ setup: SkillsRepoFixture) throws -> String {
        let source = "repo/\(Self.gamma)"
        try LocalChange.branch.make(setup.fixture, in: source)
        let mine = try setup.fixture.git("rev-parse", "mine", in: source)
        try setup.fixture.git("submodule", "deinit", "--quiet", "--force", "--", Self.gamma, in: "repo")
        try setup.fixture.git("rm", "--quiet", "--force", "--", Self.gamma, in: "repo")
        try setup.fixture.write("repo/skills.json", """
        {"skills": {"alpha": {"source": "first-party"}, "beta": {"source": "third-party/o__beta"}}}
        """)
        try setup.fixture.git("commit", "--quiet", "--all", "-m", "drop gamma", in: "repo")
        return mine
    }

    /// Everything a failed command must leave alone in the repo.
    struct RepoState: Equatable {
        let status, gitmodules, config, manifest: String
        let gitFolders, sources: [String]
        let pending: Bool

        init(_ setup: SkillsRepoFixture) throws {
            let fixture = setup.fixture
            func list(_ path: String) -> [String] {
                ((try? FileManager.default.contentsOfDirectory(atPath: fixture.url(path).path)) ?? []).sorted()
            }
            status = try fixture.git("status", "--porcelain", in: "repo")
            gitmodules = try fixture.read("repo/.gitmodules")
            config = try fixture.read("repo/.git/config")
            manifest = try fixture.read("repo/skills.json")
            gitFolders = list("repo/.git/modules/third-party")
            sources = list("repo/third-party")
            pending = fixture.exists("repo/.git/laiaskills/pending.json")
        }
    }
}
