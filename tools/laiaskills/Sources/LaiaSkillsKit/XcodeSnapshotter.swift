import Foundation

public struct SnapshotError: Error, CustomStringConvertible {
    public let description: String
    init(_ description: String) { self.description = description }
}

/// Commits the agent skills bundled with the selected Xcode to the private mirror, one commit per Xcode
/// build. Commits inside the mirror only: it never pushes and never touches this repo's index.
///
/// Xcode's `licenseType` is `GM` for release candidates and final releases alike, and something else for
/// betas. So a beta is always recognised, and a `GM` Xcode only counts as final when the caller says so.
public struct XcodeSnapshotter {
    public static let mirror = "third-party/kikeenrique__xcode-skills"
    static let exportCommand = ["xcrun", "mcpbridge", "run-agent", "plugin", "path", "--plugin-format", "claude"]

    public struct Result: Codable, Sendable {
        public let subject: String
        public let skills: Int
        /// Nil when the mirror already held these skills.
        public let commit: String?
        public let tag: String?
    }

    let directory: URL
    let xcode: XcodeInstall
    /// Nil for a final release.
    let label: String?

    /// Checks everything that can be checked before anything changes.
    /// - Parameter label: names a pre-release in the commit subject; `beta` or `RC` when nil.
    public init(repo: URL, release: Bool, label: String?) throws {
        directory = repo.appendingPathComponent(Self.mirror)
        let git = Git(directory)
        guard FileManager.default.fileExists(atPath: directory.appendingPathComponent(".git").path) else {
            throw SnapshotError("The mirror is not checked out: git submodule update --init \(Self.mirror)")
        }
        guard git.attempt("symbolic-ref", "-q", "HEAD") != nil else {
            throw SnapshotError("The mirror is on a detached HEAD; check out main first: git -C \(Self.mirror) checkout main")
        }
        let dirty = try git.run("status", "--porcelain", "--untracked-files=all")
        guard dirty.isEmpty else {
            throw SnapshotError("The mirror has uncommitted changes; commit or discard them first:\n\(dirty)")
        }

        xcode = try Self.selectedXcode()
        if xcode.isBeta {
            guard !release else {
                throw SnapshotError("Xcode \(xcode.version) (\(xcode.build)) has a beta license "
                    + "(licenseType=\(xcode.licenseType ?? "missing")); refusing --release")
            }
            self.label = label ?? "beta"
        } else if release {
            guard label == nil else { throw SnapshotError("--label is for pre-releases only") }
            self.label = nil
        } else {
            self.label = label ?? "RC"
        }
        if let tag = try tag(), git.attempt("rev-parse", "-q", "--verify", "refs/tags/\(tag)") != nil {
            throw SnapshotError("Tag \(tag) already exists")
        }
    }

    public var name: String { "Xcode \(xcode.version) (\(xcode.build))" }

    public func run() throws -> Result {
        let export = try exportedPlugin()
        let skills = try replaceFiles(from: export)

        let git = Git(directory)
        let paths = ["skills", "xcode-plugin", "snapshot.json"]
        let subject = label.map { "Xcode \(xcode.version) \($0) (\(xcode.build))" } ?? name
        try git.run(["add", "-A", "--"] + paths)
        var commit: String?
        if try !git.run(["diff", "--cached", "--name-only", "--"] + paths).isEmpty {
            try git.run(["commit", "-q", "-m", subject, "-m",
                         "\(skills.count) skills, exported with xcrun mcpbridge run-agent plugin path.", "--"] + paths)
            commit = try git.run("rev-parse", "--short", "HEAD")
        }
        let tag = try tag()
        if let tag { try git.run("tag", "-a", tag, "-m", name) }
        return Result(subject: subject, skills: skills.count, commit: commit, tag: tag)
    }

    /// `vX.Y.Z` for a final release, nil otherwise.
    private func tag() throws -> String? {
        guard label == nil else { return nil }
        let parts = xcode.version.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, parts.count <= 3, !parts.contains(nil) else {
            throw SnapshotError("Unexpected Xcode version: \(xcode.version)")
        }
        return "v" + (parts.compactMap { $0 } + [0, 0]).prefix(3).map(String.init).joined(separator: ".")
    }

    /// The Xcode `xcode-select -p` reports, which honours `DEVELOPER_DIR`.
    private static func selectedXcode() throws -> XcodeInstall {
        guard let app = XcodeSnapshots.selectedXcode() else {
            throw SnapshotError("No Xcode selected. This needs macOS with Xcode; choose one with DEVELOPER_DIR.")
        }
        guard let xcode = XcodeSnapshots.read(app: app) else {
            throw SnapshotError("Could not read the Xcode version from \(app.path)")
        }
        // xcodebuild reads the same selection, so a different build means something is wrong.
        if let output = try? Shell.run(["xcodebuild", "-version"]), output.succeeded,
           let build = output.stdout.firstMatch(of: #/Build version (\S+)/#)?.1, build != xcode.build {
            throw SnapshotError("xcodebuild reports build \(build), but \(app.path) is \(xcode.build)")
        }
        return xcode
    }

    private func exportedPlugin() throws -> URL {
        let export = try Shell.run(Self.exportCommand)
        guard export.succeeded, let path = export.stdout.split(whereSeparator: \.isNewline).last else {
            throw SnapshotError("Xcode could not export its skills (\(Self.exportCommand.joined(separator: " "))): "
                + export.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let plugin = URL(fileURLWithPath: path.trimmingCharacters(in: .whitespaces))
        guard try !Self.skills(in: plugin.appendingPathComponent("skills")).isEmpty else {
            throw SnapshotError("The export has no skills: \(plugin.path)")
        }
        guard FileManager.default.fileExists(atPath: plugin.appendingPathComponent(".claude-plugin/plugin.json").path) else {
            throw SnapshotError("The export has no .claude-plugin/plugin.json: \(plugin.path)")
        }
        return plugin
    }

    /// Replaces the mirror's files with the export and returns the skills in it.
    private func replaceFiles(from plugin: URL) throws -> [String] {
        let files = FileManager.default
        let skills = directory.appendingPathComponent("skills")
        let metadata = directory.appendingPathComponent("xcode-plugin")
        for folder in [skills, metadata] where files.fileExists(atPath: folder.path) { try files.removeItem(at: folder) }
        try files.createDirectory(at: metadata, withIntermediateDirectories: true)

        func copy(_ source: String, to destination: URL) throws {
            let copy = try Shell.run(["cp", "-R", plugin.appendingPathComponent(source).path, destination.path])
            guard copy.succeeded else { throw SnapshotError("Could not copy \(source): \(copy.stderr)") }
        }
        try copy("skills", to: skills)
        try copy(".claude-plugin/plugin.json", to: metadata.appendingPathComponent("plugin.json"))
        if files.fileExists(atPath: plugin.appendingPathComponent(".mcp.json").path) {
            try copy(".mcp.json", to: metadata.appendingPathComponent("mcp.json"))
        }
        // Xcode exports the files read-only; make them writable so the next snapshot can replace them.
        let chmod = try Shell.run(["chmod", "-R", "u+w", skills.path, metadata.path])
        guard chmod.succeeded else { throw SnapshotError("Could not make the copied files writable: \(chmod.stderr)") }
        for path in try files.subpathsOfDirectory(atPath: skills.path) where path.split(separator: "/").last == ".DS_Store" {
            try files.removeItem(at: skills.appendingPathComponent(path))
        }

        let names = try Self.skills(in: skills)
        try Data(record(of: names).utf8).write(to: directory.appendingPathComponent("snapshot.json"))
        return names
    }

    private static func skills(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path)
            .filter { FileManager.default.fileExists(atPath: folder.appendingPathComponent("\($0)/SKILL.md").path) }
            // As paths, the order of the existing snapshots: `translation-coordinator/` before `translation/`.
            .sorted { "\($0)/" < "\($1)/" }
    }

    /// `snapshot.json`, which `check` reads. Its layout is fixed so that a repeated snapshot changes nothing.
    private func record(of skills: [String]) -> String {
        """
        {
          "xcode": {
            "version": "\(xcode.version)",
            "build": "\(xcode.build)",
            "prerelease": \(label != nil),
            "licenseType": "\(xcode.licenseType ?? "")"
          },
          "exportCommand": "\(Self.exportCommand.joined(separator: " "))",
          "skills": [
        \(skills.map { "    \"\($0)\"" }.joined(separator: ",\n"))
          ]
        }

        """
    }
}
