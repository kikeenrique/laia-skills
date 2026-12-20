import Foundation

/// Keep the validated bytes for the whole run. A later change to a fixture must not
/// change a trial or cause the runner to follow a link when populating a workspace.
struct SkillFixture {
    private let files: [String: Data]

    init(name: String, repo: Repository) throws {
        guard name.wholeMatch(of: #/[a-zA-Z0-9_-]+/#) != nil else {
            throw ProbeError("Expected a simple fixture name in skill-probes.json.")
        }
        let manager = FileManager.default
        var root = repo.root
        for component in ["tools", "config", "skill-fixtures", name] {
            root.appendPathComponent(component)
            let attributes = try manager.attributesOfItem(atPath: root.path)
            guard attributes[.type] as? FileAttributeType == .typeDirectory else {
                throw ProbeError("Fixture \(name) requires a directory without symlinks.")
            }
        }

        var contents: [String: Data] = [:]
        var remaining = 64 * 1024
        var entries = 0
        func collect(_ directory: URL, prefix: String) throws {
            for entry in try manager.contentsOfDirectory(atPath: directory.path) {
                entries += 1
                guard entries <= 32, !entry.hasPrefix(".") else {
                    throw ProbeError("Fixture \(name) must contain at most 32 entries and no hidden paths.")
                }
                let path = prefix + entry
                let file = directory.appendingPathComponent(entry)
                let attributes = try manager.attributesOfItem(atPath: file.path)
                switch attributes[.type] as? FileAttributeType {
                case .typeDirectory:
                    try collect(file, prefix: path + "/")
                case .typeRegular:
                    guard ["swift", "txt", "md"].contains(file.pathExtension),
                          (attributes[.referenceCount] as? NSNumber)?.intValue == 1,
                          let size = attributes[.size] as? NSNumber, size.intValue <= remaining else {
                        throw ProbeError("Fixture \(name) requires unlinked .swift, .txt or .md files totalling at most 64 KiB.")
                    }
                    let data = try Data(contentsOf: file)
                    guard data.count <= remaining, !data.contains(0), String(data: data, encoding: .utf8) != nil else {
                        throw ProbeError("Fixture \(name) requires UTF-8 text totalling at most 64 KiB.")
                    }
                    contents[path] = data
                    remaining -= data.count
                default:
                    throw ProbeError("Fixture \(name) contains a symlink or special file.")
                }
            }
        }
        try collect(root, prefix: "")
        guard !contents.isEmpty else { throw ProbeError("Fixture \(name) contains no files.") }
        files = contents
    }

    func write(to directory: URL) throws {
        for (path, data) in files {
            let file = directory.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: file, options: .withoutOverwriting)
        }
    }
}
