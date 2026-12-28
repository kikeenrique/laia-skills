import Foundation

/// `skills.json` at the repo root: which skills come from which source.
public struct SkillsManifest: Codable, Sendable {
    public var skills: [String: SkillEntry]
    /// Claude Code plugins expected to be installed (`<plugin>@<marketplace>`), so `doctor` can report
    /// missing and unexpected ones. Installing them stays with `/plugin`. Nil: not tracked.
    public var claudePlugins: [String]?

    public init(skills: [String: SkillEntry], claudePlugins: [String]? = nil) {
        self.skills = skills
        self.claudePlugins = claudePlugins
    }
}

extension SkillsManifest {
    public func installedName(for name: String) -> String {
        skills[name]?.installAs ?? name
    }

    /// Canonical names mapped to their distinct local names for installed skills.
    public var aliases: [String: String] {
        Dictionary(uniqueKeysWithValues: skills.compactMap { name, entry in
            guard !entry.isDisabled, let alias = entry.installAs, alias != name else { return nil }
            return (name, alias)
        })
    }

    /// Alias names reserve their spelling even when the skill is disabled.
    public func validateInstallNames() throws {
        var owners = Dictionary(uniqueKeysWithValues: skills.keys.map { ($0, $0) })
        for name in skills.keys.sorted() {
            guard let alias = skills[name]?.installAs else { continue }
            guard alias.count <= 64,
                  alias.range(of: #"\A[a-z0-9]+(-[a-z0-9]+)*\z"#, options: .regularExpression) != nil else {
                throw ConfigError.invalidInstallName(name, alias)
            }
            if let owner = owners[alias], owner != name {
                throw ConfigError.installNameCollision(alias, name, owner)
            }
            owners[alias] = name
        }
    }

    /// Writes skills.json in its hand-edited layout: one line per skill, sorted by name.
    public func write(to url: URL, schema: String = "./tools/config/schemas/skills.schema.json") throws {
        try validateInstallNames()
        func quoted(_ text: String) -> String {
            let data = (try? JSONSerialization.data(withJSONObject: [text], options: [.withoutEscapingSlashes])) ?? Data()
            return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
        }
        let lines = skills.keys.sorted().map { name -> String in
            let entry = skills[name]!
            var fields = ["\"source\": \(quoted(entry.source))"]
            if let path = entry.path { fields.append("\"path\": \(quoted(path))") }
            if let alias = entry.installAs { fields.append("\"installAs\": \(quoted(alias))") }
            if let skip = entry.skipMirrors {
                fields.append("\"skipMirrors\": [\(skip.map(quoted).joined(separator: ", "))]")
            }
            if entry.isDisabled { fields.append("\"disabled\": true") }
            return "    \(quoted(name)): { \(fields.joined(separator: ", ")) }"
        }
        let plugins = claudePlugins.map { "  \"claudePlugins\": [\($0.map(quoted).joined(separator: ", "))],\n" } ?? ""
        let text = """
        {
          "$schema": \(quoted(schema)),
        \(plugins)  "skills": {
        \(lines.joined(separator: ",\n"))
          }
        }

        """
        try Data(text.utf8).write(to: url, options: .atomic)
    }
}

public struct SkillEntry: Codable, Sendable, Equatable {
    /// `first-party`, or a submodule path such as `third-party/owner__repo` or `first-party/<plugin>/upstream`.
    public var source: String
    /// Folder of the skill inside the source; only needed when the name alone is ambiguous.
    public var path: String?
    /// Mirrors (keys of `mirrors` in agents.json) that get no link, e.g. `["claude"]` for a skill Claude
    /// already gets another way. The hub copy is installed as usual.
    public var skipMirrors: [String]?
    /// Kept in skills.json (pinned, checked, upgraded) but installed nowhere: `sync` removes the hub copy
    /// and its mirror links, and `install` refuses it. Nil or false: installed as usual.
    public var disabled: Bool?
    /// Optional local name used in the hub and mirror folders, independent of the source name.
    public var installAs: String?

    public init(source: String, path: String? = nil, skipMirrors: [String]? = nil, disabled: Bool? = nil,
                installAs: String? = nil) {
        self.source = source
        self.path = path
        self.skipMirrors = skipMirrors
        self.disabled = disabled
        self.installAs = installAs
    }

    public static let firstParty = "first-party"

    public var isDisabled: Bool {
        disabled == true
    }

    public func skips(mirror: String) -> Bool {
        skipMirrors?.contains(mirror) == true
    }
}

/// `tools/config/agents.json`: the hub every skill is copied into, and the mirror folders linking to it.
public struct AgentsConfig: Codable, Sendable {
    public var hub: AgentTarget
    public var mirrors: [String: AgentTarget]

    public init(hub: AgentTarget, mirrors: [String: AgentTarget]) {
        self.hub = hub
        self.mirrors = mirrors
    }
}

public struct AgentTarget: Codable, Sendable {
    public var path: String
    public var description: String?

    public init(path: String, description: String? = nil) {
        self.path = path
        self.description = description
    }

    /// The path with a leading `~` replaced by the home directory.
    public func url(home: URL) -> URL {
        expandTilde(path, home: home)
    }
}

public func expandTilde(_ path: String, home: URL) -> URL {
    if path == "~" { return home }
    if path.hasPrefix("~/") {
        return home.appendingPathComponent(String(path.dropFirst(2)))
    }
    return URL(fileURLWithPath: path)
}

public enum ConfigError: Error, CustomStringConvertible {
    case repoNotFound(URL)
    case unreadable(URL, Error)
    case invalidInstallName(String, String)
    case installNameCollision(String, String, String)

    public var description: String {
        switch self {
        case let .repoNotFound(start):
            return "No skills.json found in \(start.path) or any parent folder. Run inside the skills repo or pass --repo."
        case let .unreadable(url, error):
            return "Cannot read \(url.lastPathComponent): \(error)"
        case let .invalidInstallName(name, alias):
            return "skills.json: \(name) installAs '\(alias)' must be lowercase hyphen-case (at most 64 characters)"
        case let .installNameCollision(alias, name, owner):
            return "skills.json: \(name) installAs '\(alias)' conflicts with \(owner)"
        }
    }
}

/// The skills repo: its root folder and the configs inside it.
public struct Repository: Sendable {
    public let root: URL
    public let manifest: SkillsManifest
    public let agents: AgentsConfig

    public static let manifestFile = "skills.json"
    public static let agentsFile = "tools/config/agents.json"

    public init(root: URL) throws {
        self.root = root.standardizedFileURL
        manifest = try Self.decode(SkillsManifest.self, at: self.root.appendingPathComponent(Self.manifestFile))
        try manifest.validateInstallNames()
        agents = try Self.decode(AgentsConfig.self, at: self.root.appendingPathComponent(Self.agentsFile))
    }

    /// Walks up from `start` until a folder containing `skills.json` is found.
    public static func locate(from start: URL) throws -> Repository {
        try Repository(root: root(from: start))
    }

    /// The same folder, without reading any config.
    public static func root(from start: URL) throws -> URL {
        var current = start.standardizedFileURL
        while true {
            if FileManager.default.fileExists(atPath: current.appendingPathComponent(manifestFile).path) {
                return current
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path { throw ConfigError.repoNotFound(start) }
            current = parent
        }
    }

    static func decode<T: Decodable>(_ type: T.Type, at url: URL) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: Data(contentsOf: url))
        } catch {
            throw ConfigError.unreadable(url, error)
        }
    }
}

/// Machine-specific locations, injectable for tests.
public struct Environment: Sendable {
    public let home: URL
    public let variables: [String: String]

    public init(home: URL, variables: [String: String] = [:]) {
        self.home = home
        self.variables = variables
    }

    public static var current: Environment {
        let variables = ProcessInfo.processInfo.environment
        let home = variables["HOME"].map { URL(fileURLWithPath: $0) }
            ?? FileManager.default.homeDirectoryForCurrentUser
        return Environment(home: home, variables: variables)
    }

    /// Install state written by `laiaskills install`/`sync` (phase 2).
    public var stateFile: URL { home.appendingPathComponent(".agents/.laiaskills.json") }
    /// Previous copies of skills and lock files that laiaskills replaced.
    public var backups: URL { home.appendingPathComponent(".agents/.laiaskills/backups") }
    /// Lock file of the `npx skills` CLI.
    public var skillsCLILock: URL { home.appendingPathComponent(".agents/.skill-lock.json") }
    /// Claude Code's record of installed plugins.
    public var claudePlugins: URL { home.appendingPathComponent(".claude/plugins/installed_plugins.json") }
    /// Claude Code's record of added marketplaces and where they are cloned.
    public var claudeMarketplaces: URL { home.appendingPathComponent(".claude/plugins/known_marketplaces.json") }
}
