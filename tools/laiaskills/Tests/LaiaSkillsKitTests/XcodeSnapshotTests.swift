import Foundation
import Testing
@testable import LaiaSkillsKit
import LaiaSkillsTestSupport

/// Fake Xcode bundles (just the three plists read) and a mirror repo with one commit per snapshot.
@Suite struct XcodeSnapshotTests {
    private func xcode(_ fixture: Fixture, _ path: String, version: String, build: String, license: String = "GM",
                       bundle: String = "com.apple.dt.Xcode") throws {
        func plist(_ pairs: [String: String]) -> String {
            let body = pairs.sorted { $0.key < $1.key }.map { "<key>\($0.key)</key><string>\($0.value)</string>" }.joined()
            return "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict>\(body)</dict></plist>"
        }
        try fixture.write("\(path)/Contents/Info.plist", plist(["CFBundleIdentifier": bundle]))
        try fixture.write("\(path)/Contents/version.plist",
                          plist(["CFBundleShortVersionString": version, "ProductBuildVersion": build]))
        try fixture.write("\(path)/Contents/Resources/LicenseInfo.plist", plist(["licenseType": license]))
    }

    private func mirror(_ fixture: Fixture, snapshots: [(version: String, build: String)], prerelease: Bool = false) throws {
        try fixture.mkdir("repo/mirror")
        try fixture.git("init", "--quiet", in: "repo/mirror")
        for snapshot in snapshots {
            try fixture.write("repo/mirror/snapshot.json",
                              "{\"xcode\": {\"version\": \"\(snapshot.version)\", \"build\": \"\(snapshot.build)\", \"prerelease\": \(prerelease)}, \"skills\": []}")
            try fixture.git("add", ".", in: "repo/mirror")
            try fixture.git("commit", "--quiet", "-m", snapshot.build, in: "repo/mirror")
        }
    }

    @Test func findsXcodesInFoldersAndOneLevelDown() throws {
        let fixture = try Fixture()
        try xcode(fixture, "apps/Xcode.app", version: "27.2", build: "27B52")
        try xcode(fixture, "apps/Xcode/Xcode-27.3.0-Release.Candidate.app", version: "27.3", build: "27C47")
        try xcode(fixture, "apps/Xcode/Xcode-copy.app", version: "27.3", build: "27C47")   // same build: once
        try xcode(fixture, "apps/Xcode-beta.app", version: "27.4", build: "27D5b", license: "Beta")
        try xcode(fixture, "apps/Other.app", version: "1.0", build: "1A1", bundle: "com.example.other")
        try xcode(fixture, "apps/a/b/Deep.app", version: "26.0", build: "26A1")              // two levels: skipped

        let installs = XcodeSnapshots.installed(in: [fixture.url("apps"), fixture.url("missing")])
        #expect(installs.map(\.build) == ["27B52", "27C47", "27D5b"])
        #expect(installs.map(\.isBeta) == [false, false, true])
    }

    @Test func reportsBuildsWithoutSnapshotThatAreNotOlder() throws {
        let fixture = try Fixture()
        try mirror(fixture, snapshots: [("27.0", "27A266a"), ("27.2", "27B48")])
        let installs = [
            XcodeInstall(app: "/a/Xcode-26.app", version: "26.4", build: "26E1", licenseType: "GM"),    // older: skipped
            XcodeInstall(app: "/a/Xcode-27.0.app", version: "27.0", build: "27A266a", licenseType: "GM"), // has one
            XcodeInstall(app: "/a/Xcode-27.2.app", version: "27.2", build: "27B52", licenseType: "GM"),   // final after RC
            XcodeInstall(app: "/a/Xcode-27.3.app", version: "27.3", build: "27C47", licenseType: "GM"),
        ]
        let gaps = XcodeSnapshots.gaps(mirror: "mirror", directory: fixture.url("repo/mirror"), installs: installs)
        #expect(gaps.map(\.xcode.build) == ["27B52", "27C47"])
        #expect(gaps.first?.newestSnapshot == "27.2 (27B48)")
        #expect(gaps.first?.source == "mirror")
    }

    @Test func hintsAtFinalReleaseOfABuildSnapshottedAsPrerelease() throws {
        let fixture = try Fixture()
        try mirror(fixture, snapshots: [("27.3", "27C47")], prerelease: true)
        func gaps(_ app: String, license: String = "GM") -> [XcodeSnapshotGap] {
            XcodeSnapshots.gaps(mirror: "mirror", directory: fixture.url("repo/mirror"),
                                installs: [XcodeInstall(app: app, version: "27.3", build: "27C47", licenseType: license)])
        }
        #expect(gaps("/a/Xcode-27.3.0.app").map(\.maybeFinal) == [true])
        #expect(gaps("/a/Xcode-27.3.0-Release.Candidate.app").isEmpty)
        #expect(gaps("/a/Xcode_27.3_RC2.app").isEmpty)
        #expect(gaps("/a/Xcode-beta.app").isEmpty)
        #expect(gaps("/a/Xcode.app", license: "Beta").isEmpty)

        // Once the release is snapshotted too, nothing is left to report.
        try mirror(fixture, snapshots: [("27.3", "27C47")])
        #expect(gaps("/a/Xcode-27.3.0.app").isEmpty)
    }

    @Test func prefersTheFinalAppWhenItSharesTheRCsBuild() throws {
        let fixture = try Fixture()
        try xcode(fixture, "apps/Xcode-27.3.0-Release.Candidate.app", version: "27.3", build: "27C47")
        try xcode(fixture, "apps/Xcode-27.3.0.app", version: "27.3", build: "27C47")
        let installs = XcodeSnapshots.installed(in: [fixture.url("apps")])
        #expect(installs.map { URL(fileURLWithPath: $0.app).lastPathComponent } == ["Xcode-27.3.0.app"])
    }

    @Test func onlySourcesWithSnapshotJSONAreMirrors() throws {
        let fixture = try Fixture()
        try mirror(fixture, snapshots: [("27.2", "27B52")])
        try fixture.originRepo("repo/other", commits: [("a", "v1.0.0")])
        try xcode(fixture, "apps/Xcode.app", version: "27.3", build: "27C47")
        let submodules = [
            Submodule(name: "m", path: "mirror", url: "", branch: nil, shallow: false),
            Submodule(name: "o", path: "other", url: "", branch: nil, shallow: false),
        ]
        #expect(submodules.filter { XcodeSnapshots.snapshotBuild(at: fixture.url("repo/\($0.path)")) != nil }.map(\.path)
            == ["mirror"])
        let installs = XcodeSnapshots.installed(in: [fixture.url("apps")])
        let gaps = XcodeSnapshots.gaps(mirror: "mirror", directory: fixture.url("repo/mirror"), installs: installs)
        #expect(gaps.map(\.xcode.version) == ["27.3"])
    }
}
