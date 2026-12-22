import Foundation

/// Changes to skills.json and third-party submodules, all staged and never committed here.
public enum SourceEditor {
    /// Removes a skill from skills.json (staged). Drops its third-party submodule when nothing else uses it,
    /// unless `keepSource`. Returns the dropped submodule path, if any. Stops before changing anything when
    /// the source has work that is on no remote.
    @discardableResult
    public static func removeSkill(_ name: String, repo: Repository, keepSource: Bool) throws -> String? {
        var manifest = repo.manifest
        guard let entry = manifest.skills.removeValue(forKey: name) else {
            throw EditError.unknownSkill(name)
        }
        let stillUsed = manifest.skills.values.contains { $0.source == entry.source }
        let drops = !keepSource && !stillUsed && entry.source.hasPrefix("third-party/")
        let gitFolder = drops ? try disposableGitFolder(of: entry.source, repo: repo.root) : nil

        try manifest.write(to: repo.root.appendingPathComponent(Repository.manifestFile))
        try Git(repo.root).run("add", Repository.manifestFile)
        guard drops else { return nil }
        try dropSource(entry.source, repo: repo.root, gitFolder: gitFolder)
        return entry.source
    }

    /// The source's git folder, if it can go with the source. Throws when a checked out source has local
    /// work; for one that isn't checked out, keeps the git folder (nil) unless it surely has none.
    private static func disposableGitFolder(of path: String, repo: URL) throws -> URL? {
        let gitFolder = try SubmoduleGitFolder.url(of: path, repo: repo)
        let checkout = repo.appendingPathComponent(path)
        guard FileManager.default.fileExists(atPath: checkout.appendingPathComponent(".git").path) else {
            guard SubmoduleGitFolder.exists(gitFolder) else { return nil }
            return (try? LocalWork.inGitFolder(Git(gitFolder)))?.isEmpty == true ? gitFolder : nil
        }
        let work = try LocalWork.inCheckout(Git(checkout))
        guard work.isEmpty else { throw EditError.localWork(path, work) }
        return gitFolder
    }

    /// Drops the submodule (staged), and `gitFolder` with it: git refuses to add the source again while
    /// that is there.
    private static func dropSource(_ path: String, repo: URL, gitFolder: URL?) throws {
        let git = Git(repo)
        try git.run("submodule", "deinit", "--quiet", "--force", "--", path)
        try git.run("rm", "--quiet", "--force", "--", path)
        try deleteIfPresent(gitFolder)
    }

    private static func deleteIfPresent(_ folder: URL?) throws {
        guard let folder, FileManager.default.fileExists(atPath: folder.path) else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// Undoes `Adder.addSource` for a source it has just added, or failed to add halfway. Pass
    /// `keepGitFolder` when the git folder was there before.
    static func undoAddSource(_ path: String, repo: URL, keepGitFolder: Bool = false) throws {
        let gitFolder = keepGitFolder ? nil : try SubmoduleGitFolder.url(of: path, repo: repo)
        if (try? Pins.indexCommit(of: path, repo: repo)) != nil {
            return try dropSource(path, repo: repo, gitFolder: gitFolder)
        }
        // git stopped before staging the submodule.
        try deleteIfPresent(repo.appendingPathComponent(path))
        _ = Git(repo).attempt("config", "--remove-section", "submodule.\(path)")
        try deleteIfPresent(gitFolder)
    }

    /// Deletes the skill's `patches/<skill>` folder (staged), so a removed skill leaves no orphaned patches.
    /// Returns the deleted patch files, repo-relative.
    @discardableResult
    public static func removePatches(of name: String, repo: Repository) throws -> [String] {
        let deleted = Patches.list(for: name, repo: repo.root).map { "\(Patches.path(for: name))/\($0.name)" }
        let folder = repo.root.appendingPathComponent(Patches.path(for: name))
        guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
        try Git(repo.root).run("rm", "-r", "--quiet", "--force", "--ignore-unmatch", "--", Patches.path(for: name))
        // Files git never tracked (or an emptied folder) stay behind after `git rm`.
        try? FileManager.default.removeItem(at: folder)
        return deleted
    }

    /// Adds skills to skills.json (staged).
    public static func addSkills(_ entries: [String: SkillEntry], repo: Repository) throws {
        var manifest = repo.manifest
        for (name, entry) in entries {
            if manifest.skills[name] != nil { throw EditError.duplicateSkill(name) }
            manifest.skills[name] = entry
        }
        try manifest.write(to: repo.root.appendingPathComponent(Repository.manifestFile))
        try Git(repo.root).run("add", Repository.manifestFile)
    }
}

public enum EditError: Error, CustomStringConvertible {
    case unknownSkill(String)
    case duplicateSkill(String)
    case invalidSource(String)
    case noSkills(String)
    case unknownSkillInSource(String, String, [String])
    case localWork(String, [String])
    case folderInTheWay(String)
    case gitFolder(String, String)

    public var description: String {
        switch self {
        case let .localWork(source, work):
            return "`\(source)` has work that is on no remote: \(work.joined(separator: ", ")). "
                + "Push or discard it, or keep the source with --keep-source"
        case let .folderInTheWay(path): return "`\(path)` already exists and is not a submodule; move it away first"
        case let .gitFolder(path, problem): return "the git folder `\(path)` \(problem)"
        case let .unknownSkill(name): return "`\(name)` is not in skills.json"
        case let .duplicateSkill(name): return "`\(name)` is already in skills.json"
        case let .invalidSource(text): return "cannot read `\(text)` as owner/repo, owner/repo@skill, or a git URL"
        case let .noSkills(source): return "no skills found in `\(source)`"
        case let .unknownSkillInSource(name, source, available):
            return "no skill `\(name)` in `\(source)`; available: \(available.joined(separator: ", "))"
        }
    }
}
