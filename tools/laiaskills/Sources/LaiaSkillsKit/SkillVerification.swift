import Foundation

public struct SkillProbe: Codable, Equatable, Sendable {
    public let id: String
    public let skill: String
    public let prompt: String
    public let shouldTrigger: Bool
    public let fixture: String?
}

public struct SkillProbeResult: Codable, Sendable {
    public let agent: String
    public let id: String
    public let skill: String
    public let trial: Int
    public let shouldTrigger: Bool
    public let extras: [String]
    public let status: String
    public let detail: String
    public let observed: [String]
}

public struct SkillSummary: Codable, Sendable {
    public let skill: String
    public let hits: Int
    public let positives: Int
    public let falseHits: Int
    public let negatives: Int
    public let overlaps: Int
    public let excluded: Int
    public let selectionRate: Double?
    public let falsePositiveRate: Double?
}

struct ProbeError: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}

public enum SkillVerification {
    public static func cases(repo: Repository) throws -> [SkillProbe] {
        try load(repo: repo).probes
    }

    private static func load(repo: Repository) throws -> (probes: [SkillProbe], fixtures: [String: SkillFixture]) {
        var fixtures: [String: SkillFixture] = [:]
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
            if let name = probe.fixture, fixtures[name] == nil {
                fixtures[name] = try SkillFixture(name: name, repo: repo)
            }
        }
        return (probes, fixtures)
    }

    public static func run(repo: Repository, environment: Environment, agent: String,
                           probes: [SkillProbe], trials: Int = 1, keepingOutputIn folder: URL? = nil) throws -> [SkillProbeResult] {
        guard agent == "codex" || agent == "claude" else { throw ProbeError("Unsupported agent.") }
        guard (1...20).contains(trials) else { throw ProbeError("Expected 1 to 20 trials.") }
        let (configured, fixtures) = try load(repo: repo)
        guard probes.allSatisfy(configured.contains), Set(probes.map(\.id)).count == probes.count else {
            throw ProbeError("Select distinct cases from the current skill-probes.json.")
        }
        // Filtering the run must not hide competing skills from the positive checks.
        let suite = Set(configured.map(\.skill))
        let inspector = InstallInspector(agents: repo.agents, environment: environment, manifest: repo.manifest)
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

        if let folder { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        var stopped = false
        let rounds = (1...trials).flatMap { trial in probes.map { (trial, $0) } }
        let results = rounds.map { trial, probe -> SkillProbeResult in
            func result(_ status: String, _ detail: String, _ observed: [String] = []) -> SkillProbeResult {
                let extras = observed.filter { $0 != probe.skill && suite.contains($0) }
                return SkillProbeResult(agent: agent, id: probe.id, skill: probe.skill, trial: trial,
                                        shouldTrigger: probe.shouldTrigger, extras: extras, status: status,
                                        detail: detail, observed: observed)
            }
            guard ready.contains(probe.skill) else {
                return result("drift", "Check the installation and mirror with laiaskills sync --dry-run.")
            }
            guard !stopped else { return result("unavailable", "Skipped after an earlier CLI or provider failure.") }
            let response: CommandResult
            do {
                response = try invoke(agent, prompt: probe.prompt, fixture: probe.fixture.flatMap { fixtures[$0] },
                                      repo: repo, environment: environment)
            } catch ShellError.captureTimedOut {
                stopped = true
                return result("unavailable", "CLI exceeded the 120 second limit.")
            } catch {
                stopped = true
                return result("unavailable", "Could not initialise the probe or run the CLI.")
            }
            if let folder {
                let output = folder.appendingPathComponent("\(agent)-\(probe.id)-\(trial).jsonl")
                try? response.stdoutData.write(to: output)
            }
            do {
                guard response.succeeded else {
                    stopped = true
                    if let reason = usageLimit(response) { return result("unavailable", reason) }
                    return result("unavailable", response.status == 127 ? "CLI not found on PATH."
                                  : "CLI exited with status \(response.status). Check the configured CLI and model.")
                }
                let physical = try SkillTrace.observed(agent: agent, output: response.stdout, roots: roots)
                let observed = Set(physical.map { inspector.recordedSkill(for: $0) ?? $0 }).sorted()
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
        let visible = Set(results.compactMap { result in
            result.shouldTrigger && result.observed.contains(result.skill) ? result.skill : nil
        })
        return results.map { result in
            guard !result.shouldTrigger, result.status == "verified", !visible.contains(result.skill) else { return result }
            return SkillProbeResult(agent: agent, id: result.id, skill: result.skill, trial: result.trial,
                                    shouldTrigger: false, extras: result.extras, status: "inconclusive",
                                    detail: "No target load observed in either case.", observed: result.observed)
        }
    }

    public static func summaries(_ results: [SkillProbeResult]) -> [SkillSummary] {
        Dictionary(grouping: results, by: \.skill).map { skill, rows in
            let scored = rows.filter { $0.status == "verified" || $0.status == "mismatch" }
            let positives = scored.filter(\.shouldTrigger)
            let negatives = scored.filter { !$0.shouldTrigger }
            let hits = positives.filter { $0.observed.contains(skill) }
            let falseHits = negatives.count { $0.observed.contains(skill) }
            return SkillSummary(
                skill: skill, hits: hits.count, positives: positives.count, falseHits: falseHits,
                negatives: negatives.count, overlaps: hits.count { !$0.extras.isEmpty },
                excluded: rows.count - scored.count,
                selectionRate: positives.isEmpty ? nil : Double(hits.count) / Double(positives.count),
                falsePositiveRate: negatives.isEmpty ? nil : Double(falseHits) / Double(negatives.count)
            )
        }.sorted { $0.skill < $1.skill }
    }

    private static func usageLimit(_ response: CommandResult) -> String? {
        let output = (response.stderr + "\n" + response.stdout).lowercased()
        let markers = ["weekly limit", "daily limit", "session limit", "usage limit", "rate limit",
                       "rate_limit_error", "rate_limit_exceeded", "too many requests", "quota exceeded"]
        return markers.contains(where: output.contains) ? "Provider usage limit reached." : nil
    }

    private static func invoke(_ agent: String, prompt: String, fixture: SkillFixture?, repo: Repository,
                               environment: Environment) throws -> CommandResult {
        let directory = repo.root.appendingPathComponent("tmp/laiaskills-verify/\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Git(directory).run("init", "--quiet")
        try fixture?.write(to: directory)
        let question = prompt + "\n\nInspect relevant files in this project as needed. Answer briefly in chat only. Do not edit files or execute project code."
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
