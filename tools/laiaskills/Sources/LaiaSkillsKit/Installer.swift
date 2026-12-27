import Foundation

/// Where an installed copy stands relative to its pin.
public enum InstallStatus: Sendable, Equatable {
    case notInstalled
    /// In the hub, but not installed by laiaskills.
    case foreign
    case upToDate
    /// The copy differs from the pin (the pin moved, or the skill moved inside its source).
    case notSynced
    /// The installed files were edited in place.
    case modified([String])
    /// Installed from uncommitted first-party edits.
    case workingTree
    /// Disabled in skills.json and not installed by laiaskills.
    case disabled
    case error(String)

    public var label: String {
        switch self {
        case .notInstalled: return "not installed"
        case .disabled: return "disabled"
        case .foreign: return "installed by another tool"
        case .upToDate: return "up to date"
        case .notSynced: return "not synced"
        case .modified: return "modified"
        case .workingTree: return "working tree"
        case let .error(message): return "error: \(message)"
        }
    }
}

/// One step of a sync.
public enum SyncAction: Sendable, Equatable {
    case install
    case replaceForeign
    case reinstall
    /// The copy is up to date but a mirror link is missing, or present where the skill skips that mirror.
    case relink
    case keep
    case skipModified([String])
    case remove
    case failed(String)
}

public struct SyncStep: Sendable {
    public let name: String
    public let action: SyncAction
}

/// Copies skills into the hub, links mirrors, keeps backups, and records state.
public struct Installer {
    public let repo: Repository
    public let environment: Environment
    public let hub: URL
    public let mirrors: [(name: String, url: URL)]
    public private(set) var state: InstallState
    /// Previous copies, newest kept per skill: `~/.agents/.laiaskills/backups/<name>-<timestamp>`.
    public var backups: URL { environment.backups }
    static let backupsKept = 3

    public init(repo: Repository, environment: Environment) {
        self.repo = repo
        self.environment = environment
        hub = repo.agents.hub.url(home: environment.home)
        mirrors = repo.agents.mirrors.keys.sorted().map { ($0, repo.agents.mirrors[$0]!.url(home: environment.home)) }
        state = InstallState.load(environment) ?? InstallState()
    }

    // MARK: Status

    /// Physical name of the recorded copy, or the desired name if no copy has been installed.
    public func installedName(for canonical: String) -> String {
        guard let record = state.skills[canonical] else { return repo.manifest.installedName(for: canonical) }
        return record.installedName ?? canonical
    }

    public func installedFolder(for canonical: String) -> URL {
        hub.appendingPathComponent(installedName(for: canonical))
    }

    private func otherOwner(of physicalName: String, than canonical: String) -> String? {
        state.skills.keys.sorted().first {
            $0 != canonical && installedName(for: $0) == physicalName
        }
    }

    private func ownershipProblem(for canonical: String, physicalName: String) -> String? {
        otherOwner(of: physicalName, than: canonical).map {
            "folder \(physicalName) is recorded for \($0); remove or migrate that skill first"
        }
    }

    private func hasForeignTarget(_ skill: ResolvedSkill) -> Bool {
        let desired = repo.manifest.installedName(for: skill.name)
        let target = hub.appendingPathComponent(desired)
        guard state.skills[skill.name] == nil || installedName(for: skill.name) != desired else { return false }
        if entryExists(target) { return true }
        guard needsAliasConsent(skill) else { return false }
        return mirrors.contains { mirror in
            guard !skill.entry.skips(mirror: mirror.name) else { return false }
            let link = mirror.url.appendingPathComponent(desired)
            let destination = relativeLink(from: mirror.url, to: target)
            return entryExists(link) && (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) != destination
        }
    }

    private func needsAliasConsent(_ skill: ResolvedSkill) -> Bool {
        let desired = repo.manifest.installedName(for: skill.name)
        if state.skills[skill.name] == nil { return desired != skill.name }
        return installedName(for: skill.name) != desired
    }

    public func status(of skill: ResolvedSkill) -> InstallStatus {
        let folder = installedFolder(for: skill.name)
        let desired = repo.manifest.installedName(for: skill.name)
        // A disabled skill reports its real status only while laiaskills' copy is still there to remove.
        if skill.entry.isDisabled, state.skills[skill.name] == nil { return .disabled }
        if let problem = ownershipProblem(for: skill.name, physicalName: installedName(for: skill.name)) {
            return .error(problem)
        }
        guard let record = state.skills[skill.name] else {
            return hasForeignTarget(skill) ? .foreign : .notInstalled
        }
        if entryExists(folder), let changed = editedFiles(folder: folder, record: record), !changed.isEmpty {
            return .modified(changed)
        }
        if let problem = ownershipProblem(for: skill.name, physicalName: desired) { return .error(problem) }
        if hasForeignTarget(skill) { return .foreign }
        guard FileManager.default.fileExists(atPath: folder.path) else { return .notInstalled }
        if installedName(for: skill.name) != desired || (record.renderedAliases ?? [:]) != repo.manifest.aliases {
            return .notSynced
        }
        if record.workingTree == true { return .workingTree }
        guard skill.problem == nil else { return .error(skill.problem!) }
        // Installed before plugin manifests and nested skills were left out of copies.
        if let files = record.files, Exporter.installablePaths(Array(files.keys)).count != files.count { return .notSynced }
        // A patch was added, edited, or removed since the install.
        let patches = (try? Patches.fingerprint(Patches.list(for: skill.name, repo: repo.root))) ?? [:]
        if patches != (record.patches ?? [:]) { return .notSynced }
        do {
            let pin = try Pins.pin(for: skill, repo: repo.root)
            return pin.tree == record.tree && record.source == skill.entry.source ? .upToDate : .notSynced
        } catch {
            return .error("\(error)")
        }
    }

    /// Files whose content no longer matches the recorded fingerprint; nil if it can't be computed.
    func editedFiles(folder: URL, record: InstallState.Record) -> [String]? {
        guard let recorded = record.files, let current = try? Exporter.fingerprint(folder) else { return nil }
        return Set(recorded.keys).union(current.keys).filter { recorded[$0] != current[$0] }.sorted()
    }

    /// The skills whose current copy installing would replace although another tool put it there or someone
    /// edited it: ask before installing these.
    public func replacedCopies(_ skills: [ResolvedSkill]) -> [String] {
        skills.filter {
            switch status(of: $0) {
            case .foreign, .modified: return true
            default: return false
            }
        }.map(\.name)
    }

    /// Same, for names about to be added from `source`. Names already in skills.json are left out: they
    /// can't be added.
    public func replacedCopies(adding names: [String], from source: String) -> [String] {
        replacedCopies(names.filter { repo.manifest.skills[$0] == nil }.map {
            ResolvedSkill(name: $0, entry: SkillEntry(source: source), folder: nil, problem: nil, submodulePath: nil, plugin: nil)
        })
    }

    // MARK: Plan

    /// What `sync` would do: every enabled skill in skills.json, plus removal of recorded skills that are
    /// disabled or no longer listed. Disabled skills laiaskills never installed get no step.
    public func plan(_ skills: [ResolvedSkill], force: Bool) -> [SyncStep] {
        var steps = skills.compactMap { skill -> SyncStep? in
            if skill.entry.isDisabled {
                return state.skills[skill.name] == nil ? nil : SyncStep(name: skill.name, action: .remove)
            }
            let action: SyncAction
            switch status(of: skill) {
            case .disabled: return nil
            case .notInstalled: action = .install
            case .foreign: action = .replaceForeign
            case .notSynced, .workingTree: action = .reinstall
            case let .modified(files) where !force: action = .skipModified(files)
            case .modified: action = hasForeignTarget(skill) ? .replaceForeign : .reinstall
            case .upToDate: action = mirrorsLinked(skill) ? .keep : .relink
            case let .error(message): action = .failed(message)
            }
            return SyncStep(name: skill.name, action: action)
        }
        let listed = Set(skills.map(\.name))
        for name in state.skills.keys.sorted() where !listed.contains(name) {
            steps.append(SyncStep(name: name, action: .remove))
        }
        return steps
    }

    // MARK: Install / remove

    /// Exports the skill at its pin (or copies its working tree) into the hub, atomically, and links mirrors.
    @discardableResult
    public mutating func install(_ skill: ResolvedSkill, workingTree: Bool = false,
                                 allowForeignMigration: Bool = false) throws -> InstallState.Record {
        if skill.entry.isDisabled {
            throw PinError.unresolved(skill.name, "disabled in skills.json; remove `\"disabled\": true` to install it")
        }
        let previousName = installedName(for: skill.name)
        let desired = repo.manifest.installedName(for: skill.name)
        let oldRecord = state.skills[skill.name]
        let aliasMigration = needsAliasConsent(skill)
        for physicalName in Set([previousName, desired]) {
            if let problem = ownershipProblem(for: skill.name, physicalName: physicalName) {
                throw PinError.unresolved(skill.name, problem)
            }
        }
        if aliasMigration && hasForeignTarget(skill) && !allowForeignMigration {
            throw PinError.unresolved(skill.name, "migration target \(desired) already exists; use sync or install to approve replacement")
        }
        try FileManager.default.createDirectory(at: hub, withIntermediateDirectories: true)
        let staging = hub.appendingPathComponent(".laiaskills-staging-\(skill.name)-\(UUID().uuidString.prefix(8))")
        let cleanup = ExitCleanup.atExit.register { try? FileManager.default.removeItem(at: staging) }
        defer { cleanup.finish() }

        var record: InstallState.Record
        if workingTree {
            guard skill.entry.source == SkillEntry.firstParty, let folder = skill.folder else {
                throw PinError.unresolved(skill.name, "--working-tree only applies to first-party skills")
            }
            try Exporter.copyWorkingTree(from: folder, to: staging)
            record = InstallState.Record(source: skill.entry.source, path: relativePath(of: folder, to: repo.root),
                                         commit: nil, tag: nil, tree: nil, files: try Exporter.fingerprint(staging),
                                         installedAt: Self.timestamp(), workingTree: true)
        } else {
            let pin = try Pins.pin(for: skill, repo: repo.root)
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            var files = try Exporter.export(pin, to: staging)
            let patches = Patches.list(for: skill.name, repo: repo.root)
            if !patches.isEmpty {
                try Patches.apply(patches, to: staging)
                files = try Exporter.fingerprint(staging)
            }
            var installed = InstallState.Record(source: skill.entry.source, path: pin.path, commit: pin.commit, tag: pin.tag,
                                                tree: pin.tree, files: files, installedAt: Self.timestamp(), workingTree: false)
            installed.patches = patches.isEmpty ? nil : try Patches.fingerprint(patches)
            record = installed
        }

        let aliases = repo.manifest.aliases
        if !aliases.isEmpty {
            try SkillNaming.render(staging, aliases: aliases)
            record.files = try Exporter.fingerprint(staging)
        }
        record.installedName = desired == skill.name ? nil : desired
        record.renderedAliases = aliases.isEmpty ? nil : aliases

        let target = hub.appendingPathComponent(desired)
        let previous = hub.appendingPathComponent(previousName)
        let migrating = oldRecord != nil && previousName != desired
        var moved: [(original: URL, backup: URL)] = []
        var removedLinks: [(url: URL, destination: String)] = []
        var targetInstalled = false
        do {
            if entryExists(target) {
                moved.append((target, try backUp(target, name: skill.name, prune: false)))
            }
            try FileManager.default.moveItem(at: staging, to: target)
            targetInstalled = true
            if migrating {
                if entryExists(previous) {
                    moved.append((previous, try backUp(previous, name: skill.name, prune: false)))
                }
                for mirror in mirrors {
                    let link = mirror.url.appendingPathComponent(previousName)
                    let destination = relativeLink(from: mirror.url, to: previous)
                    if (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == destination {
                        try FileManager.default.removeItem(at: link)
                        removedLinks.append((link, destination))
                    }
                }
            }
            state.skills[skill.name] = record
            try state.save(environment)
        } catch {
            state.skills[skill.name] = oldRecord
            if targetInstalled { try? FileManager.default.removeItem(at: target) }
            for item in moved.reversed() {
                try? FileManager.default.moveItem(at: item.backup, to: item.original)
            }
            for link in removedLinks {
                try? FileManager.default.createSymbolicLink(atPath: link.url.path, withDestinationPath: link.destination)
            }
            throw error
        }
        pruneBackups(skill.name)
        try linkMirrors(skill)
        return record
    }

    /// Moves the hub copy to backups, removes the mirror links to it, and forgets the skill. Links to
    /// anything else (e.g. in a mirror the skill skips) stay.
    public mutating func uninstall(_ name: String) throws {
        guard state.skills[name] != nil else { return }
        let physicalName = installedName(for: name)
        if let problem = ownershipProblem(for: name, physicalName: physicalName) { throw PinError.unresolved(name, problem) }
        let target = hub.appendingPathComponent(physicalName)
        if entryExists(target) { try backUp(target, name: name) }
        for mirror in mirrors {
            let link = mirror.url.appendingPathComponent(physicalName)
            let ours = relativeLink(from: mirror.url, to: target)
            if isSymlink(link), (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == ours {
                try FileManager.default.removeItem(at: link)
            }
        }
        state.skills[name] = nil
        try state.save(environment)
    }

    /// Makes `<mirror>/<name>` a relative symlink to the hub copy. Anything else there (a real folder, or
    /// a link leading elsewhere or nowhere) is backed up first; for a link, that is the link itself.
    /// In mirrors the skill skips, removes a link to the hub copy and leaves anything else alone.
    public func linkMirrors(_ skill: ResolvedSkill) throws {
        let name = installedName(for: skill.name)
        if let problem = ownershipProblem(for: skill.name, physicalName: name) { throw PinError.unresolved(skill.name, problem) }
        let target = hub.appendingPathComponent(name)
        for mirror in mirrors {
            let link = mirror.url.appendingPathComponent(name)
            let destination = relativeLink(from: mirror.url, to: target)
            if skill.entry.skips(mirror: mirror.name) {
                if linksToHub(link, name: name) { try FileManager.default.removeItem(at: link) }
                continue
            }
            try FileManager.default.createDirectory(at: mirror.url, withIntermediateDirectories: true)
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == destination { continue }
            if linksToHub(link, name: name) {
                try FileManager.default.removeItem(at: link)
            } else if entryExists(link) {
                try backUp(link, name: "\(mirror.name)-\(name)")
            }
            try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: destination)
        }
    }

    /// Whether every mirror has exactly the link `linkMirrors` would leave: the hub link in mirrors the
    /// skill uses, none in the mirrors it skips.
    public func mirrorsLinked(_ skill: ResolvedSkill) -> Bool {
        let name = installedName(for: skill.name)
        return mirrors.allSatisfy { mirror in
            let link = mirror.url.appendingPathComponent(name)
            if skill.entry.skips(mirror: mirror.name) { return !linksToHub(link, name: name) }
            let destination = relativeLink(from: mirror.url, to: hub.appendingPathComponent(name))
            return (try? FileManager.default.destinationOfSymbolicLink(atPath: link.path)) == destination
        }
    }

    func linksToHub(_ link: URL, name: String) -> Bool {
        isSymlink(link) && FileManager.default.fileExists(atPath: link.path)
            && link.resolvingSymlinksInPath().path == hub.appendingPathComponent(name).resolvingSymlinksInPath().path
    }

    // MARK: Backups

    @discardableResult
    func backUp(_ item: URL, name: String, prune: Bool = true) throws -> URL {
        try FileManager.default.createDirectory(at: backups, withIntermediateDirectories: true)
        var destination = backups.appendingPathComponent("\(name)-\(Self.timestamp(compact: true))")
        var counter = 1
        while entryExists(destination) {
            counter += 1
            destination = backups.appendingPathComponent("\(name)-\(Self.timestamp(compact: true))-\(counter)")
        }
        try FileManager.default.moveItem(at: item, to: destination)
        if prune { pruneBackups(name) }
        return destination
    }

    /// Keeps the newest few backups per skill.
    func pruneBackups(_ name: String) {
        let all = ((try? FileManager.default.contentsOfDirectory(atPath: backups.path)) ?? [])
            .filter { $0.hasPrefix(name + "-") && $0.dropFirst(name.count + 1).first?.isNumber == true }
            .sorted(by: >)
        for old in all.dropFirst(Self.backupsKept) {
            try? FileManager.default.removeItem(at: backups.appendingPathComponent(old))
        }
    }

    // MARK: Helpers

    /// Today's date in UTC, e.g. `2026-10-04`.
    public static func timestampDay() -> Substring {
        timestamp().prefix(10)
    }

    static func timestamp(compact: Bool = false) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = compact ? "yyyyMMdd-HHmmss" : "yyyy-MM-dd'T'HH:mm:ss'Z'"
        return formatter.string(from: Date())
    }

    func entryExists(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path)) != nil
    }

    func isSymlink(_ url: URL) -> Bool {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.type] as? FileAttributeType == .typeSymbolicLink
    }
}

/// Relative path from folder `from` to `to`, e.g. `~/.claude/skills` → `~/.agents/skills/x` = `../../.agents/skills/x`.
public func relativeLink(from folder: URL, to target: URL) -> String {
    let base = folder.standardizedFileURL.pathComponents
    let destination = target.standardizedFileURL.pathComponents
    var common = 0
    while common < min(base.count, destination.count), base[common] == destination[common] { common += 1 }
    return (Array(repeating: "..", count: base.count - common) + destination[common...]).joined(separator: "/")
}
