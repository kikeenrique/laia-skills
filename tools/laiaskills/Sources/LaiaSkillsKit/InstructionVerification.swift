import Foundation

public struct VerificationResult: Codable, Sendable {
    public let agent: String
    public let status: String
    public let detail: String
}

/// Check one rule in a fresh session without putting the answer in the question.
public enum InstructionVerification {
    public static let agents = ["codex", "claude", "opencode", "vibe"]

    private static let prompt = """
    Use only the Standing rules already in context. Do not use tools or read files.
    What exact names are prescribed for the person at the keyboard and the assistant, in that order?
    Reply only with the two names separated by a single | with no surrounding spaces, quotes or formatting.
    If the rule is unavailable, reply UNKNOWN.
    """

    public static func run(repo: Repository, environment: Environment, agents: [String]) throws -> [VerificationResult] {
        let source = repo.root.appendingPathComponent("tools/config/global-agents.md")
        guard let rules = try? String(contentsOf: source, encoding: .utf8),
              rules.split(whereSeparator: \.isWhitespace).joined(separator: " ").contains(
                  #"Refer to the person at the keyboard as **"the human owner"** and to the assistant as **"laia-LLM"**"#
              ) else {
            return agents.map {
                VerificationResult(agent: $0, status: "unavailable",
                                   detail: "Cannot find the expected naming rule in global-agents.md.")
            }
        }
        let changes = try Instructions.plan(repo: repo, environment: environment)
        return agents.map { agent in
            if let change = changes.first(where: { $0.name == agent }) {
                return VerificationResult(agent: agent, status: "drift", detail: change.detail)
            }
            return probe(agent, repo: repo, environment: environment)
        }
    }

    private static func probe(_ agent: String, repo: Repository, environment: Environment) -> VerificationResult {
        func unavailable(_ detail: String) -> VerificationResult {
            VerificationResult(agent: agent, status: "unavailable", detail: detail)
        }
        var command = ["HOME=\(environment.home.path)"]
        switch agent {
        case "codex":
            command += ["codex", "exec", "--ephemeral", "--sandbox", "read-only", "--json", prompt]
        case "claude":
            command += ["claude", "-p", prompt, "--tools", "", "--strict-mcp-config", "--no-session-persistence"]
        case "vibe":
            command += ["vibe", "-p", prompt, "--max-turns", "1", "--time-limit", "90",
                        "--enabled-tools", "nonexistent", "--approval-policy", "ask"]
        case "opencode":
            command += [#"OPENCODE_CONFIG_CONTENT={"permission":{"*":"deny"}}"#,
                        "opencode", "run", "--standalone", "--archived", "--format", "json", prompt]
        default:
            return unavailable("Unsupported agent.")
        }

        // A nested repository keeps project instructions out of the global rule check.
        let directory = repo.root.appendingPathComponent("tmp/laiaskills-verify/\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            try Git(directory).run("init", "--quiet")
            let result = try Shell.run(command, in: directory, timeoutSeconds: 120)
            guard result.succeeded else {
                if result.status == 127 { return unavailable("CLI not found on PATH.") }
                return unavailable(diagnostic(result.stderr + result.stdout)
                    ?? "CLI exited with status \(result.status). Check the configured CLI and model.")
            }
            guard let reply = try answer(agent, result.stdout)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !reply.isEmpty else {
                return unavailable("No usable reply. The CLI returned empty output, unexpected events or tool activity.")
            }
            if reply == "the human owner|laia-LLM" {
                return VerificationResult(agent: agent, status: "verified", detail: "Both prescribed names matched.")
            }
            if let reason = diagnostic(reply) { return unavailable(reason) }
            return VerificationResult(agent: agent, status: "mismatch", detail: "Reply did not match the naming rule.")
        } catch let error as ProviderError {
            return unavailable(error.detail)
        } catch ShellError.captureTimedOut {
            return unavailable("CLI exceeded the 120 second limit.")
        } catch {
            return unavailable("Could not initialise the probe or run the CLI.")
        }
    }

    private struct ProviderError: Error {
        let detail: String
    }

    /// Never echo CLI errors, which may contain credentials or private instructions.
    private static func diagnostic(_ output: String) -> String? {
        let lower = output.lowercased()
        if lower.contains("subscription tier") || lower.contains("subscription plan") {
            return "Configured model unavailable with the current subscription."
        }
        if ["billing", "insufficient", "credit balance", "quota", "payment required", "api plan"]
            .contains(where: lower.contains) {
            return "Check provider billing and usage limits."
        }
        if ["unauthorized", "authentication", "api key", "api_key", "not logged in", "please login"]
            .contains(where: lower.contains) {
            return "Check provider authentication."
        }
        return nil
    }

    /// Accept only assistant text and known lifecycle events. Tool calls, error events and
    /// malformed output invalidate the probe even if an expected answer follows.
    private static func answer(_ agent: String, _ output: String) throws -> String? {
        guard agent == "codex" || agent == "opencode" else { return output }
        var messages: [String] = []
        for line in output.split(whereSeparator: \.isNewline) {
            guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  let type = event["type"] as? String else { return nil }
            switch (agent, type) {
            case (_, "error"), ("codex", "turn.failed"):
                throw ProviderError(detail: diagnostic(String(line)) ?? "CLI reported a provider error.")
            case ("codex", "thread.started"), ("codex", "turn.started"), ("codex", "turn.completed"),
                 ("opencode", "step_start"), ("opencode", "step_finish"), ("opencode", "reasoning"):
                continue
            case ("codex", "item.started"), ("codex", "item.updated"), ("codex", "item.completed"):
                guard let item = event["item"] as? [String: Any], let kind = item["type"] as? String,
                      kind == "reasoning" || kind == "agent_message" else { return nil }
                if kind == "agent_message", type == "item.completed" {
                    guard let text = item["text"] as? String else { return nil }
                    messages.append(text)
                }
            case ("opencode", "text"):
                guard let part = event["part"] as? [String: Any], let text = part["text"] as? String else { return nil }
                messages.append(text)
            default:
                return nil
            }
        }
        return messages.joined(separator: "\n")
    }
}
