import ArgumentParser
import Foundation
import LaiaSkillsKit

struct VerifySkillsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "verify-skills",
        abstract: "Check when skills trigger in fresh agent sessions.",
        discussion: """
        Runs each selected prompt in a fresh session with the configured provider. Calls may cost money. \
        Use --dry-run to review prompts before running them. Exits with status 1 if any check fails.
        """
    )

    enum Agent: String, ExpressibleByArgument, CaseIterable {
        case codex, claude
    }

    @OptionGroup var options: GlobalOptions

    @Argument(help: "Skills to check. Defaults to all skills with configured cases.")
    var skills: [String] = []

    @Option(name: .customLong("case"), help: "Run only this case. Repeat the option for several.")
    var caseIDs: [String] = []

    @Option(help: "Agent to run.")
    var agent: Agent = .codex

    @Option(help: "Repeat each selected case in 1 to 20 fresh sessions. Each trial may incur a charge.")
    var trials = 1

    @Flag(help: "Include per-skill counts and rates alongside the results in JSON. Text output always includes these.")
    var summary = false

    @Flag(help: "Show prompts and expected behavior without calling the provider.")
    var dryRun = false

    @Option(help: "Save the agent's raw output of each session in this folder, to check a result by hand.")
    var keepOutput: String?

    func validate() throws {
        guard (1...20).contains(trials) else {
            throw ValidationError("--trials must be between 1 and 20.")
        }
        guard Set(skills).count == skills.count else {
            throw ValidationError("Specify each skill only once.")
        }
    }

    func run() throws {
        let repo = try options.repository()
        let probes = try SkillVerification.cases(repo: repo)
        let configured = Set(probes.map(\.skill))
        for skill in skills where !configured.contains(skill) {
            throw CommandError("No verification cases configured for `\(skill)`.")
        }
        let named = probes.filter { skills.isEmpty || skills.contains($0.skill) }
        for id in caseIDs where !named.contains(where: { $0.id == id }) {
            throw CommandError("No verification case called `\(id)` in this selection.")
        }
        let selected = named.filter { caseIDs.isEmpty || caseIDs.contains($0.id) }
        guard !selected.isEmpty else { throw CommandError("No skill verification cases configured.") }
        if dryRun {
            if options.json {
                if trials == 1 { return try printJSON(selected) }
                return try printJSON((1...trials).flatMap { trial in
                    selected.map { Preview(probe: $0, trial: trial) }
                })
            }
            let ui = NooraUI()
            ui.line("\(selected.count) cases × \(trials) trials = \(selected.count * trials) planned \(agent.rawValue) sessions")
            return ui.table(
                headers: ["Case", "Skill", "Expected", "Fixture", "Prompt"],
                rows: selected.map { [$0.id, $0.skill, $0.shouldTrigger ? "trigger" : "skip", $0.fixture ?? "—", $0.prompt] }
            )
        }

        let results = try SkillVerification.run(
            repo: repo, environment: .current, agent: agent.rawValue, probes: selected, trials: trials,
            keepingOutputIn: keepOutput.map { URL(fileURLWithPath: $0) }
        )
        if options.json && !summary {
            try printJSON(results)
        } else if options.json {
            try printJSON(Report(results: results, summary: SkillVerification.summaries(results)))
        } else {
            render(results)
        }
        if results.contains(where: { $0.status != "verified" }) { throw ExitCode(1) }
    }

    private struct Report: Encodable {
        let results: [SkillProbeResult]
        let summary: [SkillSummary]
    }

    private struct Preview: Encodable {
        let probe: SkillProbe
        let trial: Int

        private enum CodingKeys: CodingKey { case trial }

        func encode(to encoder: Encoder) throws {
            try probe.encode(to: encoder)
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(trial, forKey: .trial)
        }
    }

    private func render(_ results: [SkillProbeResult]) {
        let ui = NooraUI()
        ui.table(
            headers: ["Trial", "Case", "Skill", "Status", "Observed", "Extras", "Detail"],
            rows: results.map { row in
                [String(row.trial), row.id, row.skill, row.status, row.observed.joined(separator: ", "),
                 row.extras.joined(separator: ", "), row.detail]
            }
        )
        func rate(_ hits: Int, _ total: Int, _ fraction: Double?) -> String {
            let percent = fraction.map { String(format: "%.1f%%", $0 * 100) } ?? "n/a"
            return "\(hits)/\(total) (\(percent))"
        }
        ui.line("Selection includes overlaps. Rates exclude unscored trials.")
        ui.table(
            headers: ["Skill", "Selection", "False positives", "Overlaps", "Excluded"],
            rows: SkillVerification.summaries(results).map { row in
                [row.skill, rate(row.hits, row.positives, row.selectionRate),
                 rate(row.falseHits, row.negatives, row.falsePositiveRate), String(row.overlaps), String(row.excluded)]
            }
        )
    }
}
