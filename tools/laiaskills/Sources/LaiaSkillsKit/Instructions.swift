import Foundation

private struct InstructionError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

/// A custom config directory must not inherit permission to replace a different file.
private struct InstructionSnapshot: Codable, Equatable {
    let path: String
    let contents: Data
}

public struct InstructionChange: Sendable {
    public let name: String
    public let action: String
    public let detail: String
    fileprivate let destination: URL
    fileprivate let original: Data?
    fileprivate let desired: Data
    fileprivate let snapshot: URL
    fileprivate let previous: Data?
    fileprivate let backup: URL?

    public func apply() throws {
        guard action != "conflict" else { throw InstructionError(detail) }
        guard try Instructions.read(destination) == original,
              try Instructions.read(snapshot) == previous else {
            throw InstructionError("\(destination.path) or its install record changed during sync. Run sync again.")
        }
        if let backup, let original {
            let directory = backup.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            try Self.write(original, to: backup)
        }
        if original != desired {
            try Self.write(desired, to: destination)
        }
        let record = InstructionSnapshot(path: destination.path, contents: desired)
        try Self.write(JSONEncoder().encode(record), to: snapshot)
    }

    private static func write(_ data: Data, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
}

public enum Instructions {
    public static func plan(repo: Repository, environment: Environment, adopt: Bool = false) throws -> [InstructionChange] {
        let config = repo.root.appendingPathComponent("tools/config")
        let state = environment.home.appendingPathComponent(".agents/.laiaskills/instructions")
        guard let shared = try read(config.appendingPathComponent("global-agents.md")) else {
            if FileManager.default.fileExists(atPath: state.path) {
                throw InstructionError("Missing tools/config/global-agents.md for installed agent instructions.")
            }
            return []
        }
        guard let rules = String(data: shared, encoding: .utf8),
              !rules.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw InstructionError("global-agents.md must contain nonempty UTF-8 text.")
        }
        func directory(_ key: String, _ fallback: String) throws -> URL {
            guard let value = environment.variables[key], !value.isEmpty else {
                return environment.home.appendingPathComponent(fallback)
            }
            guard value.hasPrefix("/") else { throw InstructionError("\(key) must be an absolute path.") }
            return URL(fileURLWithPath: value, isDirectory: true).standardizedFileURL
        }
        let targets = try [
            ("codex", directory("CODEX_HOME", ".codex").appendingPathComponent("AGENTS.md")),
            ("claude", directory("CLAUDE_CONFIG_DIR", ".claude").appendingPathComponent("CLAUDE.md")),
            ("opencode", directory("XDG_CONFIG_HOME", ".config").appendingPathComponent("opencode/AGENTS.md")),
            ("vibe", directory("VIBE_HOME", ".vibe").appendingPathComponent("AGENTS.md")),
        ]
        var paths = Set<String>()
        var changes: [InstructionChange] = []
        for (name, destination) in targets {
            let directory = destination.deletingLastPathComponent().resolvingSymlinksInPath()
            let path = directory.appendingPathComponent(destination.lastPathComponent).path
            guard paths.insert(path.lowercased()).inserted else {
                throw InstructionError("Multiple agents use \(destination.path). Configure separate directories.")
            }
            var desired = shared
            if let extra = try read(config.appendingPathComponent("instructions/\(name).md")), !extra.isEmpty {
                desired.append(contentsOf: (rules.hasSuffix("\n") ? "\n" : "\n\n").utf8)
                desired.append(extra)
            }
            let snapshot = state.appendingPathComponent("\(name).json")
            let original: Data?
            let previous: Data?
            let record: InstructionSnapshot?
            var file = destination
            var fix = "Replace it with a regular file or remove it."
            do {
                original = try read(destination)
                file = snapshot
                fix = "It is the install record for \(destination.path). Remove it and run sync again."
                previous = try read(snapshot)
                record = try previous.map { try JSONDecoder().decode(InstructionSnapshot.self, from: $0) }
            } catch {
                // Only this agent is blocked. Adoption can't fix it, so `adopt` makes no difference.
                let detail = error is InstructionError
                    ? "\(error) \(fix)" : "\(file.path) can't be read. \(fix) \(error.localizedDescription)"
                changes.append(InstructionChange(name: name, action: "conflict", detail: detail, destination: destination,
                                                 original: nil, desired: desired, snapshot: snapshot,
                                                 previous: nil, backup: nil))
                continue
            }
            let managed = record?.path == destination.path && record?.contents == original
            if managed && original == desired { continue }

            let action: String
            var detail = destination.path
            var backup: URL?
            if original == nil {
                action = "install"
            } else if managed || original == desired {
                action = "update"
            } else if adopt {
                action = "adopt"
                let file = environment.backups.appendingPathComponent("instructions-\(UUID().uuidString)/\(name).md")
                backup = file
                detail += " (backup at \(file.path))"
            } else {
                action = "conflict"
                detail += " has local instructions. Review them before using --adopt-instructions."
            }
            changes.append(InstructionChange(name: name, action: action, detail: detail, destination: destination,
                                             original: original, desired: desired, snapshot: snapshot,
                                             previous: previous, backup: backup))
        }
        return changes
    }

    /// Only absence means a new install. Never follow a link, including a dangling one.
    fileprivate static func read(_ file: URL) throws -> Data? {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            guard attributes[.type] as? FileAttributeType == .typeRegular else {
                throw InstructionError("\(file.path) is not a regular file.")
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return nil
        }
        return try Data(contentsOf: file)
    }
}
