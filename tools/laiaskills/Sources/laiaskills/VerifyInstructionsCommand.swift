import ArgumentParser
import LaiaSkillsKit

struct VerifyInstructionsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "verify-instructions",
        abstract: "Check whether fresh agent sessions recognise the names in the global instructions.",
        discussion: """
        Runs real agent CLIs with their configured providers. Calls may cost money. \
        Recognition checks one rule only. Exits with status 1 unless every selected agent verifies.
        """
    )

    @OptionGroup var options: GlobalOptions

    @Argument(help: "Agents to check (default all): \(InstructionVerification.agents.joined(separator: ", ")).")
    var agents: [String] = []

    func validate() throws {
        for agent in agents where !InstructionVerification.agents.contains(agent) {
            throw ValidationError("Unknown agent `\(agent)`. Expected one of \(InstructionVerification.agents.joined(separator: ", ")).")
        }
        guard Set(agents).count == agents.count else {
            throw ValidationError("Specify each agent only once.")
        }
    }

    func run() throws {
        let results = try InstructionVerification.run(
            repo: options.repository(), environment: .current,
            agents: agents.isEmpty ? InstructionVerification.agents : agents
        )
        if options.json {
            try printJSON(results)
        } else {
            NooraUI().table(headers: ["Agent", "Status", "Detail"], rows: results.map { [$0.agent, $0.status, $0.detail] })
        }
        if results.contains(where: { $0.status != "verified" }) { throw ExitCode(1) }
    }
}
