import Foundation

/// Record only completed reads or skill invocations. Provider output stays out of errors and reports.
enum SkillTrace {
    enum Failure: Error { case invalid, provider }
    private typealias Object = [String: Any]

    static func observed(agent: String, output: String, roots: [URL]) throws -> [String] {
        var observed = Set<String>()
        var unclear = Set<String>()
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
                    guard let text = item["aggregated_output"] as? String else {
                        guard code == 0 else { continue }
                        throw Failure.invalid
                    }
                    let read = reads(command, output: text, succeeded: code == 0, roots: roots)
                    observed.formUnion(read.opened)
                    unclear.formUnion(read.unclear)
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
        guard finished, unclear.isSubset(of: observed) else { throw Failure.invalid }
        return observed.sorted()
    }

    /// Which skills a shell command opened. It counts when the output has the start of the skill, however the
    /// command read it (`cat`, `sed`, `rg`, …) and whatever else it printed. A read whose output doesn't show
    /// that start is unclear: the caller must not take it for a skill that stayed closed.
    private static func reads(_ command: String, output: String, succeeded: Bool,
                              roots: [URL]) -> (opened: Set<String>, unclear: Set<String>) {
        guard command.contains("SKILL.md") else { return ([], []) }
        let lines = output.split(whereSeparator: \.isNewline)
        /// `rg -n` and `nl` put a file name or a line number before each line.
        func printed(_ line: Substring) -> Bool { lines.contains { $0.hasSuffix(line) } }
        let readsWhole = command.contains(#/\b(?:cat|head|tail|sed|awk|nl|bat|less|rtk\s+read)\b/#)

        var opened = Set<String>(), unclear = Set<String>()
        for root in roots {
            let home = root.deletingLastPathComponent().deletingLastPathComponent().path
            let folders = [root.path] + ["~", "$HOME", "${HOME}"].map { $0 + root.path.dropFirst(home.count) }
            guard folders.contains(where: { command.contains($0) }) else { continue }
            for name in (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? [] {
                guard let source = try? String(contentsOf: root.appendingPathComponent("\(name)/SKILL.md"), encoding: .utf8) else { continue }
                let skill = source.split(whereSeparator: \.isNewline)
                guard skill.first == "---", let end = skill.dropFirst().firstIndex(of: "---") else { continue }
                let body = skill[(end + 1)...]
                let start = skill[..<end].filter { $0.hasPrefix("name:") } + body.prefix(2)
                if start.allSatisfy(printed) {
                    opened.insert(name)
                } else if succeeded, folders.contains(where: { command.contains("\($0)/\(name)/SKILL.md") }),
                          readsWhole || body.contains(where: { $0.count >= 80 && printed($0) }) {
                    unclear.insert(name)
                }
            }
        }
        return (opened, unclear)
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
}
