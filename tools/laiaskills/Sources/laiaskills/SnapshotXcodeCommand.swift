import ArgumentParser
import Foundation
import LaiaSkillsKit

struct SnapshotXcodeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "snapshot-xcode",
        abstract: "Commit the selected Xcode's agent skills to the private mirror.",
        discussion: """
        One commit per Xcode build, inside \(XcodeSnapshotter.mirror). Uses the Xcode that `xcode-select -p` \
        reports; set DEVELOPER_DIR for another one. Nothing is ever pushed.
        """
    )

    @OptionGroup var options: GlobalOptions

    @Flag(help: "The selected Xcode is a final release: tag the snapshot vX.Y.Z.")
    var release = false

    @Option(help: "Name of the pre-release in the commit subject. Defaults to beta or RC, from Xcode's license.")
    var label: String?

    func run() throws {
        let snapshotter = try XcodeSnapshotter(repo: options.repository().root, release: release, label: label)
        let ui = NooraUI()
        if !options.json { ui.line("Exporting skills from \(snapshotter.name)...") }
        let result = try snapshotter.run()
        if options.json { return try printJSON(result) }

        if let commit = result.commit {
            ui.success("Committed \(commit) in the mirror: \(result.subject), \(result.skills) skills.")
        } else {
            ui.success("No changes: the mirror already holds the skills of \(snapshotter.name).")
        }
        if let tag = result.tag { ui.line("Tagged \(tag)") }
        guard result.commit != nil || result.tag != nil else { return }
        ui.line("Nothing was pushed. To publish the mirror:")
        ui.line("  git -C \(XcodeSnapshotter.mirror) push origin main" + (result.tag.map { " \($0)" } ?? ""))
        ui.line("Then move the pin with `laiaskills upgrade` and commit.")
    }
}
