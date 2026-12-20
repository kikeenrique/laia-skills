import ArgumentParser
import Foundation
import LaiaSkillsKit

struct ListCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "list",
        abstract: "List skills in skills.json with their version and install state.",
        discussion: "The status column uses what was fetched last time; run `laiaskills check` to fetch."
    )

    @OptionGroup var options: GlobalOptions

    @Argument(help: "Only show skills whose name, installAs, or source contains this text.")
    var filter: String?

    @Flag(help: "Also show skills in the hub that skills.json does not manage.")
    var all = false

    struct Row: Codable {
        let name: String
        let installAs: String?
        let source: String
        let version: String
        let hub: String
        let mirrors: [String: String]
        let status: String
        let problem: String?
    }

    func run() throws {
        let context = try Context(options)
        let pinned = Dictionary(
            uniqueKeysWithValues: UpstreamChecker.statuses(
                of: context.submodules.filter { path in context.skills.contains { $0.submodulePath == path.path } },
                repo: context.repo.root,
                fetch: false
            ).map { ($0.path, $0) }
        )

        let installer = Installer(repo: context.repo, environment: context.environment)
        var rows = context.skills.map { skill -> Row in
            let status = skill.submodulePath.flatMap { pinned[$0] }
            let version = status?.pinnedLabel ?? skill.plugin.flatMap { context.pluginVersion($0) } ?? "—"
            let patches = Patches.list(for: skill.name, repo: context.repo.root).count
            return Row(
                name: skill.name,
                installAs: skill.entry.installAs,
                source: skill.entry.source,
                version: version + (patches == 0 ? "" : " + \(patches) patch\(patches == 1 ? "" : "es")"),
                hub: installer.status(of: skill).label,
                mirrors: mirrorStates(skill.name, context, entry: skill.entry),
                status: skill.problem != nil ? "error" : status.map(statusLabel) ?? "—",
                problem: skill.problem
            )
        }

        if all {
            let managed = Set(context.repo.manifest.skills.keys.flatMap {
                [context.repo.manifest.installedName(for: $0), installer.installedName(for: $0)]
            })
            for name in context.inspector.entries(in: context.inspector.hub) where !managed.contains(name) {
                rows.append(Row(name: name, installAs: nil, source: "(not managed)", version: "—",
                                hub: context.inspector.hubState(physicalName: name).rawValue,
                                mirrors: mirrorStates(name, context), status: "—", problem: nil))
            }
        }

        if let filter = filter?.lowercased() {
            rows = rows.filter { $0.name.lowercased().contains(filter)
                || $0.installAs?.lowercased().contains(filter) == true
                || $0.source.lowercased().contains(filter) }
        }

        if options.json { return try printJSON(rows) }

        let mirrorNames = context.inspector.mirrors.map(\.name)
        let ui = NooraUI()
        ui.table(
            headers: ["Skill", "Source", "Version", "Installed"] + mirrorNames + ["Upstream"],
            rows: rows.map { row in
                [row.name + (row.installAs.map { " → \($0)" } ?? ""), row.source, row.version, row.hub] + mirrorNames.map { row.mirrors[$0] ?? "—" } + [row.status]
            }
        )
        ui.warning(rows.compactMap { row in row.problem.map { "\(row.name): \($0)" } })
    }

    private func mirrorStates(_ name: String, _ context: Context, entry: SkillEntry? = nil) -> [String: String] {
        Dictionary(uniqueKeysWithValues: context.inspector.mirrors.map {
            ($0.name, mirrorLabel(name, mirror: $0, entry: entry, context))
        })
    }
}
