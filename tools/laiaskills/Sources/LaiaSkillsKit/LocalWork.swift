import Foundation

/// The git folder of a submodule, `.git/modules/<name>`. It stays when only the checkout goes.
enum SubmoduleGitFolder {
    /// Computed, never asked of the submodule: in a folder that isn't checked out, git answers for this repo.
    static func url(of path: String, repo: URL) throws -> URL {
        let name = try Submodules.load(repo: repo).first { $0.path == path }?.name ?? path
        let modules = URL(fileURLWithPath: try Git(repo).run("rev-parse", "--absolute-git-dir"))
            .appendingPathComponent("modules").resolvingSymlinksInPath()
        var folder = modules.appendingPathComponent(name).standardizedFileURL
        if exists(folder) { folder = folder.resolvingSymlinksInPath() }
        guard folder.path.hasPrefix(modules.path + "/") else {
            throw EditError.gitFolder(folder.path, "is outside \(modules.path)")
        }
        return folder
    }

    static func exists(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.path)
    }
}

/// Finds work that would be lost with a source's checkout and git folder.
enum LocalWork {
    /// Everything in a checkout that is on no remote, in words. Ignored files don't count, nor does a local
    /// tag on a commit the remote has.
    static func inCheckout(_ git: Git) throws -> [String] {
        let changes = try git.run("status", "--porcelain", "--untracked-files=normal", "--ignore-submodules=none")
        return try (changes.isEmpty ? [] : ["uncommitted changes"]) + inGitFolder(git)
    }

    /// The same without the files: linked worktrees, and commits.
    static func inGitFolder(_ git: Git) throws -> [String] {
        let worktrees = try git.run("worktree", "list", "--porcelain").split(separator: "\n").filter { $0.hasPrefix("worktree ") }
        return try (worktrees.count > 1 ? ["linked worktrees"] : []) + unpushed(try detachedHead(git) + localRefs(git), git)
    }

    /// Whether moving a detached HEAD away would leave commits that no branch, tag or remote has.
    static func onlyInDetachedHead(_ git: Git) throws -> [String] {
        try unpushed(detachedHead(git), git, known: localRefs(git).map(\.commit))
    }

    private typealias Tip = (name: String, commit: String)

    private static func detachedHead(_ git: Git) -> [Tip] {
        guard git.attempt("symbolic-ref", "--quiet", "HEAD") == nil,
              let commit = git.attempt("rev-parse", "--verify", "--quiet", "HEAD") else { return [] }
        return [("detached commit \(commit.prefix(7))", commit)]
    }

    /// Branches, tags and the stash.
    private static func localRefs(_ git: Git) throws -> [Tip] {
        let format = "%(if)%(*objectname)%(then)%(*objectname)%(else)%(objectname)%(end) %(refname)"
        return try git.run("for-each-ref", "--format=\(format)", "refs/heads", "refs/tags", "refs/stash")
            .split(separator: "\n").compactMap { line in
                let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
                guard parts.count == 2 else { return nil }
                let name = parts[1].replacingOccurrences(of: "refs/heads/", with: "branch ")
                    .replacingOccurrences(of: "refs/tags/", with: "tag ")
                    .replacingOccurrences(of: "refs/stash", with: "a stash")
                return (name, parts[0])
            }
    }

    /// Names of the tips with commits that are on no remote. Asks the remotes only when what was fetched
    /// from them doesn't settle it, e.g. for a release tag on no branch.
    private static func unpushed(_ tips: [Tip], _ git: Git, known: [String] = []) throws -> [String] {
        // The oldest commits of a shallow clone always came from a remote.
        let shallow = URL(fileURLWithPath: try git.run("rev-parse", "--git-path", "shallow"), relativeTo: git.directory)
        var known = known + ((try? String(contentsOf: shallow, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
        guard try !missing(tips, git, known: known).isEmpty else { return [] }

        var unreachable: [String] = []
        for remote in try git.run("remote").split(separator: "\n").map(String.init) {
            guard let refs = git.attempt("ls-remote", remote) else {
                unreachable.append(remote)
                continue
            }
            known += refs.split(separator: "\n").compactMap { $0.split(separator: "\t").first.map(String.init) }
        }
        let names = try missing(tips, git, known: known)
        guard !names.isEmpty, !unreachable.isEmpty else { return names }
        return names + ["remote \(unreachable.joined(separator: ", ")) could not be reached to check"]
    }

    private static func missing(_ tips: [Tip], _ git: Git, known: [String]) throws -> [String] {
        guard !tips.isEmpty else { return [] }
        // Known commits that were never downloaded are ignored.
        let input = (tips.map(\.commit) + known.map { "^\($0)" }).joined(separator: "\n") + "\n"
        let commits = Set(try git.run(["rev-list", "--ignore-missing", "--stdin", "--not", "--remotes"], input: Data(input.utf8))
            .split(separator: "\n").map(String.init))
        return tips.filter { commits.contains($0.commit) }.map(\.name)
    }
}
