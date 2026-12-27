import ArgumentParser
import Foundation
import LaiaSkillsKit

struct AddCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "add",
        abstract: "Add skills from a third-party repo: submodule, skills.json entries, and install.",
        discussion: """
        SOURCE is owner/repo (GitHub), owner/repo@skill, or a git URL (e.g. Codeberg). The submodule goes \
        to third-party/<owner>__<repo>, pinned to its newest release tag when it has one. Everything is \
        staged; commit with `laiaskills commit`. Asks before replacing another tool's copy or an edited copy.
        """
    )

    @OptionGroup var options: GlobalOptions

    @Argument(help: "owner/repo, owner/repo@skill, or a git URL.")
    var source: String

    @Option(name: .customLong("skill"), help: "Skill to add (repeatable). Without it, choose interactively.")
    var skills: [String] = []

    @Option(help: "Folder of the skill inside the repo, when it has several copies (needs exactly one skill).")
    var path: String?

    @Flag(help: "Download only the pinned snapshot (for large repos).")
    var shallow = false

    @Flag(name: .customLong("no-install"), help: "Only update skills.json; don't install.")
    var noInstall = false

    @Flag(help: "Don't ask before replacing copies.")
    var yes = false

    func run() throws {
        let typed = try SourceSpec(source)
        let repo = try options.repository()
        let spec = typed.matching(try Submodules.load(repo: repo.root))
        let ui = NooraUI()

        let requested = skills + (spec.skill.map { [$0] } ?? [])
        if let conflicting = requested.first(where: { name in
            repo.manifest.skills.contains { key, entry in key != name.lowercased() && entry.installAs == name.lowercased() }
        }) {
            throw CommandError("`\(conflicting)` is reserved as another skill’s installAs in skills.json")
        }

        if path != nil, requested.count != 1 { throw ValidationError("--path needs exactly one skill (--skill or owner/repo@skill).") }

        // Ask before touching the repo when the names are known, so that a no leaves it as it was.
        let installer = Installer(repo: repo, environment: .current)
        var replaced = noInstall ? [] : installer.replacedCopies(adding: requested.map { $0.lowercased() }, from: spec.submodulePath)
        try approveReplacing(replaced, ui, yes: yes)

        let (names, tag) = try Adder.withSource(spec, repo: repo.root, shallow: shallow, warn: { ui.warning([$0]) }) { tag in
            let available = Adder.skills(in: spec.submodulePath, repo: repo.root)
            guard !available.isEmpty else { throw EditError.noSkills(spec.submodulePath) }

            let chosen: [(name: String, path: String)]
            if let path, let name = requested.first {
                guard let match = Adder.find(name, at: path, in: available) else {
                    let copies = available.filter { SkillDiscovery.matches($0.name, name) }.map(\.path)
                    throw CommandError("No skill `\(name)` at `\(path)`. Copies: \(copies.isEmpty ? "none" : copies.joined(separator: ", "))")
                }
                chosen = [match]
            } else if !requested.isEmpty {
                chosen = try requested.map { name in
                    guard let match = Adder.find(name, in: available) else {
                        throw EditError.unknownSkillInSource(name, spec.submodulePath, available.map(\.name))
                    }
                    return match
                }
            } else if ui.isInteractive {
                let labels = available.map { "\($0.name)  (\($0.path))" }
                let picked = ui.choose("Which skills from \(spec.owner)/\(spec.repository)?", options: labels)
                chosen = picked.compactMap { label in labels.firstIndex(of: label).map { available[$0] } }
                guard !chosen.isEmpty else { throw CommandError("No skills chosen.") }
                if !noInstall {
                    replaced = installer.replacedCopies(adding: chosen.map { $0.name.lowercased() }, from: spec.submodulePath)
                    try approveReplacing(replaced, ui, yes: yes)
                }
            } else {
                throw ValidationError("Pass --skill. Available: \(available.map(\.name).joined(separator: ", "))")
            }
            return (try addChosen(chosen, available: available, spec: spec, tag: tag, explicitPath: path,
                                  install: !noInstall, replacing: replaced, options: options, repo: repo), tag)
        }

        if options.json {
            return try printJSON(["source": spec.submodulePath, "tag": tag ?? "", "skills": names.joined(separator: ",")])
        }
        ui.success("Added \(names.joined(separator: ", ")) from \(spec.submodulePath)"
            + (tag.map { " at \($0)" } ?? "") + (noInstall ? "" : " and installed")
            + ". Staged; commit with `laiaskills commit`.")
    }
}

/// Writes the skills.json entries for skills chosen inside `Adder.withSource`, records the
/// pending change, and installs them. Shared by `add` and `browse`, which ask first: `replacing` names the
/// copies they got approval to replace. Returns the lowercased names.
func addChosen(_ chosen: [(name: String, path: String)], available: [(name: String, path: String)],
               spec: SourceSpec, tag: String?, explicitPath: String?, install: Bool, replacing: [String],
               options: GlobalOptions, repo: Repository) throws -> [String] {
    let names = chosen.map { $0.name.lowercased() }
    var entries = Adder.entries(for: chosen, all: available, source: spec.submodulePath)
    // An explicit --path is kept even when the copy is the only one today.
    if let explicitPath, let name = names.first {
        entries[name]?.path = Adder.find(name, at: explicitPath, in: available)?.path
    }
    try SourceEditor.addSkills(entries, repo: repo)
    try PendingChanges.record(PendingChange(kind: .add, skills: names, source: spec.submodulePath, to: tag),
                              repo: repo.root)

    if install {
        let context = try Context(options)
        var installer = Installer(repo: context.repo, environment: context.environment)
        // After Ctrl-C the skills stay added, and `sync` installs the rest.
        try Interruption.shared.handled {
            for skill in try select(names, from: context.skills) {
                try installer.install(skill, allowForeignMigration: replacing.contains(skill.name))
            }
        }
    }
    return names
}

struct SourcesCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "sources",
        abstract: "List pinned sources: version, branch, and how many of their skills are used.",
        discussion: "Uses what was fetched last time; run `laiaskills check` to fetch."
    )

    @OptionGroup var options: GlobalOptions

    struct Row: Codable {
        let path: String
        let kind: String
        let pinned: String
        let branch: String
        let shallow: Bool
        let skillsUsed: Int
        let skillsAvailable: Int
    }

    func run() throws {
        let rows = Self.rows(try Context(options))
        if options.json { return try printJSON(rows) }
        Self.render(rows, ui: NooraUI())
    }

    static func rows(_ context: Context) -> [Row] {
        let statuses = Dictionary(uniqueKeysWithValues: UpstreamChecker.statuses(
            of: context.submodules, repo: context.repo.root, fetch: false
        ).map { ($0.path, $0) })
        return context.submodules.map { submodule -> Row in
            let used = context.repo.manifest.skills.values.filter { $0.source == submodule.path }.count
            let status = statuses[submodule.path]
            let pinned = status?.note == "not checked out" ? "not checked out" : status?.pinnedLabel ?? "—"
            return Row(
                path: submodule.path,
                kind: submodule.isFirstPartyUpstream ? "first-party upstream" : "third-party",
                pinned: pinned,
                branch: submodule.branch ?? "default",
                shallow: submodule.shallow,
                skillsUsed: used,
                skillsAvailable: Adder.skills(in: submodule.path, repo: context.repo.root).count
            )
        }.sorted { ($0.kind, $0.path) < ($1.kind, $1.path) }
    }

    static func render(_ rows: [Row], ui: UI) {
        ui.table(
            headers: ["Source", "Kind", "Pinned", "Branch", "Shallow", "Skills used"],
            rows: rows.map { [$0.path, $0.kind, $0.pinned, $0.branch, $0.shallow ? "yes" : "no",
                              $0.pinned == "not checked out" ? "—" : "\($0.skillsUsed) of \($0.skillsAvailable)"] }
        )
    }
}

struct ShowCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "show",
        abstract: "Show a skill's source, version, install locations, and SKILL.md."
    )

    @OptionGroup var options: GlobalOptions

    @Argument(help: "Canonical skill key from skills.json.")
    var skill: String

    @Flag(help: "Reveal the installed copy (or the source folder) in the file manager.")
    var open = false

    struct Details: Codable {
        let name: String
        let installAs: String?
        let description: String?
        let source: String
        let sourceFolder: String?
        let version: String?
        let status: String
        let hub: String
        let mirrors: [String: String]
        let patches: [String]
    }

    func run() throws {
        let context = try Context(options)
        guard let resolved = try select([skill], from: context.skills).first else { return }
        let installer = Installer(repo: context.repo, environment: context.environment)
        let installedName = installer.installedName(for: skill)
        let hubFolder = installer.hub.appendingPathComponent(installedName)
        let installed = FileManager.default.fileExists(atPath: hubFolder.path)
        let skillFile = (installed ? hubFolder : resolved.folder)?.appendingPathComponent("SKILL.md")
        let text = skillFile.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        let pin = try? Pins.pin(for: resolved, repo: context.repo.root)

        let details = Details(
            name: skill,
            installAs: resolved.entry.installAs,
            description: text.flatMap { SkillDiscovery.frontmatterValue("description", in: $0) },
            source: resolved.entry.source,
            sourceFolder: resolved.folder.map { relativePath(of: $0, to: context.repo.root) },
            version: pin.map { $0.tag ?? String($0.commit.prefix(7)) },
            status: installer.status(of: resolved).label,
            hub: hubFolder.path,
            mirrors: Dictionary(uniqueKeysWithValues: context.inspector.mirrors.map {
                ($0.name, "\($0.url.appendingPathComponent(installedName).path) (\(mirrorLabel(skill, mirror: $0, entry: resolved.entry, context)))")
            }),
            patches: Patches.list(for: skill, repo: context.repo.root).map { $0.name + ($0.reason.map { ": \($0)" } ?? "") }
        )

        if open {
            let folder = installed ? hubFolder : resolved.folder
            if let folder { try reveal(folder) }
        }
        if options.json { return try printJSON(details) }

        let ui = NooraUI()
        let source = details.source + (details.sourceFolder.map { " → \($0)" } ?? "")
        var rows: [[String]] = [
            ["Name", details.name],
            ["Description", details.description ?? "—"],
            ["Source", source],
            ["Version", details.version ?? "—"],
            ["Status", details.status],
            ["Hub", details.hub],
        ]
        if let installAs = details.installAs { rows.insert(["Install as", installAs], at: 1) }
        for mirror in details.mirrors.keys.sorted() {
            rows.append(["Mirror \(mirror)", details.mirrors[mirror] ?? "—"])
        }
        for patch in details.patches {
            rows.append(["Patch", patch])
        }
        ui.table(headers: ["Field", "Value"], rows: rows)
        if let text { ui.line("\n" + text) }
    }

    private func reveal(_ folder: URL) throws {
        #if os(macOS)
        let command = ["open", "-R", folder.path]
        #else
        let command = ["xdg-open", folder.path]
        #endif
        let result = try Shell.run(command)
        if !result.succeeded { throw CommandError("Could not open \(folder.path): \(result.stderr)") }
    }
}
