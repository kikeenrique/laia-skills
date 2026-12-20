import ArgumentParser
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

    @Option(help: "Agent to run.")
    var agent: Agent = .codex

    @Flag(help: "Show prompts and expected behavior without calling the provider.")
    var dryRun = false

    func validate() throws {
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
        let selected = probes.filter { skills.isEmpty || skills.contains($0.skill) }
        guard !selected.isEmpty else { throw CommandError("No skill verification cases configured.") }
        if dryRun {
            if options.json { return try printJSON(selected) }
            return NooraUI().table(
                headers: ["Case", "Skill", "Expected", "Prompt"],
                rows: selected.map { [$0.id, $0.skill, $0.shouldTrigger ? "trigger" : "skip", $0.prompt] }
            )
        }

        let results = try SkillVerification.run(
            repo: repo, environment: .current, agent: agent.rawValue, probes: selected
        )
        if options.json {
            try printJSON(results)
        } else {
            NooraUI().table(
                headers: ["Case", "Skill", "Status", "Observed", "Detail"],
                rows: results.map { [$0.id, $0.skill, $0.status, $0.observed.joined(separator: ", "), $0.detail] }
            )
        }
        if results.contains(where: { $0.status != "verified" }) { throw ExitCode(1) }
    }
}
