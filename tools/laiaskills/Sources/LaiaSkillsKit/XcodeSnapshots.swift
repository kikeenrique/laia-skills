import Foundation

/// An Xcode found on this machine, read from its `Contents/version.plist`.
public struct XcodeInstall: Codable, Sendable, Equatable {
    public let app: String
    public let version: String
    public let build: String
    /// `GM` for release candidates and final releases, something else for betas.
    public let licenseType: String?

    public var isBeta: Bool { licenseType != "GM" }

    /// The app's file name says beta or release candidate, as Xcodes.app's names do
    /// (`Xcode-27.3.0-Release.Candidate.app`).
    var isNamedPrerelease: Bool {
        let name = URL(fileURLWithPath: app).deletingPathExtension().lastPathComponent.lowercased()
        return name.split { !$0.isLetter && !$0.isNumber }.contains { word in
            word.hasPrefix("beta") || word == "candidate" || (word.hasPrefix("rc") && word.dropFirst(2).allSatisfy(\.isNumber))
        }
    }
}

/// An installed Xcode whose skills a snapshot mirror does not hold yet.
public struct XcodeSnapshotGap: Codable, Sendable, Equatable {
    /// The mirror's submodule path.
    public let source: String
    public let xcode: XcodeInstall
    /// Version and build of the newest snapshot in the mirror, e.g. `27.2 (27B52)`.
    public let newestSnapshot: String?
    /// The build has a snapshot, but only as a pre-release, and the app's name suggests this is the final
    /// release. A hint: an RC and the final release built from it can't be told apart from their contents.
    public let maybeFinal: Bool
}

/// Mirrors of the skills Xcode ships (a source with a top-level `snapshot.json` naming `xcode.build`,
/// written by `tools/scripts/snapshot_xcode_skills.sh`), compared with the Xcodes installed here. A new
/// Xcode build has no snapshot until someone takes one, so `check` reports it. Nothing is reported on a
/// machine without Xcode (Linux CI included).
public enum XcodeSnapshots {
    /// Colon-separated folders to look for Xcode in, replacing the defaults (and `xcode-select`). For tests.
    public static let searchVariable = "LAIASKILLS_XCODE_DIRS"

    public static func gaps(of submodules: [Submodule], repo: URL, environment: Environment) -> [XcodeSnapshotGap] {
        let mirrors = submodules.filter { snapshotBuild(at: repo.appendingPathComponent($0.path)) != nil }
        guard !mirrors.isEmpty else { return [] }
        let installs = installed(environment: environment)
        guard !installs.isEmpty else { return [] }
        return mirrors.flatMap { gaps(mirror: $0.path, directory: repo.appendingPathComponent($0.path), installs: installs) }
    }

    /// Installs with no snapshot of their build in the mirror (any branch or remote ref), newer than or
    /// as new as the newest snapshot: an older Xcode kept around for another project is not reported.
    /// Also installs that may be the final release of a build snapshotted only as a pre-release (`maybeFinal`).
    static func gaps(mirror: String, directory: URL, installs: [XcodeInstall]) -> [XcodeSnapshotGap] {
        let snapshots = history(of: directory)
        let builds = Set(snapshots.map(\.build))
        let finalBuilds = Set(snapshots.filter { !$0.prerelease }.map(\.build))
        let newest = snapshots.compactMap { snapshot in ReleaseVersion(tag: snapshot.version).map { ($0, snapshot) } }
            .max { $0.0 < $1.0 }
        return installs.filter { install in
            if builds.contains(install.build),
               finalBuilds.contains(install.build) || install.isBeta || install.isNamedPrerelease { return false }
            guard let newest, let version = ReleaseVersion(tag: install.version) else { return true }
            return !(version < newest.0)
        }
        .map { XcodeSnapshotGap(source: mirror, xcode: $0,
                                newestSnapshot: newest.map { "\($0.1.version) (\($0.1.build))" },
                                maybeFinal: builds.contains($0.build)) }
    }

    /// Every snapshot ever committed to the mirror, read from `snapshot.json` in each commit that changed it.
    static func history(of directory: URL) -> [(version: String, build: String, prerelease: Bool)] {
        let git = Git(directory)
        guard let commits = git.attempt("log", "--all", "--format=%H", "--", "snapshot.json") else { return [] }
        return commits.split(separator: "\n").compactMap { commit in
            guard let data = try? git.data(["show", "\(commit):snapshot.json"]) else { return nil }
            return xcode(in: data)
        }
    }

    static func snapshotBuild(at directory: URL) -> String? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("snapshot.json")) else { return nil }
        return xcode(in: data)?.build
    }

    private static func xcode(in data: Data) -> (version: String, build: String, prerelease: Bool)? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let xcode = json["xcode"] as? [String: Any],
              let version = xcode["version"] as? String, let build = xcode["build"] as? String else { return nil }
        return (version, build, xcode["prerelease"] as? Bool ?? false)
    }

    // MARK: Installed Xcodes

    /// Xcodes in the search folders (`.app` bundles there and one folder down, as in
    /// `/Applications/Xcode/Xcode-27.2.0.app`) plus the one `xcode-select` points at, one per build.
    public static func installed(environment: Environment) -> [XcodeInstall] {
        if let override = ProcessInfo.processInfo.environment[searchVariable] {
            return installed(in: override.split(separator: ":").map { URL(fileURLWithPath: String($0)) })
        }
        let folders = [URL(fileURLWithPath: "/Applications"), environment.home.appendingPathComponent("Applications")]
        return installed(in: folders, extra: selectedXcode().map { [$0] } ?? [])
    }

    static func installed(in folders: [URL], extra: [URL] = []) -> [XcodeInstall] {
        var apps: [URL] = []
        for folder in folders {
            for entry in contents(of: folder) {
                if entry.pathExtension == "app" {
                    apps.append(entry)
                } else if isDirectory(entry) {
                    apps += contents(of: entry).filter { $0.pathExtension == "app" }
                }
            }
        }
        apps += extra

        var seen = Set<String>()
        // When an RC and the final release share a build, keep the one not named as a pre-release.
        let found = apps.compactMap(read)
        return (found.filter { !$0.isNamedPrerelease } + found.filter(\.isNamedPrerelease)).filter { seen.insert($0.build).inserted }
            .sorted { ($0.version, $0.build) < ($1.version, $1.build) }
    }

    static func read(app: URL) -> XcodeInstall? {
        let contents = app.appendingPathComponent("Contents")
        guard plist(contents.appendingPathComponent("Info.plist"))?["CFBundleIdentifier"] as? String == "com.apple.dt.Xcode",
              let version = plist(contents.appendingPathComponent("version.plist")),
              let marketing = version["CFBundleShortVersionString"] as? String,
              let build = version["ProductBuildVersion"] as? String else { return nil }
        let license = plist(contents.appendingPathComponent("Resources/LicenseInfo.plist"))?["licenseType"] as? String
        return XcodeInstall(app: app.path, version: marketing, build: build, licenseType: license)
    }

    private static func selectedXcode() -> URL? {
        guard let result = try? Shell.run(["xcode-select", "-p"]), result.succeeded else { return nil }
        let developer = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        guard developer.hasSuffix("/Contents/Developer") else { return nil }
        return URL(fileURLWithPath: String(developer.dropLast("/Contents/Developer".count)))
    }

    private static func plist(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
    }

    private static func contents(of folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var directory: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &directory) && directory.boolValue
    }
}
