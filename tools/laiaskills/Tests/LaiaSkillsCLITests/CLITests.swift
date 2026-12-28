import Foundation
import LaiaSkillsKit
import LaiaSkillsTestSupport
import Testing

/// End-to-end tests: run the built `laiaskills` binary against fixture repos with a fake HOME.
/// Everything is local (no network); a shell script stands in for the AI agent.
@Suite struct CLITests {
    @Test func instructionSyncRespectsScopeAndReportsDrift() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let global = "repo/tools/config/global-agents.md"
        let codex = "home/.codex/AGENTS.md"
        try fixture.write(global, "Shared rules\n")
        try fixture.write("repo/tools/config/instructions/codex.md", "Codex rules\n")

        #expect(try laiaskills(setup, "sync", "alpha").status == 0)
        #expect(!fixture.exists(codex))
        let plan = try laiaskills(setup, "sync", "--instructions-only", "--dry-run", "--json")
        #expect(try plan.jsonArray().count == 4)
        #expect(!fixture.exists(codex))
        #expect(try laiaskills(setup, "sync", "--instructions-only").status == 0)
        #expect(!fixture.exists("home/.agents/skills/beta"))
        #expect(try fixture.read(codex) == "Shared rules\n\nCodex rules\n")
        for path in [".claude/CLAUDE.md", ".config/opencode/AGENTS.md", ".vibe/AGENTS.md"] {
            #expect(try fixture.read("home/\(path)") == "Shared rules\n")
        }

        try fixture.write(global, "Revised rules\n")
        let doctor = try laiaskills(setup, "doctor", "--json")
        let drift = try doctor.jsonArray().filter { $0["check"] as? String == "instructions" }
        #expect(drift.count == 4)
        #expect(try fixture.read(codex).hasPrefix("Shared rules"))
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(try fixture.read(codex) == "Revised rules\n\nCodex rules\n")
        #expect(fixture.exists("home/.agents/skills/beta"))
        #expect(try laiaskills(setup, "sync", "--dry-run", "--json").jsonArray().isEmpty)
    }

    @Test func skillForceCannotOverwriteLocalAgentInstructions() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let claude = "home/.claude/CLAUDE.md"
        try fixture.write("repo/tools/config/global-agents.md", "Shared rules\n")
        try fixture.write(claude, "Previous rules")
        let conflict = try laiaskills(setup, "sync", "--yes", "--force", "--json")
        #expect(conflict.status != 0)
        #expect(try fixture.read(claude) == "Previous rules")

        let adopt = try laiaskills(setup, "sync", "--instructions-only", "--adopt-instructions")
        #expect(adopt.status == 0, "\(adopt.stderr)")
        #expect(try fixture.read(claude) == "Shared rules\n")
        let backups = setup.environment.backups
        let files = try FileManager.default.subpathsOfDirectory(atPath: backups.path)
        #expect(files.contains { path in
            (try? String(contentsOf: backups.appendingPathComponent(path), encoding: .utf8)) == "Previous rules"
        })

        try fixture.write(claude, "Edited locally")
        #expect(try laiaskills(setup, "sync", "--instructions-only").status != 0)
        #expect(try fixture.read(claude) == "Edited locally")
    }

    @Test func linkedInstructionFileDoesNotStopTheRestOfSync() throws {
        let setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        let claude = "home/.claude/CLAUDE.md"
        try fixture.write("repo/tools/config/global-agents.md", "Shared rules\n")
        try fixture.write("home/dotfiles/CLAUDE.md", "Personal rules")
        try fixture.symlink(claude, to: "../dotfiles/CLAUDE.md")

        let plan = try laiaskills(setup, "sync", "--dry-run", "--json")
        #expect(plan.status == 0, "\(plan.stderr)")
        let planned = try plan.jsonArray().first { $0["action"] as? String == "conflict" }
        #expect(planned?["name"] as? String == "instructions/claude")
        #expect((planned?["detail"] as? String)?.contains("is not a regular file") == true)

        let sync = try laiaskills(setup, "sync", "--yes", "--adopt-instructions", "--json")
        #expect(sync.status == 1, "\(sync.stderr)")
        #expect(try sync.jsonArray().filter { $0["action"] as? String == "conflict" }.count == 1)
        #expect(fixture.exists("home/.agents/skills/alpha/SKILL.md"))
        #expect(fixture.exists("home/.agents/skills/beta/SKILL.md"))
        for path in [".codex/AGENTS.md", ".config/opencode/AGENTS.md", ".vibe/AGENTS.md"] {
            #expect(try fixture.read("home/\(path)") == "Shared rules\n")
        }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: fixture.url(claude).path)
            == "../dotfiles/CLAUDE.md")
        #expect(try fixture.read("home/dotfiles/CLAUDE.md") == "Personal rules")

        try fixture.write("home/.codex/AGENTS.md", "Edited locally")
        let findings = try laiaskills(setup, "doctor", "--json").jsonArray()
            .filter { $0["check"] as? String == "instructions" }
        #expect(findings.count == 2)
    }

    // MARK: Install and drift

    @Test func syncInstallsEverythingAndListReportsIt() throws {
        let setup = try SkillsRepoFixture()
        let sync = try laiaskills(setup, "sync", "--yes", "--json")
        #expect(sync.status == 0, "\(sync.stderr)")
        #expect(setup.fixture.exists("home/.agents/skills/alpha/scripts/run.sh"))
        #expect(setup.fixture.exists("home/.agents/skills/beta/SKILL.md"))
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: setup.fixture.url("home/.claude/skills/beta").path)
            == "../../.agents/skills/beta")

        let rows = try laiaskills(setup, "list", "--json").jsonArray()
        #expect(rows.map { $0["hub"] as? String } == ["up to date", "up to date"])
        #expect(rows.first { $0["name"] as? String == "beta" }?["version"] as? String == "v1.0.0")
    }

    @Test func refusesToReplaceAnotherToolsCopyWithoutConfirmation() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.write("home/.agents/skills/beta/SKILL.md", "installed by another tool")

        let plan = try laiaskills(setup, "sync", "--dry-run", "--json").jsonArray()
        #expect(plan.contains { $0["name"] as? String == "beta" && $0["action"] as? String == "replace other tool's copy" })

        let sync = try laiaskills(setup, "sync")
        #expect(sync.status != 0)
        #expect(sync.stderr.contains("--yes"))
        #expect(try setup.fixture.read("home/.agents/skills/beta/SKILL.md") == "installed by another tool")
    }

    @Test func checkReportsEditedCopiesAndOnlyForceRestoresThem() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.write("home/.agents/skills/alpha/SKILL.md", "edited in place")

        let check = try laiaskills(setup, "check", "--offline", "--exit-code", "--json")
        #expect(check.status == 1)
        let installs = try check.jsonObject()["installs"] as? [[String: Any]]
        #expect(installs?.first?["skill"] as? String == "alpha")

        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(try setup.fixture.read("home/.agents/skills/alpha/SKILL.md") == "edited in place")

        #expect(try laiaskills(setup, "sync", "--yes", "--force").status == 0)
        #expect(try setup.fixture.read("home/.agents/skills/alpha/SKILL.md").contains("name: alpha"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: setup.fixture.url("home/.agents/.laiaskills/backups").path).count == 1)
    }

    @Test func skipMirrorsKeepsTheHubCopyButNoLink() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.write("repo/skills.json", """
        {"skills": {"alpha": {"source": "first-party"}, "beta": {"source": "third-party/o__beta", "skipMirrors": ["claude"]}}}
        """)

        let plan = try laiaskills(setup, "sync", "--dry-run", "--json").jsonArray()
        #expect(plan.map { $0["action"] as? String } == ["relink mirrors"])
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(setup.fixture.exists("home/.agents/skills/beta/SKILL.md"))
        #expect(!setup.fixture.exists("home/.claude/skills/beta"))

        let rows = try laiaskills(setup, "list", "--json").jsonArray()
        let beta = rows.first { $0["name"] as? String == "beta" }
        #expect((beta?["mirrors"] as? [String: String])?["claude"] == "skipped")
    }

    @Test func syncBacksUpAForeignMirrorLinkWithoutAsking() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.skill("home/dev/beta", name: "mine")
        try FileManager.default.removeItem(at: setup.fixture.url("home/.claude/skills/beta"))
        try setup.fixture.symlink("home/.claude/skills/beta", to: "../../dev/beta")

        let sync = try laiaskills(setup, "sync")
        #expect(sync.status == 0, "\(sync.stderr)")
        #expect(try FileManager.default.destinationOfSymbolicLink(
            atPath: setup.fixture.url("home/.claude/skills/beta").path) == "../../.agents/skills/beta")
        let saved = try #require(try backups(setup).first { $0.hasPrefix("claude-beta-") })
        #expect(try FileManager.default.destinationOfSymbolicLink(
            atPath: setup.fixture.url("home/.agents/.laiaskills/backups/\(saved)").path) == "../../dev/beta")
        #expect(try setup.fixture.read("home/dev/beta/SKILL.md").contains("name: mine"))
    }

    @Test func importPruneRemovesLockEntriesOnceSynced() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.write("home/.agents/.skill-lock.json", #"{"skills": {"beta": {}, "gone": {}}}"#)

        #expect(try laiaskills(setup, "import", "--prune").stderr.contains("--yes"))
        let pruned = try laiaskills(setup, "import", "--prune", "--yes", "--json")
        #expect(pruned.status == 0, "\(pruned.stderr)")
        #expect(try pruned.jsonArray().map { $0["name"] as? String } == ["beta", "gone"])
        let lock = try setup.fixture.read("home/.agents/.skill-lock.json")
        #expect(!lock.contains("beta") && !lock.contains("gone"))
        #expect(try laiaskills(setup, "import", "--prune", "--apply").status != 0)
    }

    // MARK: Sources

    @Test func addInstallsAndCommitsALocalSource() throws {
        let setup = try SkillsRepoFixture()
        let add = try laiaskills(setup, "add", gammaOrigin(setup), "--skill", "gamma", "--json")
        #expect(add.status == 0, "\(add.stderr)")
        #expect(try add.jsonObject()["tag"] as? String == "v2.0.0")
        #expect(try setup.fixture.read("repo/skills.json").contains(#""gamma": { "source": "third-party/acme__gamma" }"#))
        #expect(setup.fixture.exists("home/.agents/skills/gamma/SKILL.md"))

        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try lastSubject(setup) == "feat(skills): add gamma")
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
    }

    @Test func addAsksBeforeReplacingAnotherToolsCopy() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try setup.fixture.skill("home/.agents/skills/gamma", name: "theirs")
        let manifest = try setup.fixture.read("repo/skills.json")

        // `owner/repo@skill` only works for GitHub, so `--skill` stands in for both.
        let refused = try laiaskills(setup, "add", url, "--skill", "gamma")
        #expect(refused.status != 0)
        #expect(refused.stderr.contains("gamma") && refused.stderr.contains("--yes"))
        #expect(try setup.fixture.read("repo/skills.json") == manifest)
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
        #expect(!setup.fixture.exists("repo/third-party/acme__gamma"))
        #expect(!setup.fixture.exists("repo/.git/modules/third-party/acme__gamma"))
        #expect(!setup.fixture.exists("repo/.git/laiaskills/pending.json"))
        #expect(try setup.fixture.read("home/.agents/skills/gamma/SKILL.md").contains("name: theirs"))

        let added = try laiaskills(setup, "add", url, "--skill", "gamma", "--yes")
        #expect(added.status == 0, "\(added.stderr)")
        #expect(try setup.fixture.read("home/.agents/skills/gamma/SKILL.md").contains("name: gamma"))
        let saved = try #require(try backups(setup).first { $0.hasPrefix("gamma-") })
        #expect(try setup.fixture.read("home/.agents/.laiaskills/backups/\(saved)/SKILL.md").contains("name: theirs"))
    }

    @Test func addWithoutInstallingDoesNotAsk() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        try setup.fixture.skill("home/.agents/skills/gamma", name: "theirs")
        let add = try laiaskills(setup, "add", url, "--skill", "gamma", "--no-install")
        #expect(add.status == 0, "\(add.stderr)")
        #expect(try setup.fixture.read("home/.agents/skills/gamma/SKILL.md").contains("name: theirs"))
    }

    /// laiaskills' own copy of a skill that left skills.json asks only when it was edited.
    @Test func addAsksBeforeReplacingItsOwnEditedCopy() throws {
        let setup = try SkillsRepoFixture()
        let url = try gammaOrigin(setup)
        let manifest = try setup.fixture.read("repo/skills.json")
        #expect(try laiaskills(setup, "add", url, "--skill", "gamma").status == 0)

        try setup.fixture.write("repo/skills.json", manifest)
        #expect(try laiaskills(setup, "add", url, "--skill", "gamma").status == 0)

        try setup.fixture.write("repo/skills.json", manifest)
        try setup.fixture.write("home/.agents/skills/gamma/SKILL.md", "my edit")
        let refused = try laiaskills(setup, "add", url, "--skill", "gamma")
        #expect(refused.status != 0)
        #expect(refused.stderr.contains("--yes"))
        #expect(try setup.fixture.read("repo/skills.json") == manifest)
        #expect(try setup.fixture.read("home/.agents/skills/gamma/SKILL.md") == "my edit")
        // The source was there before this run, so it stays.
        #expect(setup.fixture.exists("repo/third-party/acme__gamma/skills/gamma/SKILL.md"))

        #expect(try laiaskills(setup, "add", url, "--skill", "gamma", "--yes").status == 0)
        let edits = try backups(setup).filter {
            try setup.fixture.read("home/.agents/.laiaskills/backups/\($0)/SKILL.md") == "my edit"
        }
        #expect(edits.count == 1)
    }

    @Test func addPathPicksOneOfSeveralCopies() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.originRepo("origins/acme/multi", commits: [("README", nil)])
        try setup.fixture.skill("origins/acme/multi/skills/gamma", name: "gamma")
        try setup.fixture.write("origins/acme/multi/docs/ja-JP/skills/gamma/SKILL.md",
                                "---\nname: gamma\ndescription: \"翻訳\"\n---\n")
        try setup.fixture.git("add", ".", in: "origins/acme/multi")
        try setup.fixture.git("commit", "--quiet", "-m", "gamma", in: "origins/acme/multi")
        let url = "file://\(setup.fixture.url("origins/acme/multi").path)"

        let wrong = try laiaskills(setup, "add", url, "--skill", "gamma", "--path", "nope", "--no-install")
        #expect(wrong.status != 0)
        #expect(wrong.stderr.contains("docs/ja-JP/skills/gamma"))

        let add = try laiaskills(setup, "add", url, "--skill", "gamma", "--path", "docs/ja-JP/skills/gamma/", "--no-install")
        #expect(add.status == 0, "\(add.stderr)")
        #expect(try setup.fixture.read("repo/skills.json")
            .contains(#""gamma": { "source": "third-party/acme__multi", "path": "docs/ja-JP/skills/gamma" }"#))
    }

    @Test func upgradesAndCommitsAThirdPartySource() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)

        let upgrade = try laiaskills(setup, "upgrade", "beta", "--yes")
        #expect(upgrade.status == 0, "\(upgrade.stderr)")
        #expect(setup.fixture.exists("home/.agents/skills/beta/references/notes.md"))

        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try lastSubject(setup) == "chore(third-party): bump o__beta to v1.1.0")
        #expect(try laiaskills(setup, "upgrade", "beta", "--yes").stdout.contains("up to date"))
    }

    @Test func removeDropsTheUnusedSourceAndCommits() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(try laiaskills(setup, "remove", "beta", "--yes").status == 0)
        #expect(!setup.fixture.exists("home/.agents/skills/beta"))
        #expect(!setup.fixture.exists("home/.claude/skills/beta"))

        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try lastSubject(setup) == "chore(skills): remove beta")
        #expect(try !setup.fixture.read("repo/.gitmodules").contains("o__beta"))
    }

    @Test func removeDeletesThePatchesAndCommitsThem() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.write("home/.agents/skills/beta/references/notes.md", "our own notes")
        #expect(try laiaskills(setup, "patch", "beta", "-m", "add notes").status == 0)
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)

        #expect(try laiaskills(setup, "remove", "beta", "--yes").status == 0)
        #expect(!setup.fixture.exists("repo/patches/beta"))
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try lastSubject(setup) == "chore(skills): remove beta")
        let committed = try setup.fixture.git("show", "--name-status", "--format=", "HEAD", in: "repo")
        #expect(committed.contains("patches/beta/0001-add-notes.patch"))
        #expect(try setup.fixture.git("status", "--porcelain", "--untracked-files=no", in: "repo").isEmpty)
        #expect(!(try laiaskills(setup, "doctor").stdout.contains("delete the patches")))
    }

    // MARK: Patches

    @Test func patchSavesAnEditCommitsItAndUpgradeDropsItOnceUpstreamHasIt() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        // The same file v1.1.0 adds, so the upgrade finds the patch already applied.
        try setup.fixture.write("home/.agents/skills/beta/references/notes.md", "v1.1 notes")

        let patch = try laiaskills(setup, "patch", "beta", "-m", "add notes", "--json")
        #expect(patch.status == 0, "\(patch.stderr)")
        #expect(try patch.jsonObject()["patch"] as? String == "patches/beta/0001-add-notes.patch")
        let rows = try laiaskills(setup, "list", "--json").jsonArray()
        let beta = rows.first { $0["name"] as? String == "beta" }
        #expect(beta?["version"] as? String == "v1.0.0 + 1 patch")
        #expect(beta?["hub"] as? String == "up to date")

        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try lastSubject(setup) == "fix(beta): add notes")

        let upgrade = try laiaskills(setup, "upgrade", "beta", "--yes", "--commit")
        #expect(upgrade.status == 0, "\(upgrade.stderr)")
        #expect(!setup.fixture.exists("repo/patches/beta/0001-add-notes.patch"))
        #expect(try setup.fixture.git("log", "-1", "--format=%B", in: "repo").contains("patches/beta/0001-add-notes.patch"))
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
    }

    @Test func upgradeStopsWhenAPatchNoLongerApplies() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        try setup.fixture.write("home/.agents/skills/beta/references/notes.md", "our own notes")
        #expect(try laiaskills(setup, "patch", "beta", "-m", "add notes").status == 0)
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)

        let upgrade = try laiaskills(setup, "upgrade", "beta", "--yes")
        #expect(upgrade.status != 0)
        #expect(upgrade.stderr.contains("no longer apply"))
        // The old copy stays installed, with the patch.
        #expect(try setup.fixture.read("home/.agents/skills/beta/references/notes.md") == "our own notes")

        // Deleting the patch by hand, as the message says, lands in the bump commit with the pin.
        try setup.fixture.git("rm", "-r", "--quiet", "patches/beta", in: "repo")
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try setup.fixture.git("status", "--porcelain", "--untracked-files=no", in: "repo").isEmpty)
        let committed = try setup.fixture.git("show", "--name-status", "--format=", "HEAD", in: "repo")
        #expect(committed.contains("patches/beta/"))
        #expect(try lastSubject(setup).hasPrefix("chore(third-party): bump"))
    }

    // MARK: First-party re-check

    @Test func upgradeRunsTheAgentAndCommitsThePlugin() throws {
        let setup = try SkillsRepoFixture()
        try addFirstPartyUpstream(setup)
        #expect(try laiaskills(setup, "sync", "--yes").status == 0)

        let upgrade = try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes", "--commit")
        #expect(upgrade.status == 0, "\(upgrade.stderr)")
        #expect(try setup.fixture.read("prompt.txt").contains("against origin-beta v1.1.0"))

        #expect(try lastSubject(setup) == "docs(alpha): refresh guidance for origin-beta v1.1.0")
        #expect(try setup.fixture.read("repo/first-party/alpha/.claude-plugin/plugin.json").contains(#""version": "0.1.1""#))
        // First-party skills install from HEAD, so the committed edit reaches the hub.
        #expect(try setup.fixture.read("home/.agents/skills/alpha/SKILL.md").contains("updated by agent"))
    }

    @Test func upgradeKeepsEditsMadeMeanwhileAndDoesNotCommit() throws {
        let setup = try SkillsRepoFixture()
        try addFirstPartyUpstream(setup, agentAlso: "echo stray > STRAY.md")
        let head = try setup.fixture.git("rev-parse", "HEAD", in: "repo")

        let upgrade = try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes", "--commit")
        #expect(upgrade.status != 0)
        #expect(upgrade.stderr.contains("not committed"))
        #expect((upgrade.stdout + upgrade.stderr).contains("STRAY.md"))
        #expect(try setup.fixture.read("repo/STRAY.md") == "stray\n")
        #expect(try setup.fixture.git("rev-parse", "HEAD", in: "repo") == head)

        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try lastSubject(setup) == "docs(alpha): refresh guidance for origin-beta v1.1.0")
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo") == "?? STRAY.md")
    }

    @Test func upgradeDoesNotStartWithUncommittedChanges() throws {
        let setup = try SkillsRepoFixture()
        try addFirstPartyUpstream(setup)
        try setup.fixture.write("repo/tmp/scratch.txt", "scratch")
        try setup.fixture.write("repo/NOTES.md", "unsaved")

        let refused = try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes")
        #expect(refused.status != 0)
        #expect(refused.stderr.contains("NOTES.md") && !refused.stderr.contains("scratch.txt"))
        #expect(!setup.fixture.exists("prompt.txt"))
        #expect(try setup.fixture.git("status", "--porcelain", "--", "first-party", in: "repo").isEmpty)

        try setup.fixture.git("add", "NOTES.md", in: "repo")
        #expect(try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes").status != 0)
        try setup.fixture.git("commit", "--quiet", "-m", "notes", in: "repo")
        #expect(try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes").status == 0)
    }

    @Test func upgradeThatFailsIsUndoneAndCanStartAgain() throws {
        let setup = try SkillsRepoFixture()
        try addFirstPartyUpstream(setup)
        let agent = setup.fixture.url("agent.sh")
        let script = try String(contentsOf: agent, encoding: .utf8)
        try "exit 3\n".write(to: agent, atomically: true, encoding: .utf8)

        let failed = try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes")
        #expect(failed.status != 0)
        #expect(failed.stderr.contains("exited with status 3"))
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
        #expect(!setup.fixture.exists("repo/.git/laiaskills/pending.json"))

        try script.write(to: agent, atomically: true, encoding: .utf8)
        #expect(try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes", "--commit").status == 0)
    }

    @Test func upgradeStopsWhenTheValidatorFails() throws {
        let setup = try SkillsRepoFixture()
        try addFirstPartyUpstream(setup, agentAlso: "echo '[gone](gone.md)' >> first-party/alpha/skills/alpha/SKILL.md")
        let head = try setup.fixture.git("rev-parse", "HEAD", in: "repo")

        let upgrade = try laiaskills(setup, "upgrade", "first-party/alpha/upstream", "--yes", "--commit")
        #expect(upgrade.status != 0)
        #expect(upgrade.stderr.contains("validator"))
        #expect(try laiaskills(setup, "commit", "--yes").stderr.contains("broken local Markdown link: gone.md"))
        #expect(try setup.fixture.git("rev-parse", "HEAD", in: "repo") == head)

        // Corrected by hand.
        try setup.fixture.write("repo/first-party/alpha/skills/alpha/SKILL.md", "---\nname: alpha\ndescription: Alpha.\n---\ncorrected\n")
        #expect(try laiaskills(setup, "commit", "--yes").status == 0)
        #expect(try setup.fixture.git("log", "-1", "--format=%b", in: "repo").contains("then corrected by hand"))
        #expect(try setup.fixture.git("show", "HEAD:first-party/alpha/skills/alpha/SKILL.md", in: "repo").contains("corrected"))
        #expect(try setup.fixture.git("status", "--porcelain", in: "repo").isEmpty)
    }

    // MARK: Read-only commands

    @Test func validateReportsEveryErrorEvenWithABrokenManifest() throws {
        let setup = try SkillsRepoFixture()
        try setup.publishAlpha()
        let valid = try laiaskills(setup, "validate")
        #expect(valid.status == 0 && valid.stdout.contains("Validated 1 skills and 3 Markdown files."), "\(valid.stdout)\(valid.stderr)")

        try setup.fixture.write("repo/skills.json", "{")
        try setup.fixture.write("repo/README.md", "")
        let broken = try laiaskills(setup, "validate")
        #expect(broken.status != 0)
        #expect(broken.stderr.contains("skills.json: invalid JSON") && broken.stderr.contains("README.md: missing skill link"))
        let json = try laiaskills(setup, "validate", "--json")
        #expect(json.status == 1)
        #expect(try (json.jsonObject()["errors"] as? [String])?.count == 2)
    }

    @Test func importPlansFromTheLockFile() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.git("clone", "--quiet", setup.fixture.url("origin-beta").path, "clones/beta-tools")
        try setup.fixture.git("remote", "set-url", "origin", "https://github.com/acme/beta-tools.git", in: "clones/beta-tools")
        try setup.fixture.write("home/.agents/.skill-lock.json", """
        {"skills": {
          "beta": {"sourceType": "github", "source": "o/beta"},
          "from-github": {"sourceType": "github", "source": "acme/tools", "skillPath": "skills/x/SKILL.md"},
          "from-clone": {"sourceType": "local", "sourceUrl": "\(setup.fixture.url("clones/beta-tools").path)"},
          "gone": {"sourceType": "local", "sourceUrl": "\(setup.fixture.url("clones/missing").path)"}
        }}
        """)
        let items = try laiaskills(setup, "import", "--json").jsonArray()
        let plan = Dictionary(uniqueKeysWithValues: items.map { ($0["name"] as! String, $0) })
        #expect(plan["beta"]?["disposition"] as? String == "managed")
        #expect(plan["from-github"]?["source"] as? String == "acme/tools")
        #expect(plan["from-clone"]?["source"] as? String == "acme/beta-tools")
        #expect(plan["gone"]?["disposition"] as? String == "unknown")
    }

    @Test func doctorFailsOnSkillsThatDoNotResolve() throws {
        let setup = try SkillsRepoFixture()
        try setup.fixture.write("repo/skills.json", """
        {"skills": {"alpha": {"source": "first-party"}, "beta": {"source": "third-party/o__beta"}, "ghost": {"source": "first-party"}}}
        """)
        let doctor = try laiaskills(setup, "doctor", "--json")
        #expect(doctor.status == 1)
        #expect(try doctor.jsonArray().contains { $0["severity"] as? String == "error" && ($0["message"] as? String)?.hasPrefix("ghost") == true })
    }

    @Test func commitRefusesWithoutConfirmationAndWithNothingPending() throws {
        let setup = try SkillsRepoFixture()
        #expect(try laiaskills(setup, "commit", "--yes").stderr.contains("nothing to commit"))
        let unconfirmed = try laiaskills(setup, "remove", "beta")
        #expect(unconfirmed.status != 0)
        #expect(unconfirmed.stderr.contains("Re-run with --yes"))
        // A runtime refusal, not a typing mistake: no usage text after the error.
        #expect(!unconfirmed.stderr.contains("Usage:"))
        #expect(!(try laiaskills(setup, "remove", "ghost").stderr.contains("Usage:")))
    }
}

// MARK: - Helpers

struct Run {
    let status: Int32
    let stdout: String
    let stderr: String

    func jsonArray() throws -> [[String: Any]] {
        try #require(JSONSerialization.jsonObject(with: Data(stdout.utf8)) as? [[String: Any]], "not a JSON array: \(stdout)\(stderr)")
    }

    func jsonObject() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(stdout.utf8)) as? [String: Any], "not a JSON object: \(stdout)\(stderr)")
    }
}

/// Runs the binary with the fixture's HOME, against the fixture repo.
func laiaskills(_ setup: SkillsRepoFixture, _ arguments: String...) throws -> Run {
    try laiaskills(setup, environment: [:], arguments)
}

/// Same, with extra environment variables (e.g. a catalog fixture).
func laiaskills(_ setup: SkillsRepoFixture, environment: [String: String], _ arguments: [String]) throws -> Run {
    let command = isolatedEnvironment(setup, environment) + [binary.path] + arguments + ["--repo", setup.repo.path]
    let result = try Shell.run(command, in: setup.repo)
    return Run(status: result.status, stdout: result.stdout, stderr: result.stderr)
}

/// The arguments for `env` that give a command the fixture's home, plus `extra` variables.
func isolatedEnvironment(_ setup: SkillsRepoFixture, _ extra: [String: String] = [:]) -> [String] {
    let variables = (["HOME": setup.home.path].merging(extra) { $1 }).sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
    // A fake HOME alone cannot isolate agent directories set explicitly in the parent session.
    let unset = ["CODEX_HOME", "CLAUDE_CONFIG_DIR", "XDG_CONFIG_HOME", "VIBE_HOME"].flatMap { ["-u", $0] }
    return unset + variables
}

/// A local `acme/gamma` repo with one skill, released as v2.0.0. Returns its URL.
func gammaOrigin(_ setup: SkillsRepoFixture) throws -> String {
    let path = "origins/acme/gamma"
    try setup.fixture.originRepo(path, commits: [("README", nil)])
    try setup.fixture.skill("\(path)/skills/gamma", name: "gamma")
    try setup.fixture.git("add", ".", in: path)
    try setup.fixture.git("commit", "--quiet", "-m", "gamma", in: path)
    try setup.fixture.git("tag", "v2.0.0", in: path)
    return "file://\(setup.fixture.url(path).path)"
}

func backups(_ setup: SkillsRepoFixture) throws -> [String] {
    let folder = setup.fixture.url("home/.agents/.laiaskills/backups")
    return setup.fixture.exists("home/.agents/.laiaskills/backups")
        ? try FileManager.default.contentsOfDirectory(atPath: folder.path) : []
}

func lastSubject(_ setup: SkillsRepoFixture) throws -> String {
    try setup.fixture.git("log", "-1", "--format=%s", in: "repo")
}

/// The `laiaskills` executable from this package's debug build. `.build/debug` links to the active
/// products folder on macOS and Linux; `swift test` builds the binary first because this target depends on it.
let binary: URL = {
    if let override = ProcessInfo.processInfo.environment["LAIASKILLS_BINARY"] { return URL(fileURLWithPath: override) }
    // Tests/LaiaSkillsCLITests/CLITests.swift → the package root is three folders up.
    let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let binary = package.appendingPathComponent(".build/debug/laiaskills")
    guard FileManager.default.isExecutableFile(atPath: binary.path) else {
        fatalError("laiaskills binary not found at \(binary.path); build it or set LAIASKILLS_BINARY")
    }
    return binary
}()

/// Gives `alpha` an `upstream/` pin (origin-beta at v1.0.0), plugin manifests and a stub agent. The agent
/// records its prompt in `prompt.txt` (outside the repo), edits the skill and runs the line `agentAlso`.
func addFirstPartyUpstream(_ setup: SkillsRepoFixture, agentAlso: String = "") throws {
    let fixture = setup.fixture
    try setup.publishAlpha()
    let agent = try fixture.write("agent.sh", """
    #!/bin/sh
    printf '%s' "$1" > "\(fixture.url("prompt.txt").path)"
    echo "updated by agent" >> first-party/alpha/skills/alpha/SKILL.md
    \(agentAlso)
    """)
    try fixture.write("repo/tools/config/recheck.json", """
    {"agent": "stub", "commands": {"stub": ["sh", "\(agent.path)", "{prompt}"]}, "timeoutMinutes": 1}
    """)
    try fixture.git("submodule", "add", "--quiet", fixture.url("origin-beta").path, "first-party/alpha/upstream", in: "repo")
    try fixture.git("checkout", "--quiet", "v1.0.0", in: "repo/first-party/alpha/upstream")
    try fixture.git("add", ".", in: "repo")
    try fixture.git("commit", "--quiet", "-m", "alpha upstream", in: "repo")
}
