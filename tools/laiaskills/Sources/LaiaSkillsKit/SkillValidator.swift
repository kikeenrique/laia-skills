import Foundation
import Yams

/// What `laiaskills validate` found.
public struct ValidationReport: Codable, Sendable {
    public var errors: [String] = []
    public var warnings: [String] = []
    public var skills = 0
    public var markdownFiles = 0

    public var isValid: Bool { errors.isEmpty }
}

/// Checks the first-party skills, the marketplace and the laiaskills configs. It never looks inside
/// submodules, which are not cloned in CI; `laiaskills doctor` resolves them.
public struct SkillValidator {
    private let root: String
    /// Report agent-specific frontmatter keys as errors instead of warnings.
    private let strict: Bool
    private var report = ValidationReport()

    public static func run(repo: URL, strict: Bool = false) -> ValidationReport {
        var validator = SkillValidator(root: repo.standardizedFileURL.path, strict: strict)
        validator.validate()
        return validator.report
    }

    private init(root: String, strict: Bool) {
        self.root = root
        self.strict = strict
    }

    private mutating func validate() {
        let plugins = folders(in: "first-party")
        let skills = plugins.flatMap { folders(in: "\($0)/skills") }.filter { exists("\($0)/SKILL.md") }
        let published = plugins.filter { exists("\($0)/.claude-plugin/plugin.json") }

        if skills.isEmpty { error("No skill directories found") }
        for skill in skills {
            validateFrontmatter(of: skill)
            validateSidecar(of: skill)
        }
        for plugin in published { validatePlugin(plugin) }
        validateMarketplace(published)

        let docs = (exists("README.md") ? ["README.md"] : []) + skills.flatMap(markdownFiles)
        for file in docs { validateMarkdown(file) }
        validateReadme(published)
        validateManifest(skills: skills.map(name))
        validateRecheck()
        validateAgents()
        report.skills = skills.count
        report.markdownFiles = docs.count
    }

    // MARK: Skills

    private mutating func validateFrontmatter(of skill: String) {
        let file = "\(skill)/SKILL.md"
        guard let content = read(file) else { return }
        guard content.hasPrefix("---\n") else { return error("\(file): missing YAML frontmatter") }
        guard let match = content.prefixMatch(of: #/---\n((?s).*?)\n---/#) else {
            return error("\(file): invalid YAML frontmatter delimiter")
        }
        let parsed: Value
        do {
            parsed = try Value(yaml: String(match.1))
        } catch {
            return self.error("\(file): invalid YAML frontmatter: \(error)")
        }
        guard let fields = parsed.object else { return error("\(file): frontmatter must be a YAML mapping") }

        let agentKeys: Set = ["allowed-tools", "disable-model-invocation"]
        unexpectedKeys("\(file): unexpected frontmatter keys", fields,
                       allowed: agentKeys.union(["name", "description", "license", "metadata"]))
        let legacy = agentKeys.intersection(fields.keys).sorted()
        if !legacy.isEmpty {
            let message = "\(file): legacy agent-specific frontmatter keys: \(legacy.joined(separator: ", "))"
            if strict { error(message) } else { warning(message) }
        }

        if let name = fields["name"]?.text {
            if name != self.name(skill) {
                error("\(file): frontmatter name `\(name)` must match folder `\(self.name(skill))`")
            }
            if !Self.isHyphenCase(name) { error("\(file): frontmatter name must be lowercase hyphen-case") }
            if name.count > 64 { error("\(file): frontmatter name is too long (\(name.count), max 64)") }
        } else {
            error("\(file): missing string frontmatter field `name`")
        }

        if let description = fields["description"]?.text {
            let length = description.unicodeScalars.count
            if length > 1024 { error("\(file): description is too long (\(length), max 1024)") }
            if description.contains(where: { "<>".contains($0) }) {
                error("\(file): description cannot contain angle brackets")
            }
        } else {
            error("\(file): missing string frontmatter field `description`")
        }
    }

    /// `agents/openai.yaml`, the optional metadata Codex reads.
    private mutating func validateSidecar(of skill: String) {
        let file = "\(skill)/agents/openai.yaml"
        guard exists(file), let content = read(file) else { return }
        let parsed: Value
        do {
            parsed = try Value(yaml: content)
        } catch {
            return self.error("\(file): invalid YAML: \(error)")
        }
        guard let fields = parsed.object else { return error("\(file): must be a YAML mapping") }
        unexpectedKeys("\(file): unexpected top-level keys", fields, allowed: ["interface", "policy", "dependencies"])
        guard let interface = fields["interface"]?.object else {
            return error("\(file): missing mapping field `interface`")
        }
        unexpectedKeys("\(file): unexpected interface keys", interface,
                       allowed: ["display_name", "short_description", "icon_small", "icon_large", "brand_color", "default_prompt"])
        for field in ["display_name", "short_description"] where interface[field]?.text == nil {
            error("\(file): missing non-empty string field `interface.\(field)`")
        }
        if let prompt = interface.value("default_prompt"), prompt.text == nil {
            error("\(file): field `interface.default_prompt` must be a non-empty string")
        }
        if let color = interface.value("brand_color"), color.string?.wholeMatch(of: #/#[0-9A-Fa-f]{6}/#) == nil {
            error("\(file): field `interface.brand_color` must use `#RRGGBB`")
        }
        for field in ["icon_small", "icon_large"] {
            if let icon = interface.value(field) {
                validateIcon(icon, "\(file): field `interface.\(field)`", skill: skill)
            }
        }
    }

    private mutating func validateIcon(_ value: Value, _ label: String, skill: String) {
        guard value.text != nil, let path = value.string else { return error("\(label) must be a non-empty string") }
        if !path.hasPrefix("./") { error("\(label) must be a relative path starting with `./`") }
        guard !path.contains("..") else { return error("\(label) cannot contain `..`") }
        guard !path.hasPrefix("/") else { return error("\(label) must resolve inside the skill directory") }
        guard exists("\(skill)/\(path)") else { return error("\(label) points to missing asset: \(path)") }
        let type = URL(fileURLWithPath: path).pathExtension.lowercased()
        if !["png", "svg", "jpg", "jpeg", "webp"].contains(type) {
            error("\(label) must point to a PNG, SVG, JPEG, or WebP asset")
        }
    }

    // MARK: Plugins

    private mutating func validatePlugin(_ plugin: String) {
        let file = "\(plugin)/.claude-plugin/plugin.json"
        let folder = name(plugin)
        guard let manifest = json(file) else { return }

        if let name = manifest["name"]?.text {
            if name != folder { error("\(file): name `\(name)` must match folder `\(folder)`") }
        } else {
            error("\(file): missing string field `name`")
        }
        if let version = manifest["version"]?.text {
            if version.wholeMatch(of: #/\d+\.\d+\.\d+(?:-[0-9A-Za-z.\-]+)?(?:\+[0-9A-Za-z.\-]+)?/#) == nil {
                error("\(file): version `\(version)` is not valid semver (MAJOR.MINOR.PATCH)")
            }
        } else {
            error("\(file): missing string field `version`")
        }
        if manifest["description"]?.text == nil { error("\(file): missing string field `description`") }
        if !exists("\(plugin)/skills/\(folder)/SKILL.md") {
            error("\(file): expected skill at skills/\(folder)/SKILL.md")
        }
    }

    private mutating func validateMarketplace(_ plugins: [String]) {
        let file = ".claude-plugin/marketplace.json"
        guard let manifest = json(file) else { return }
        guard let entries = manifest["plugins"]?.array else { return error("\(file): must have a `plugins` array") }

        let listed = entries.compactMap { $0.object?["name"]?.string }
        let expected = plugins.map(name)
        for name in expected where !listed.contains(name) { error("\(file): plugin `\(name)` not listed in marketplace") }
        for name in listed where !expected.contains(name) { error("\(file): marketplace lists unknown plugin `\(name)`") }
        for entry in entries.compactMap(\.object) {
            for path in entry["skills"]?.array ?? [] {
                let path = path.string ?? ""
                if path.isEmpty || !exists("\(path)/SKILL.md") {
                    error("\(file): plugin `\(entry["name"]?.string ?? "")` lists missing skill path `\(path)`")
                }
            }
        }
    }

    // MARK: Markdown

    private mutating func validateMarkdown(_ file: String) {
        guard let content = read(file) else { return }
        for (index, line) in content.split(separator: "\n", omittingEmptySubsequences: false).enumerated()
        where line.range(of: "TODO", options: .caseInsensitive) != nil {
            error("\(file):\(index + 1): unresolved TODO marker")
        }
        let folder = URL(fileURLWithPath: file, relativeTo: URL(fileURLWithPath: "/")).deletingLastPathComponent().path
        for link in content.matches(of: #/!?\[[^\]]*\]\(([^)]+)\)/#) {
            guard let target = Self.localTarget(link.1) else { continue }
            let path = target.hasPrefix("/") ? target : "\(root)\(folder)/\(target)"
            if !FileManager.default.fileExists(atPath: path) {
                error("\(file): broken local Markdown link: \(target)")
            }
        }
    }

    private mutating func validateReadme(_ plugins: [String]) {
        guard exists("README.md") else { return error("README.md: missing") }
        guard let content = read("README.md") else { return }
        for plugin in plugins {
            let expected = "\(plugin)/skills/\(name(plugin))/SKILL.md"
            if !content.contains("(\(expected))"), !content.contains("(<\(expected)>)") {
                error("README.md: missing skill link to \(expected)")
            }
        }
    }

    /// The decoded file part of a link's target, or nil when it points at a website or inside the same page.
    private static func localTarget(_ raw: Substring) -> String? {
        let target = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // `<a b.md>` may have spaces; otherwise a space starts the link's title.
        let address = target.hasPrefix("<") ? target.dropFirst().prefix { $0 != ">" } : target.prefix { !$0.isWhitespace }
        let path = address.prefix { $0 != "#" }
        guard !path.isEmpty, !path.hasPrefix("//"), path.prefixMatch(of: #/[A-Za-z][A-Za-z0-9+.\-]*:/#) == nil else { return nil }
        return path.removingPercentEncoding ?? String(path)
    }

    // MARK: laiaskills configs (they match tools/config/schemas/*.schema.json)

    private mutating func validateManifest(skills existing: [String]) {
        let file = Repository.manifestFile
        guard let manifest = json(file) else { return }
        unexpectedKeys("\(file): unexpected keys", manifest, allowed: ["$schema", "claudePlugins", "skills"])
        if let plugins = manifest.value("claudePlugins"),
           plugins.distinctStrings?.allSatisfy({ $0.wholeMatch(of: #/[^@\s]+@[^@\s]+/#) != nil }) != true {
            error("\(file): `claudePlugins` must be a list of distinct `<plugin>@<marketplace>` strings")
        }
        guard let skills = manifest["skills"]?.object else { return error("\(file): needs a `skills` object") }

        let submodules = (exists(".gitmodules") ? read(".gitmodules") ?? "" : "")
            .matches(of: #/(?m)^\s*path\s*=\s*(\S+)\s*$/#).map { String($0.1) }
        var owners = Dictionary(uniqueKeysWithValues: skills.keys.map { ($0, $0) })
        for (name, value) in skills.sorted(by: { $0.key < $1.key }) {
            if !Self.isHyphenCase(name) { error("\(file): skill name `\(name)` must be lowercase hyphen-case") }
            guard let entry = value.object, let source = entry["source"]?.string else {
                error("\(file): `\(name)` needs a string `source`")
                continue
            }
            unexpectedKeys("\(file) `\(name)`: unexpected keys", entry,
                           allowed: ["source", "path", "installAs", "skipMirrors", "disabled"])
            if let alias = entry["installAs"] {
                if let alias = alias.string, alias.count <= 64, Self.isHyphenCase(alias) {
                    if let owner = owners[alias], owner != name {
                        error("\(file): `\(name)` installAs `\(alias)` conflicts with `\(owner)`")
                    } else {
                        owners[alias] = name
                    }
                } else {
                    error("\(file): `\(name)` installAs must be lowercase hyphen-case (at most 64 characters)")
                }
            }
            if let disabled = entry["disabled"], disabled != .bool(true) {
                error("\(file): `\(name)` disabled must be true (leave it out to enable)")
            }
            if source.wholeMatch(of: #/first-party|first-party/[^/]+/upstream|third-party/[^/]+/#) == nil {
                error("\(file): `\(name)` has invalid source `\(source)`")
            } else if source == SkillEntry.firstParty {
                if !existing.contains(name) { error("\(file): `\(name)` is not a first-party skill") }
            } else if !submodules.contains(source) {
                error("\(file): `\(name)` source `\(source)` is not a submodule path in .gitmodules")
            }
            if let path = entry.value("path"), path.string == nil { error("\(file): `\(name)` path must be a string") }
            if let skip = entry.value("skipMirrors"), skip.distinctStrings?.isEmpty != false {
                error("\(file): `\(name)` skipMirrors must be a non-empty list of distinct mirror ids")
            }
        }
        for name in existing where skills[name]?.object?["source"]?.string != SkillEntry.firstParty {
            warning("\(file): first-party skill `\(name)` is not listed, so laiaskills won't install it")
        }
    }

    private mutating func validateRecheck() {
        let file = RecheckConfig.file
        guard let config = json(file) else { return }
        unexpectedKeys("\(file): unexpected keys", config, allowed: ["$schema", "agent", "commands", "timeoutMinutes"])
        if let commands = config["commands"]?.object, !commands.isEmpty {
            for (id, command) in commands.sorted(by: { $0.key < $1.key })
            where command.strings?.contains("{prompt}") != true {
                error("\(file): command `\(id)` must be an array of strings containing \"{prompt}\"")
            }
            let agent = config["agent"]?.string ?? ""
            if commands[agent] == nil { error("\(file): agent `\(agent)` has no command") }
        } else {
            error("\(file): needs a non-empty `commands` object")
        }
        if case let .int(minutes)? = config["timeoutMinutes"], minutes > 0 {} else {
            error("\(file): `timeoutMinutes` must be a positive integer")
        }
        if !exists(RecheckConfig.promptFile) { error("\(RecheckConfig.promptFile): missing") }
    }

    private mutating func validateAgents() {
        let file = Repository.agentsFile
        guard let config = json(file) else { return }
        unexpectedKeys("\(file): unexpected keys", config, allowed: ["$schema", "hub", "mirrors"])
        var targets = [("hub", config["hub"])]
        if let mirrors = config["mirrors"]?.object {
            targets += mirrors.sorted { $0.key < $1.key }.map { ("mirrors.\($0.key)", $0.value) }
        } else {
            error("\(file): needs a `mirrors` object")
        }
        for (key, target) in targets {
            guard let fields = target?.object, fields["path"]?.string?.isEmpty == false else {
                error("\(file): `\(key)` needs a non-empty string `path`")
                continue
            }
            unexpectedKeys("\(file) `\(key)`: unexpected keys", fields, allowed: ["path", "description"])
        }
    }

    // MARK: Helpers. Paths are relative to the repo.

    private mutating func error(_ message: String) { report.errors.append(message) }
    private mutating func warning(_ message: String) { report.warnings.append(message) }

    private mutating func unexpectedKeys(_ label: String, _ fields: [String: Value], allowed: Set<String>) {
        let extra = Set(fields.keys).subtracting(allowed).sorted()
        if !extra.isEmpty { error("\(label): \(extra.joined(separator: ", "))") }
    }

    private func name(_ path: String) -> String { String(path.split(separator: "/").last ?? "") }
    private func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: "\(root)/\(path)") }

    private static func isHyphenCase(_ name: String) -> Bool {
        name.wholeMatch(of: #/[a-z0-9]+(?:-[a-z0-9]+)*/#) != nil
    }

    private func folders(in path: String) -> [String] {
        ((try? FileManager.default.contentsOfDirectory(atPath: "\(root)/\(path)")) ?? [])
            .filter { !$0.hasPrefix(".") }.sorted().map { "\(path)/\($0)" }
    }

    private func markdownFiles(in skill: String) -> [String] {
        ((try? FileManager.default.subpathsOfDirectory(atPath: "\(root)/\(skill)")) ?? [])
            .filter { $0.hasSuffix(".md") && !$0.split(separator: "/").contains { $0.hasPrefix(".") } }
            .sorted().map { "\(skill)/\($0)" }
    }

    private mutating func read(_ path: String) -> String? {
        guard let data = FileManager.default.contents(atPath: "\(root)/\(path)"),
              let text = String(data: data, encoding: .utf8) else {
            error("\(path): cannot be read as UTF-8 text")
            return nil
        }
        return text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text
    }

    private mutating func json(_ path: String) -> [String: Value]? {
        guard exists(path) else {
            error("\(path): missing")
            return nil
        }
        guard let content = read(path) else { return nil }
        do {
            guard let object = try JSONDecoder().decode(Value.self, from: Data(content.utf8)).object else {
                error("\(path): must be a JSON object")
                return nil
            }
            return object
        } catch {
            self.error("\(path): invalid JSON: \(error)")
            return nil
        }
    }
}

/// A parsed JSON or YAML value that keeps its type, so a wrong one can be reported instead of failing to decode.
private enum Value: Decodable, Equatable {
    case null, bool(Bool), int(Int), other, string(String), array([Value]), object([String: Value])

    init(yaml: String) throws {
        self.init(any: try Yams.load(yaml: yaml))
    }

    private init(any: Any?) {
        switch any {
        case let value as String: self = .string(value)
        case let value as [Any]: self = .array(value.map { Value(any: $0) })
        case let value as [AnyHashable: Any]:
            self = .object(Dictionary(value.map { ("\($0.key.base)", Value(any: $0.value)) }, uniquingKeysWith: { $1 }))
        case nil, is NSNull: self = .null
        default: self = .other // Frontmatter and sidecars have no number or boolean fields.
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null }
        else if let value = try? container.decode(Bool.self) { self = .bool(value) }
        else if let value = try? container.decode(Int.self) { self = .int(value) }
        else if let value = try? container.decode(String.self) { self = .string(value) }
        else if let value = try? container.decode([Value].self) { self = .array(value) }
        else if let value = try? container.decode([String: Value].self) { self = .object(value) }
        else { self = .other }
    }

    var string: String? { if case let .string(value) = self { value } else { nil } }
    var array: [Value]? { if case let .array(value) = self { value } else { nil } }
    var object: [String: Value]? { if case let .object(value) = self { value } else { nil } }

    /// The trimmed string, or nil when it is blank or not a string.
    var text: String? {
        let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Nil unless every element is a string.
    var strings: [String]? {
        guard let array else { return nil }
        let strings = array.compactMap(\.string)
        return strings.count == array.count ? strings : nil
    }

    var distinctStrings: [String]? {
        strings.flatMap { Set($0).count == $0.count ? $0 : nil }
    }
}

private extension [String: Value] {
    /// The value unless it is missing or null.
    func value(_ key: String) -> Value? {
        self[key].flatMap { $0 == .null ? nil : $0 }
    }
}
