import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

/// Work that only a source's checkout or git folder has, and what `remove` and `add` do about it.
@Suite struct LocalWorkTests {
    static let beta = "third-party/o__beta"

    @Test func aPinnedSourceHasNone() throws {
        let setup = try SkillsRepoFixture()
        #expect(try LocalWork.inCheckout(Git(setup.fixture.url("repo/\(Self.beta)"))).isEmpty)
        #expect(try LocalWork.inGitFolder(Git(setup.fixture.url("repo/.git/modules/\(Self.beta)"))).isEmpty)
    }

    @Test(arguments: [
        (LocalChange.uncommitted, "uncommitted changes"), (.branch, "branch mine"), (.stash, "a stash"),
        (.detached, "detached commit"), (.tag, "tag v9.9.9"), (.worktree, "linked worktrees"),
    ])
    func findsWork(_ change: LocalChange, _ expected: String) throws {
        let setup = try SkillsRepoFixture()
        try change.make(setup.fixture, in: "repo/\(Self.beta)")
        let work = try LocalWork.inCheckout(Git(setup.fixture.url("repo/\(Self.beta)")))
        #expect(work.count == 1 && work.first?.hasPrefix(expected) == true, "\(work)")
    }

    /// A release tagged off the main branch: only the remote can tell that its tag isn't local work.
    @Test(arguments: [false, true])
    func asksTheRemoteAboutTagsOnNoBranch(shallow: Bool) throws {
        let setup = try SkillsRepoFixture()
        try offBranchRelease(setup)
        let spec = SourceSpec(owner: "o", repository: "gamma", url: "file://\(setup.fixture.url("origin-gamma").path)")
        #expect(try Adder.addSource(spec, repo: setup.repo, shallow: shallow) == "v1.0.0")
        let git = Git(setup.repo.appendingPathComponent(spec.submodulePath))
        #expect(try LocalWork.inCheckout(git).isEmpty)

        try FileManager.default.moveItem(at: setup.fixture.url("origin-gamma"), to: setup.fixture.url("gone"))
        // In a shallow clone the pin is a commit that can only have come from the remote.
        #expect(try LocalWork.inCheckout(git).contains { $0.contains("could not be reached") } == !shallow)
    }

    // MARK: Git folders

    @Test func gitFolderMustBeInsideModules() throws {
        let setup = try SkillsRepoFixture()
        #expect(try SubmoduleGitFolder.url(of: Self.beta, repo: setup.repo).path.hasSuffix("/repo/.git/modules/\(Self.beta)"))
        #expect(throws: EditError.self) { try SubmoduleGitFolder.url(of: "../../elsewhere", repo: setup.repo) }
        #expect(throws: EditError.self) { try SubmoduleGitFolder.url(of: "..", repo: setup.repo) }
        try setup.fixture.mkdir("elsewhere")
        try setup.fixture.symlink("repo/.git/modules/third-party/link", to: "../../../../elsewhere")
        #expect(throws: EditError.self) { try SubmoduleGitFolder.url(of: "third-party/link", repo: setup.repo) }
    }

    @Test(arguments: [false, true])
    func removingASourceThatIsNotCheckedOutKeepsItsWork(hasWork: Bool) throws {
        let setup = try SkillsRepoFixture()
        if hasWork { try LocalChange.branch.make(setup.fixture, in: "repo/\(Self.beta)") }
        try setup.fixture.git("submodule", "deinit", "--quiet", "--force", "--", Self.beta, in: "repo")

        #expect(try SourceEditor.removeSkill("beta", repo: Repository(root: setup.repo), keepSource: false) == Self.beta)
        #expect(setup.fixture.exists("repo/.git/modules/\(Self.beta)") == hasWork)
        #expect(setup.fixture.exists("repo/.git/HEAD"))
        #expect(try Submodules.load(repo: setup.repo).isEmpty)
    }

    // MARK: Adding over a leftover git folder

    @Test func leftoverWithoutReleasesEndsAtTheRemoteHead() throws {
        let setup = try SkillsRepoFixture()
        let spec = try leftover(setup)
        try setup.fixture.git("commit", "--quiet", "--allow-empty", "-m", "newer", in: "origin-gamma")

        let tag = try Adder.withSource(spec, repo: setup.repo, shallow: true, warn: { Issue.record("\($0)") }) { tag in
            // Written by the real callers; without it the source is taken out again.
            try setup.fixture.write("repo/skills.json", #"{"skills": {}}"#)
            return tag
        }
        #expect(tag == nil)
        #expect(try Pins.indexCommit(of: spec.submodulePath, repo: setup.repo)
            == setup.fixture.git("rev-parse", "HEAD", in: "origin-gamma"))
        // The full history that was there stays, whatever was asked for.
        let source = "repo/\(spec.submodulePath)"
        #expect(try setup.fixture.git("rev-parse", "--is-shallow-repository", in: source) == "false")
        #expect(try setup.fixture.git("log", "-1", "--format=%s", "mine", in: source) == "mine")
    }

    @Test func leftoverWithWorkOnNoBranchStops() throws {
        let setup = try SkillsRepoFixture()
        let spec = try leftover(setup, .detached)
        let error = #expect(throws: EditError.self) {
            try Adder.withSource(spec, repo: setup.repo, shallow: false, warn: { _ in }) { _ in }
        }
        #expect(error?.description.contains(".git/modules/\(spec.submodulePath)") == true)
        #expect(try setup.fixture.git("log", "-1", "--format=%s", in: "repo/.git/modules/\(spec.submodulePath)") == "mine")
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
    }

    @Test func aFailedUndoStillReportsTheOriginalError() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.originRepo("origin-gamma", commits: [("README", "v1.0.0")])
        let spec = SourceSpec(owner: "o", repository: "gamma", url: setup.fixture.url("origin-gamma").path)
        var warnings: [String] = []
        let error = #expect(throws: EditError.self) {
            try Adder.withSource(spec, repo: setup.repo, shallow: false, warn: { warnings.append($0) }) { _ in
                try setup.fixture.write("repo/.git/index.lock", "") // git can't change the index any more.
                throw EditError.noSkills("original")
            }
        }
        #expect(error?.description.contains("original") == true)
        #expect(warnings.count == 1)
    }

    // MARK: Helpers

    /// `origin-gamma` with v1.0.0 on a commit that no branch has.
    private func offBranchRelease(_ setup: SkillsRepoFixture) throws {
        try setup.fixture.originRepo("origin-gamma", commits: [("README", nil)])
        try setup.fixture.git("checkout", "--quiet", "--detach", in: "origin-gamma")
        try setup.fixture.git("commit", "--quiet", "--allow-empty", "-m", "release", in: "origin-gamma")
        try setup.fixture.git("tag", "v1.0.0", in: "origin-gamma")
        try setup.fixture.git("checkout", "--quiet", "main", in: "origin-gamma")
    }

    /// Adds a source without releases, makes local work in it, and drops it but for its git folder.
    private func leftover(_ setup: SkillsRepoFixture, _ change: LocalChange = .branch) throws -> SourceSpec {
        try setup.fixture.originRepo("origin-gamma", commits: [("README", nil), ("NOTES", nil)])
        let spec = SourceSpec(owner: "o", repository: "gamma", url: setup.fixture.url("origin-gamma").path)
        try Adder.addSource(spec, repo: setup.repo, shallow: false)
        try change.make(setup.fixture, in: "repo/\(spec.submodulePath)")
        try SourceEditor.undoAddSource(spec.submodulePath, repo: setup.repo, keepGitFolder: true)
        return spec
    }
}
