import Foundation

/// A third-party source as typed by the user.
public struct SourceSpec: Sendable, Equatable {
    public let owner: String
    public let repository: String
    public let url: String
    /// Skill named with `owner/repo@skill`.
    public let skill: String?

    /// `third-party/<owner>__<repo>`.
    public var submodulePath: String { "third-party/\(owner)__\(repository)" }

    public init(owner: String, repository: String, url: String, skill: String? = nil) {
        self.owner = owner
        self.repository = repository
        self.url = url
        self.skill = skill
    }

    /// Accepts `owner/repo`, `owner/repo@skill`, `https://host/owner/repo(.git)`, or `git@host:owner/repo(.git)`.
    public init(_ text: String) throws {
        var body = text.trimmingCharacters(in: .whitespaces)
        var skill: String?
        var url: String?

        if body.contains("://") || (body.hasPrefix("git@") && body.contains(":")) {
            // URLs: owner/repo are the last two path segments (works for file:// and nested groups too).
            url = body
            let path = body.contains("://")
                ? String(body.split(separator: "/", maxSplits: 3, omittingEmptySubsequences: false).dropFirst(3).first ?? "")
                : String(body[body.index(after: body.firstIndex(of: ":")!)...])
            body = path.split(separator: "/").suffix(2).joined(separator: "/")
        } else if let at = body.lastIndex(of: "@") {
            skill = String(body[body.index(after: at)...])
            body = String(body[..<at])
        }

        let parts = body.split(separator: "/").map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, skill?.isEmpty != true else {
            throw EditError.invalidSource(text)
        }
        let repository = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
        owner = parts[0]
        self.repository = repository
        self.url = url ?? "https://github.com/\(parts[0])/\(repository).git"
        self.skill = skill
    }

    /// This source spelled like the submodule it was already added as, which may differ in case (an exact
    /// match wins). Unchanged when it isn't added yet.
    public func matching(_ submodules: [Submodule]) -> SourceSpec {
        let wanted = submodulePath
        guard let added = submodules.first(where: { $0.path == wanted })
            ?? submodules.first(where: { $0.path.lowercased() == wanted.lowercased() }) else { return self }
        // Cut where the typed owner ends, not at the first `__`: names may contain `__` too.
        let folder = added.path.dropFirst("third-party/".count)
        let found = SourceSpec(owner: String(folder.prefix(owner.count)),
                               repository: String(folder.dropFirst(owner.count + "__".count)), url: added.url, skill: skill)
        return found.submodulePath == added.path ? found : self
    }
}

public enum Adder {
    /// Adds the source (or reuses it) and runs `use` with its pinned tag. Resolve `spec` with
    /// `SourceSpec.matching` first: a source already added is only found under its exact path.
    /// A source this call added is taken out again when `use` ends without writing skills.json, whether it
    /// failed, just had nothing to add, or was left with Ctrl-C in a menu. The error is always the original one;
    /// a failed undo only goes to `warn`.
    public static func withSource<Value>(_ spec: SourceSpec, repo: URL, shallow: Bool, warn: @escaping (String) -> Void,
                                         _ use: (String?) throws -> Value) throws -> Value {
        let path = spec.submodulePath
        if try Submodules.load(repo: repo).contains(where: { $0.path == path }) {
            return try use(Pins.releaseTag(at: try Pins.indexCommit(of: path, repo: repo),
                                           git: Git(repo.appendingPathComponent(path))))
        }
        let contents = try? FileManager.default.contentsOfDirectory(atPath: repo.appendingPathComponent(path).path)
        guard contents?.isEmpty != false else { throw EditError.folderInTheWay(path) }
        let gitFolder = try SubmoduleGitFolder.url(of: path, repo: repo)
        let reused = SubmoduleGitFolder.exists(gitFolder)
        if reused { try checkReusable(gitFolder, for: spec) }

        let manifest = repo.appendingPathComponent(Repository.manifestFile)
        let before = try Data(contentsOf: manifest)
        let undo = {
            guard (try? Data(contentsOf: manifest)) == before else { return }
            do {
                try SourceEditor.undoAddSource(path, repo: repo, keepGitFolder: reused)
            } catch {
                warn("Could not take \(path) out again: \(error)")
            }
        }
        let tag: String?
        do {
            tag = try addSource(spec, repo: repo, shallow: shallow)
        } catch {
            undo()
            throw error
        }
        // Not registered earlier: git outlives a Ctrl-C (it has its own process group), and an undo at exit
        // would delete the folders it is still writing.
        let cleanup = ExitCleanup.atExit.register(undo)
        defer { cleanup.finish() }
        return try use(tag)
    }

    /// Stops unless the git folder an earlier `remove` left can serve `spec` without losing anything.
    private static func checkReusable(_ gitFolder: URL, for spec: SourceSpec) throws {
        let git = Git(gitFolder)
        let url = git.attempt("config", "remote.origin.url") ?? "nowhere"
        guard url == spec.url else {
            throw EditError.gitFolder(gitFolder.path, "is left from \(url), not \(spec.url); move it away first")
        }
        let work = try LocalWork.onlyInDetachedHead(git)
        guard work.isEmpty else {
            throw EditError.gitFolder(gitFolder.path, "has work on no branch: \(work.joined(separator: ", ")); "
                + "give it a branch there, or move the folder away first")
        }
    }

    /// Adds the source as a submodule pinned to its newest release tag, if it has one. Everything is staged.
    /// Returns the pinned tag. Call it through `withSource`, which checks first and cleans up after a failure.
    @discardableResult
    static func addSource(_ spec: SourceSpec, repo: URL, shallow: Bool) throws -> String? {
        let git = Git(repo)
        let path = spec.submodulePath
        let source = Git(repo.appendingPathComponent(path))
        let gitFolder = try SubmoduleGitFolder.url(of: path, repo: repo)
        let reused = SubmoduleGitFolder.exists(gitFolder)
        // A reused git folder keeps its history: --depth would cut a full one short.
        let shallow = reused ? try Git(gitFolder).run("rev-parse", "--is-shallow-repository") == "true" : shallow
        let depth = shallow ? ["--depth", "1"] : []

        try git.run(["submodule", "add", "--quiet"] + (reused ? ["--force"] : depth) + ["--", spec.url, path])
        if shallow {
            try git.run("config", "--file", ".gitmodules", "submodule.\(path).shallow", "true")
            try git.run("add", ".gitmodules")
        }
        if reused {
            // git checked out the old HEAD; go where a new clone would be, without moving any branch.
            try source.run(["fetch", "--quiet", "origin"] + depth)
            try source.run(["fetch", "--quiet", "origin", "HEAD"] + depth)
            try source.run("checkout", "--quiet", "--detach", "FETCH_HEAD")
            try git.run("add", path)
        }
        // List tags without downloading them: for a shallow source, fetching every tag would pull a
        // snapshot per release.
        let newest = try remoteReleaseTags(source).max()
        if let newest {
            // Without --force in a reused folder, so that a local tag of that name is never replaced.
            try source.run(["fetch", "--quiet"] + (reused ? [] : ["--force"]) + ["origin", "tag", newest.tag] + depth)
            try source.run("checkout", "--quiet", newest.tag)
            try git.run("add", path)
        }
        return newest?.tag
    }

    /// Stable release tags on the remote, read with `git ls-remote` (nothing is downloaded).
    static func remoteReleaseTags(_ git: Git, remote: String = "origin") throws -> [ReleaseVersion] {
        try git.run("ls-remote", "--tags", "--refs", remote).split(separator: "\n").compactMap { line in
            guard let ref = line.split(separator: "\t").last, ref.hasPrefix("refs/tags/") else { return nil }
            return ReleaseVersion(tag: String(ref.dropFirst("refs/tags/".count)))
        }
    }

    /// Skills inside a source: name and folder relative to the source.
    public static func skills(in sourcePath: String, repo: URL) -> [(name: String, path: String)] {
        skills(under: repo.appendingPathComponent(sourcePath))
    }

    /// Skills under any checkout, e.g. a browse preview clone.
    public static func skills(under root: URL) -> [(name: String, path: String)] {
        SkillDiscovery.allSkills(under: root).map { ($0.name, relativePath(of: $0.folder, to: root)) }
    }

    /// skills.json entries for the chosen skills, keyed by the lowercased name; `path` is only set for
    /// names found more than once.
    public static func entries(for chosen: [(name: String, path: String)], all: [(name: String, path: String)],
                               source: String) -> [String: SkillEntry] {
        var entries: [String: SkillEntry] = [:]
        for skill in chosen {
            let duplicated = all.filter { SkillDiscovery.matches($0.name, skill.name) }.count > 1
            entries[skill.name.lowercased()] = SkillEntry(source: source, path: duplicated ? skill.path : nil)
        }
        return entries
    }

    /// The copy of `name` at `path` (relative to the source), for picking one of several copies by hand.
    public static func find(_ name: String, at path: String, in available: [(name: String, path: String)]) -> (name: String, path: String)? {
        let wanted = path.hasSuffix("/") ? String(path.dropLast()) : path
        return available.first { SkillDiscovery.matches($0.name, name) && $0.path == wanted }
    }

    /// The skill in `available` that `name` refers to, ignoring case. When a repo has several copies
    /// (translations under `docs/ja-JP/skills/`, per-agent copies under `.github/skills/`), the shortest
    /// path wins, which is the canonical `skills/<name>` in the layouts seen so far.
    public static func find(_ name: String, in available: [(name: String, path: String)]) -> (name: String, path: String)? {
        available.filter { SkillDiscovery.matches($0.name, name) }
            .min { ($0.path.split(separator: "/").count, $0.path) < ($1.path.split(separator: "/").count, $1.path) }
    }
}
