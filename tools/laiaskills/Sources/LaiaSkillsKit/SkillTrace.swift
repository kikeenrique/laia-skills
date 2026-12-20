import Foundation

/// Record only completed reads or skill invocations. Provider output stays out of errors and reports.
enum SkillTrace {
    enum Failure: Error { case invalid, provider }
    private typealias Object = [String: Any]

    static func observed(agent: String, output: String, roots: [URL]) throws -> [String] {
        var observed = Set<String>()
        var pending: [String: String] = [:]
        var answered = false
        var finished = false
        for line in output.split(whereSeparator: \.isNewline) {
            guard !finished, let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object,
                  let type = event["type"] as? String else { throw Failure.invalid }
            switch (agent, type) {
            case (_, "error"), ("codex", "turn.failed"):
                throw Failure.provider
            case ("codex", "thread.started"), ("codex", "turn.started"),
                 ("codex", "item.started"), ("codex", "item.updated"):
                continue
            case ("codex", "item.completed"):
                guard let item = event["item"] as? Object, let kind = item["type"] as? String else {
                    throw Failure.invalid
                }
                if kind == "error" { throw Failure.provider }
                if kind == "agent_message" {
                    answered = !(item["text"] as? String ?? "").isEmpty
                } else if kind == "command_execution" {
                    guard let command = item["command"] as? String, let code = item["exit_code"] as? Int else {
                        throw Failure.invalid
                    }
                    guard code == 0, item["status"] == nil || item["status"] as? String == "completed" else { continue }
                    guard let text = item["aggregated_output"] as? String else { throw Failure.invalid }
                    let line = unwrapShell(command)
                    if let path = readPath(line), let file = installed(path, roots: roots),
                       try matches(text, file: file) {
                        observed.insert(file.deletingLastPathComponent().lastPathComponent)
                    } else if let file = try combinedRead(line, output: text, roots: roots) {
                        observed.insert(file.deletingLastPathComponent().lastPathComponent)
                    } else if ambiguousRead(command, output: text) {
                        throw Failure.invalid
                    }
                }
            case ("codex", "turn.completed"):
                guard answered else { throw Failure.invalid }
                finished = true
            case ("claude", "system"), ("claude", "rate_limit_event"), ("claude", "stream_event"):
                continue
            case ("claude", "assistant"), ("claude", "user"):
                if event["error"] is String { throw Failure.provider }
                guard let message = event["message"] as? Object else { throw Failure.invalid }
                // Claude can follow a Skill result with the skill body as a user message.
                if type == "user", message["content"] is String { continue }
                guard let blocks = message["content"] as? [Object] else { throw Failure.invalid }
                for block in blocks {
                    guard let kind = block["type"] as? String else { throw Failure.invalid }
                    if type == "assistant", kind == "tool_use" {
                        guard let id = block["id"] as? String, !id.isEmpty, pending[id] == nil,
                              let name = block["name"] as? String,
                              let input = block["input"] as? Object else { throw Failure.invalid }
                        if name == "Skill", let skill = input["skill"] as? String,
                           !skill.contains("/"), !skill.isEmpty, skill != ".", skill != "..",
                           roots.contains(where: { FileManager.default.fileExists(atPath: $0.appendingPathComponent("\(skill)/SKILL.md").path) }) {
                            pending[id] = skill
                        } else if name == "Read", let path = input["file_path"] as? String,
                                  let file = installed(path, roots: roots) {
                            pending[id] = file.deletingLastPathComponent().lastPathComponent
                        }
                    } else if type == "user", kind == "tool_result" {
                        guard let id = block["tool_use_id"] as? String, !id.isEmpty,
                              block["is_error"] == nil || block["is_error"] is Bool else { throw Failure.invalid }
                        if let skill = pending.removeValue(forKey: id),
                           block["is_error"] == nil || block["is_error"] as? Bool == false {
                            observed.insert(skill)
                        }
                    }
                }
            case ("claude", "result"):
                guard let subtype = event["subtype"] as? String else { throw Failure.invalid }
                guard subtype == "success", event["is_error"] as? Bool != true else { throw Failure.provider }
                guard pending.isEmpty else { throw Failure.invalid }
                finished = true
            default:
                throw Failure.invalid
            }
        }
        guard finished else { throw Failure.invalid }
        return observed.sorted()
    }

    /// A pipeline, command list or multi-file read can mix several outputs. Frontmatter in
    /// the combined output prevents a negative verdict even when its source is unclear.
    private static func ambiguousRead(_ command: String, output: String) -> Bool {
        guard command.contains("SKILL.md"),
              command.contains(where: { ";&|$`\n".contains($0) }) || command.ranges(of: "SKILL.md").count > 1
        else { return false }
        let lines = output.split(whereSeparator: \.isNewline)
        return lines.contains("---") && lines.contains { $0.hasPrefix("name:") }
    }

    /// Accept only one installed skill and simple project files in a list of direct cat
    /// commands. A name in combined output is insufficient without matching body text.
    private static func combinedRead(_ line: String, output: String, roots: [URL]) throws -> URL? {
        guard line.contains("SKILL.md"), line.contains(";") || line.contains("&&"),
              !line.contains(where: \.isNewline) else { return nil }
        var skill: URL?
        for component in line.split(separator: #/\s*(?:;|&&)\s*/#, omittingEmptySubsequences: false) {
            guard let read = component.wholeMatch(of: #/(?:rtk\s+(?:proxy\s+)?)?cat\s+(?:--\s+)?([a-zA-Z0-9_~./ \t-]+)/#) else {
                return nil
            }
            for path in read.1.split(whereSeparator: \.isWhitespace) {
                if let file = installed(String(path), roots: roots) {
                    guard skill == nil else { return nil }
                    skill = file
                } else if path.contains("SKILL.md") || path.wholeMatch(of: #/(?:\./)?(?:[\w][\w.-]*/)*[\w][\w.-]*\.(?:md|txt|swift)/#) == nil {
                    return nil
                }
            }
        }
        guard let skill else { return nil }
        let source = try String(contentsOf: skill, encoding: .utf8)
        let lines = source.split(whereSeparator: \.isNewline)
        guard lines.first == "---", let end = lines.dropFirst().firstIndex(of: "---"),
              lines[..<end].contains(where: { $0.hasPrefix("name:") }), end + 1 < lines.count,
              output.split(whereSeparator: \.isNewline).contains(lines.prefix(end + 2)) else {
            throw Failure.invalid
        }
        return skill
    }

    private static func unwrapShell(_ command: String) -> String {
        let line = command.trimmingCharacters(in: .whitespacesAndNewlines)
        if let shell = line.wholeMatch(of: #/(?:/\S+/)?(?:ba|z)?sh\s+-[il]*c\s+(.+)/#) {
            return unquote(String(shell.1))
        }
        return line
    }

    private static func readPath(_ line: String) -> String? {
        guard let read = line.wholeMatch(of: #/(?:\S*/)?(?:rtk\s+(?:proxy\s+)?)?(?:\S*/)?(?:cat|head(?:\s+-(?:n\s*)?\d+)?|sed\s+-n\s+['"]?\d+(?:,\d+)?p['"]?)\s+(?:--\s+)?(.+)/#) else {
            return nil
        }
        return unquote(String(read.1))
    }

    private static func unquote(_ value: String) -> String {
        guard value.count >= 2, value.first == value.last, value.first == "'" || value.first == "\"" else { return value }
        return String(value.dropFirst().dropLast())
    }

    private static func installed(_ path: String, roots: [URL]) -> URL? {
        for root in roots {
            let home = root.deletingLastPathComponent().deletingLastPathComponent()
            let expanded = path.hasPrefix("~/") ? home.path + path.dropFirst() : path
            guard expanded.hasPrefix(root.path + "/") else { continue }
            let parts = expanded.dropFirst(root.path.count + 1).split(separator: "/", omittingEmptySubsequences: false)
            guard parts.count == 2, parts[1] == "SKILL.md", !parts[0].isEmpty,
                  parts[0] != ".", parts[0] != "..", FileManager.default.fileExists(atPath: expanded) else { continue }
            return URL(fileURLWithPath: expanded)
        }
        return nil
    }

    private static func matches(_ text: String, file: URL) throws -> Bool {
        guard let source = try? String(contentsOf: file, encoding: .utf8) else { throw Failure.invalid }
        let lines = Set(text.split(whereSeparator: \.isNewline))
        let installed = source.split(whereSeparator: \.isNewline)
        if installed.first == "---", lines.contains("---"),
           let name = installed.dropFirst().prefix(while: { $0 != "---" }).first(where: { $0.hasPrefix("name:") }),
           lines.contains(name) { return true }
        return installed.contains { $0.count >= 80 && lines.contains($0) }
    }
}
