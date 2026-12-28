import Foundation
import LaiaSkillsTestSupport
import Testing

/// Runs `snapshot-xcode` against a fake Xcode, with scripts standing in for Apple's tools, so it also runs on Linux.
@Suite struct SnapshotXcodeTests {
    let setup: SkillsRepoFixture
    let mirror = "repo/third-party/kikeenrique__xcode-skills"

    init() throws {
        setup = try SkillsRepoFixture()
        let fixture = setup.fixture
        try fixture.originRepo(mirror, commits: [("README.md", nil)])
        try fixture.skill("export/skills/one", name: "one")
        try fixture.skill("export/skills/one-more", name: "one-more")
        try fixture.skill("export/skills/two", name: "two")
        try fixture.write("export/skills/.DS_Store", "junk")
        try fixture.write("export/.claude-plugin/plugin.json", "{}")
        try fixture.write("export/.mcp.json", "{}")
        for path in ["export/skills/one/SKILL.md", "export/.claude-plugin/plugin.json"] {
            try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: fixture.url(path).path)
        }
        try tool("xcode-select", "echo '\(fixture.url("Xcode.app/Contents/Developer").path)'")
        try tool("xcodebuild", "echo 'Xcode 28.1'; echo 'Build version 28B1'")
        try tool("xcrun", "echo 'Exported to:'; echo '\(fixture.url("export").path)'")
        try xcode()
    }

    func tool(_ name: String, _ body: String) throws {
        let file = try setup.fixture.write("bin/\(name)", "#!/bin/sh\n\(body)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    func xcode(license: String = "GM", build: String = "28B1") throws {
        func plist(_ path: String, _ pairs: [String: String]) throws {
            let body = pairs.map { "<key>\($0.key)</key><string>\($0.value)</string>" }.joined()
            try setup.fixture.write("Xcode.app/Contents/\(path)",
                                    "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict>\(body)</dict></plist>")
        }
        try plist("Info.plist", ["CFBundleIdentifier": "com.apple.dt.Xcode"])
        try plist("version.plist", ["CFBundleShortVersionString": "28.1", "ProductBuildVersion": build])
        try plist("Resources/LicenseInfo.plist", ["licenseType": license])
    }

    func snapshot(_ arguments: String...) throws -> Run {
        try laiaskills(setup, environment: ["PATH": setup.fixture.url("bin").path + ":/usr/bin:/bin"],
                       ["snapshot-xcode"] + arguments)
    }

    func log() throws -> [String] {
        try setup.fixture.git("log", "--format=%s", in: mirror).split(separator: "\n").map(String.init)
    }

    @Test func eachBuildIsCommittedOnceAndARepeatChangesNothing() throws {
        let first = try snapshot()
        try #require(first.status == 0, "\(first.stdout) \(first.stderr)")
        #expect(first.stdout.contains("Nothing was pushed"))
        #expect(try log() == ["Xcode 28.1 RC (28B1)", "README.md"])
        #expect(!setup.fixture.exists("\(mirror)/skills/.DS_Store"))
        #expect(setup.fixture.exists("\(mirror)/xcode-plugin/mcp.json"))
        let record = try setup.fixture.read("\(mirror)/snapshot.json")
        #expect(record.contains("\"prerelease\": true") && record.contains("    \"one-more\",\n    \"one\",\n    \"two\"\n"))

        let again = try snapshot()
        #expect(again.status == 0 && again.stdout.contains("No changes"))
        #expect(try log().count == 2)

        // The read-only files of the first snapshot can be replaced, and a skill Xcode dropped goes away.
        try FileManager.default.removeItem(at: setup.fixture.url("export/skills/two"))
        #expect(try snapshot("--release").status == 0)
        #expect(try log().first == "Xcode 28.1 (28B1)")
        #expect(!setup.fixture.exists("\(mirror)/skills/two"))
        #expect(try setup.fixture.git("tag", in: mirror) == "v28.1.0")
        #expect(try setup.fixture.git("status", "--porcelain", in: mirror).isEmpty)

        let tagged = try snapshot("--release")
        #expect(tagged.status != 0 && tagged.stderr.contains("v28.1.0 already exists"))
    }

    @Test func aBetaIsNeverARelease() throws {
        try xcode(license: "Beta")
        #expect(try snapshot("--release").status != 0)
        #expect(try log() == ["README.md"])
        #expect(try snapshot("--label", "beta 2").status == 0)
        #expect(try log().first == "Xcode 28.1 beta 2 (28B1)")
    }

    @Test func nothingChangesWhenACheckFails() throws {
        try xcode(build: "28B2")
        #expect(try snapshot().stderr.contains("xcodebuild reports build 28B1"))
        try xcode()

        try setup.fixture.write("\(mirror)/notes.md", "mine")
        #expect(try snapshot().stderr.contains("uncommitted changes"))
        try FileManager.default.removeItem(at: setup.fixture.url("\(mirror)/notes.md"))

        try setup.fixture.git("checkout", "--quiet", "--detach", in: mirror)
        #expect(try snapshot().stderr.contains("detached HEAD"))
        try setup.fixture.git("checkout", "--quiet", "main", in: mirror)

        try FileManager.default.removeItem(at: setup.fixture.url("export/skills"))
        #expect(try snapshot().status != 0)
        #expect(try log() == ["README.md"])
        #expect(try setup.fixture.git("status", "--porcelain", in: mirror).isEmpty)
    }
}
