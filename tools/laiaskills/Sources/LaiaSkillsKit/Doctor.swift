import Foundation

public struct Finding: Codable, Sendable {
    public enum Severity: String, Codable, Sendable, Comparable {
        case error, warning, info

        private var rank: Int { [.error: 0, .warning: 1, .info: 2][self]! }
        public static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rank < rhs.rank }
    }

    public let severity: Severity
    public let check: String
    public let message: String
}

/// Read-only health checks of the repo config, the agent folders, and other skill tools.
public enum Doctor {
    /// The mirror Claude Code reads. A skill that skips it may also come from a Claude plugin.
    static let claudeMirror = "claude"

    public static func run(
        repo: Repository,
        submodules: [Submodule],
        skills: [ResolvedSkill],
        inspector: InstallInspector,
        environment: Environment
    ) -> [Finding] {
        var findings: [Finding] = []
        func add(_ severity: Finding.Severity, _ check: String, _ message: String) {
            findings.append(Finding(severity: severity, check: check, message: message))
        }

        do {
            for change in try Instructions.plan(repo: repo, environment: environment) {
                let conflict = change.action == "conflict"
                let hint = conflict ? "" : " (run `laiaskills sync --instructions-only`)"
                add(conflict ? .error : .warning, "instructions", "\(change.name): \(change.action) — \(change.detail)\(hint)")
            }
        } catch {
            add(.error, "instructions", "\(error)")
        }

        // Disabled skills stay in skills.json but are installed nowhere, so the install checks skip them.
        let managedNames = Set(repo.manifest.skills.filter { !$0.value.isDisabled }.keys)

        func currentName(_ name: String) -> String {
            if let record = inspector.state?.skills[name] { return record.installedName ?? name }
            return repo.manifest.installedName(for: name)
        }
        let physicalNames = Set(managedNames.flatMap { [currentName($0), repo.manifest.installedName(for: $0)] })
        func canonicalName(_ physical: String) -> String {
            inspector.recordedSkill(for: physical)
                ?? managedNames.first { repo.manifest.installedName(for: $0) == physical }
                ?? physical
        }

        // skills.json entries that don't resolve to exactly one skill, or skip a mirror that doesn't exist.
        for skill in skills {
            if let problem = skill.problem { add(.error, "manifest", "\(skill.name): \(problem)") }
            for mirror in skill.entry.skipMirrors ?? [] where repo.agents.mirrors[mirror] == nil {
                add(.error, "manifest", "\(skill.name): skipMirrors names `\(mirror)`, which is not a mirror in agents.json")
            }
        }
        func skips(_ name: String, _ mirror: String) -> Bool {
            repo.manifest.skills[name]?.skips(mirror: mirror) == true
        }

        // Third-party sources no skill uses.
        let usedSources = Set(repo.manifest.skills.values.map(\.source))
        for submodule in submodules where !submodule.isFirstPartyUpstream && !usedSources.contains(submodule.path) {
            add(.warning, "sources", "\(submodule.path) is a submodule but no skill in skills.json uses it")
        }

        // Hub entries for managed skills that another tool put there.
        for name in managedNames.sorted() {
            let current = currentName(name)
            let desired = repo.manifest.installedName(for: name)
            if current != desired {
                add(.warning, "hub", "\(name): installed as `\(current)`, needs migration to `\(desired)`; run `laiaskills sync`")
                if inspector.hubState(physicalName: desired) != .missing {
                    add(.warning, "hub", "\(name): destination `\(desired)` already exists")
                }
            }
            if current == desired, desired != name, inspector.hubState(physicalName: name) != .missing {
                add(.warning, "hub", "\(name): original folder `\(name)` still exists; configured local name is `\(desired)`")
            }
            if current == desired, let record = inspector.state?.skills[name],
               (record.renderedAliases ?? [:]) != repo.manifest.aliases {
                add(.warning, "hub", "\(name): installed skill references need updating; run `laiaskills sync`")
            }
            switch inspector.hubState(physicalName: current) {
            case .foreign:
                add(.info, "hub", "\(name): installed by another tool; `laiaskills sync` will replace it")
            case .foreignLink:
                add(.warning, "hub", "\(name): the hub entry is a symlink; laiaskills installs real copies")
            case .brokenLink:
                add(.warning, "hub", "\(name): broken symlink in \(inspector.hub.path)")
            case .missing, .managed:
                break
            }
        }

        // Recorded installs whose folder is gone.
        for name in (inspector.state?.skills.keys.sorted() ?? []) where inspector.hubState(physicalName: currentName(name)) == .missing {
            add(.error, "state", "\(name): recorded as installed but missing from \(inspector.hub.path)")
        }

        // Mirrors: broken links anywhere, managed skills that bypass the hub, links the skill opts out of,
        // and installed skills with no link.
        for mirror in inspector.mirrors {
            for name in inspector.entries(in: mirror.url) {
                if managedNames.contains(name), currentName(name) != name,
                   repo.manifest.installedName(for: name) != name, !skips(name, mirror.name) {
                    add(.warning, "mirror", "\(mirror.name): original entry `\(name)` still exists; configured local name is `\(repo.manifest.installedName(for: name))`")
                }
                switch inspector.mirrorState(physicalName: name, in: mirror.url) {
                case .broken:
                    add(.warning, "mirror", "\(mirror.name): broken symlink `\(name)`")
                case .bypass where physicalNames.contains(name) && !skips(canonicalName(name), mirror.name):
                    add(.warning, "mirror", "\(mirror.name): `\(name)` does not link to the hub copy")
                case .linked where skips(canonicalName(name), mirror.name):
                    add(.warning, "mirror", "\(mirror.name): `\(name)` links to the hub copy but skips this mirror; `laiaskills sync` removes the link")
                default:
                    break
                }
            }
            for name in managedNames.sorted() where inspector.hubState(physicalName: currentName(name)) == .managed && !skips(name, mirror.name)
                && inspector.mirrorState(physicalName: currentName(name), in: mirror.url) == .missing {
                add(.warning, "mirror", "\(mirror.name): `\(currentName(name))` has no link to the hub copy; `laiaskills sync` adds it")
            }
        }

        findings += patchFindings(repo: repo, skills: skills, scratch: inspector.hub)
        findings += skillsCLIFindings(managedNames: physicalNames, inspector: inspector, environment: environment)
        let claudeNames = Set(managedNames.filter { !skips($0, claudeMirror) }.flatMap {
            [$0, currentName($0), repo.manifest.installedName(for: $0)]
        })
        findings += claudePluginFindings(managedNames: claudeNames, environment: environment)
        findings += ClaudePlugins.findings(declared: repo.manifest.claudePlugins, environment: environment)
        return findings.sorted { ($0.severity, $0.check, $0.message) < ($1.severity, $1.check, $1.message) }
    }

    /// Patches for skills that aren't managed or are first-party, and patches that don't apply to the pin.
    static func patchFindings(repo: Repository, skills: [ResolvedSkill], scratch: URL) -> [Finding] {
        var findings: [Finding] = []
        for name in Patches.patchedSkills(repo: repo.root) {
            guard let skill = skills.first(where: { $0.name == name }) else {
                findings.append(Finding(severity: .warning, check: "patches",
                                        message: "\(Patches.path(for: name)): `\(name)` is not in skills.json; delete the patches"))
                continue
            }
            if skill.entry.source == SkillEntry.firstParty {
                findings.append(Finding(severity: .warning, check: "patches",
                                        message: "\(name): first-party skills are edited directly; fold \(Patches.path(for: name)) into the skill"))
                continue
            }
            guard skill.problem == nil, FileManager.default.fileExists(atPath: scratch.path),
                  let pin = try? Pins.pin(for: skill, repo: repo.root),
                  let fits = try? Patches.fit(Patches.list(for: name, repo: repo.root), gitDirectory: pin.gitDirectory,
                                              commit: pin.commit, path: pin.path, scratch: scratch) else { continue }
            for (patch, fit) in fits {
                switch fit {
                case .applies: break
                case .alreadyApplied:
                    findings.append(Finding(severity: .warning, check: "patches",
                                            message: "\(name): \(patch.name) is already in the pinned version; delete it"))
                case let .conflicts(detail):
                    findings.append(Finding(severity: .error, check: "patches",
                                            message: "\(name): \(patch.name) does not apply to the pin: \(detail)"))
                }
            }
        }
        return findings
    }

    /// `npx skills` lock entries that point at nothing, or that laiaskills now manages.
    static func skillsCLIFindings(managedNames: Set<String>, inspector: InstallInspector, environment: Environment) -> [Finding] {
        guard let skills = readJSON(environment.skillsCLILock)?["skills"] as? [String: Any] else { return [] }
        var findings: [Finding] = []
        for name in skills.keys.sorted() {
            if inspector.hubState(physicalName: name) == .missing {
                findings.append(Finding(severity: .warning, check: "skills-cli",
                                        message: "\(name): listed in .skill-lock.json but not installed; `laiaskills import --prune` removes the entry"))
            } else if managedNames.contains(name) {
                findings.append(Finding(severity: .info, check: "skills-cli",
                                        message: "\(name): also tracked by .skill-lock.json; `laiaskills import --prune` removes the entry once laiaskills installed it"))
            }
        }
        return findings
    }

    /// Claude Code plugins that ship a skill laiaskills also installs: Claude would load it twice.
    static func claudePluginFindings(managedNames: Set<String>, environment: Environment) -> [Finding] {
        guard let plugins = readJSON(environment.claudePlugins)?["plugins"] as? [String: Any] else { return [] }
        let marketplaces = readJSON(environment.claudeMarketplaces) ?? [:]
        var findings: [Finding] = []
        for (plugin, value) in plugins.sorted(by: { $0.key < $1.key }) {
            let installs = value as? [[String: Any]] ?? []
            for install in installs {
                guard let path = install["installPath"] as? String else { continue }
                let names = claudePluginSkillNames(plugin: plugin, installPath: URL(fileURLWithPath: path),
                                                   marketplaces: marketplaces)
                let duplicates = Set(names.map { $0.lowercased() }).intersection(managedNames).sorted()
                guard !duplicates.isEmpty else { continue }
                findings.append(Finding(
                    severity: .warning, check: "claude-plugins",
                    message: "plugin \(plugin) also provides \(duplicates.joined(separator: ", ")); uninstall it once laiaskills installs them, or Claude loads them twice"
                ))
            }
        }
        return findings
    }

    /// Skills a Claude Code plugin activates, looked up in the order Claude Code uses: the marketplace
    /// entry's `skills` list, then the plugin's own `plugin.json`, then the default `skills/` folder.
    /// Paths in those lists are relative to the plugin root, which is `installPath`.
    static func claudePluginSkillNames(plugin: String, installPath: URL, marketplaces: [String: Any]) -> [String] {
        let parts = plugin.split(separator: "@", maxSplits: 1).map(String.init)
        if parts.count == 2,
           let location = (marketplaces[parts[1]] as? [String: Any])?["installLocation"] as? String,
           let entries = readJSON(URL(fileURLWithPath: location).appendingPathComponent(".claude-plugin/marketplace.json"))?["plugins"] as? [[String: Any]],
           let paths = entries.first(where: { $0["name"] as? String == parts[0] })?["skills"] as? [String] {
            return skillNames(at: paths, root: installPath)
        }
        if let paths = readJSON(installPath.appendingPathComponent(".claude-plugin/plugin.json"))?["skills"] as? [String] {
            return skillNames(at: paths, root: installPath)
        }
        return SkillDiscovery.allSkills(under: installPath.appendingPathComponent("skills")).map(\.name)
    }

    private static func skillNames(at paths: [String], root: URL) -> [String] {
        paths.compactMap { path in
            SkillDiscovery.frontmatterName(of: root.appendingPathComponent(path).appendingPathComponent("SKILL.md"))
        }
    }

    private static func readJSON(_ url: URL) -> [String: Any]? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
