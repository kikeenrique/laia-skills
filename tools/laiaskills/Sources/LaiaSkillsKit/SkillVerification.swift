import Foundation

public struct SkillProbe: Codable, Equatable, Sendable {
    public let id: String
    public let skill: String
    public let prompt: String
    public let shouldTrigger: Bool
}

public struct SkillProbeResult: Codable, Sendable {
    public let agent: String
    public let id: String
    public let skill: String
    public let status: String
    public let detail: String
    public let observed: [String]
}

private struct ProbeError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

public enum SkillVerification {
    public static func cases(repo: Repository) throws -> [SkillProbe] {
        let file = repo.root.appendingPathComponent("tools/config/skill-probes.json")
        let probes = try Repository.decode([SkillProbe].self, at: file)
        var ids = Set<String>()
        for probe in probes {
            let id = probe.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty, id == probe.id, ids.insert(id).inserted else {
                throw ProbeError("skill-probes.json requires unique, nonempty case IDs without surrounding whitespace.")
            }
            let prompt = probe.prompt.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !prompt.isEmpty, !prompt.hasPrefix("-"), !prompt.contains("\0") else {
                throw ProbeError("Case \(id) needs a nonempty prompt that cannot be mistaken for a CLI flag.")
            }
            guard repo.manifest.skills[probe.skill]?.isDisabled == false else {
                throw ProbeError("Case \(id) requires an enabled skill in skills.json.")
            }
        }
        return probes
    }

    public static func run(repo: Repository, environment: Environment, agent: String,
                           probes: [SkillProbe]) throws -> [SkillProbeResult] {
        guard agent == "codex" || agent == "claude" else { throw ProbeError("Unsupported agent.") }
        let configured = try cases(repo: repo)
        guard probes.allSatisfy(configured.contains), Set(probes.map(\.id)).count == probes.count else {
            throw ProbeError("Select distinct cases from the current skill-probes.json.")
        }
        // Filtering the run must not hide competing skills from the positive checks.
        let suite = Set(configured.map(\.skill))
        let inspector = InstallInspector(agents: repo.agents, environment: environment)
        let mirror = repo.agents.mirrors["claude"]?.url(home: environment.home)
        var roots = [inspector.hub]
        if agent == "claude", let mirror { roots.append(mirror) }
        let installer = Installer(repo: repo, environment: environment)
        let submodules = try Submodules.load(repo: repo.root)
        var ready = Set<String>()
        for name in Set(probes.map(\.skill)) {
            guard let entry = repo.manifest.skills[name], inspector.hubState(name) == .managed else { continue }
            if agent == "claude" {
                guard let mirror, inspector.mirrorState(name, in: mirror) == .linked else { continue }
            }
            let skill = SkillResolver.resolve(name: name, entry: entry, repo: repo.root, submodules: submodules)
            if installer.status(of: skill) == .upToDate { ready.insert(name) }
        }

        var stopped = false
        let results = probes.map { probe -> SkillProbeResult in
            func result(_ status: String, _ detail: String, _ observed: [String] = []) -> SkillProbeResult {
                SkillProbeResult(agent: agent, id: probe.id, skill: probe.skill, status: status,
                                 detail: detail, observed: observed)
            }
            guard ready.contains(probe.skill) else {
                return result("drift", "Check the installation and mirror with laiaskills sync --dry-run.")
            }
            guard !stopped else { return result("unavailable", "Skipped after an earlier CLI or provider failure.") }
            let response: CommandResult
            do {
                response = try invoke(agent, prompt: probe.prompt, repo: repo, environment: environment)
            } catch ShellError.captureTimedOut {
                stopped = true
                return result("unavailable", "CLI exceeded the 120 second limit.")
            } catch {
                stopped = true
                return result("unavailable", "Could not initialise the probe or run the CLI.")
            }
            do {
                guard response.succeeded else {
                    stopped = true
                    if let reason = usageLimit(response) { return result("unavailable", reason) }
                    return result("unavailable", response.status == 127 ? "CLI not found on PATH."
                                  : "CLI exited with status \(response.status). Check the configured CLI and model.")
                }
                let observed = try SkillTrace.observed(agent: agent, output: response.stdout, roots: roots)
                let matched = probe.shouldTrigger
                    ? suite.intersection(observed) == [probe.skill]
                    : !observed.contains(probe.skill)
                let detail = probe.shouldTrigger
                    ? (matched ? "Only the target skill was observed from the suite." : "Expected only the target skill from the suite.")
                    : (matched ? "No load of the target skill was observed." : "Unexpected load of the target skill.")
                return result(matched ? "verified" : "mismatch", detail, observed)
            } catch SkillTrace.Failure.provider {
                stopped = true
                return result("unavailable", usageLimit(response) ?? "Provider error. Check authentication and model settings.")
            } catch {
                return result("unavailable", "No usable skill trace.")
            }
        }

        // A missing read only supports a negative result if this run could observe the target.
        let pairs = zip(probes, results)
        let visible = Set(pairs.compactMap { probe, result in
            probe.shouldTrigger && result.observed.contains(probe.skill) ? probe.skill : nil
        })
        return pairs.map { probe, result in
            guard !probe.shouldTrigger, result.status == "verified", !visible.contains(probe.skill) else { return result }
            return SkillProbeResult(agent: agent, id: probe.id, skill: probe.skill, status: "inconclusive",
                                    detail: "No target load observed in either case.", observed: result.observed)
        }
    }

    private static func usageLimit(_ response: CommandResult) -> String? {
        let output = (response.stderr + "\n" + response.stdout).lowercased()
        let markers = ["weekly limit", "daily limit", "session limit", "usage limit", "rate limit",
                       "rate_limit_error", "rate_limit_exceeded", "too many requests", "quota exceeded"]
        return markers.contains(where: output.contains) ? "Provider usage limit reached." : nil
    }

    private static func invoke(_ agent: String, prompt: String, repo: Repository,
                               environment: Environment) throws -> CommandResult {
        let directory = repo.root.appendingPathComponent("tmp/laiaskills-verify/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Git(directory).run("init", "--quiet")
        let question = prompt + "\n\nAnswer briefly in chat only. Do not edit files or run project commands."
        var command = ["HOME=\(environment.home.path)"]
        if agent == "codex" {
            command += ["codex", "exec", "--ephemeral", "--sandbox", "read-only", "--json", question]
        } else {
            command += ["claude", "-p", question, "--tools", "Skill,Read", "--allowedTools", "Skill,Read",
                        "--no-session-persistence", "--strict-mcp-config", "--output-format", "stream-json", "--verbose"]
        }
        return try Shell.run(command, in: directory, timeoutSeconds: 120)
    }
}
