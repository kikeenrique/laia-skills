import ArgumentParser
import Foundation
import LaiaSkillsKit

struct ValidateCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "validate",
        abstract: "Check the first-party skills, the marketplace, and the laiaskills configs.",
        discussion: "Read-only, and needs no submodules. Exits with status 1 when any error is found; warnings don't fail."
    )

    @OptionGroup var options: GlobalOptions

    @Flag(help: "Fail on agent-specific frontmatter keys instead of warning about them.")
    var strict = false

    func run() throws {
        // Not `options.repository()`: it stops at the first broken config, which is what this reports.
        let root = try options.repo.map { URL(fileURLWithPath: $0) }
            ?? Repository.root(from: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        let report = SkillValidator.run(repo: root, strict: strict)
        if options.json {
            try printJSON(report)
        } else {
            let ui = NooraUI()
            if !report.warnings.isEmpty { ui.warning(report.warnings) }
            if report.isValid {
                ui.success("Validated \(report.skills) skills and \(report.markdownFiles) Markdown files.")
            } else {
                throw CommandError("Validation failed:\n" + report.errors.map { "- \($0)" }.joined(separator: "\n"))
            }
        }
        if !report.isValid { throw ExitCode(1) }
    }
}
