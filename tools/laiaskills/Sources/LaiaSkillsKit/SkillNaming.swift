import Foundation

/// Renders local names in installed skill text. File and directory names remain as exported.
public enum SkillNaming {
    public static func render(_ folder: URL, aliases: [String: String]) throws {
        guard !aliases.isEmpty else { return }
        let names = aliases.keys.sorted().map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        // Consume paths and URLs whole before considering standalone names. A dotted filename,
        // an identifier, and any longer hyphenated name must also retain their spelling.
        let path = #"[^\s\[\]()<>"'`{},;]*[/\\][^\s\[\]()<>"'`{},;]*"#
        let token = #"(?<![\p{L}\p{N}_.-])(?:"# + names + #")(?![\p{L}\p{N}_-]|\.[\p{L}\p{N}_-])"#
        let expression = try NSRegularExpression(pattern: path + "|" + token)
        let root = try FileManager.default.attributesOfItem(atPath: folder.path)
        guard root[.type] as? FileAttributeType == .typeDirectory else { return }
        guard let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil) else { return }
        for case let file as URL in files {
            let relative = relativePath(of: file, to: folder)
            let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
            if attributes[.type] as? FileAttributeType == .typeSymbolicLink {
                files.skipDescendants()
                continue
            }
            guard attributes[.type] as? FileAttributeType == .typeRegular,
                  file.pathExtension.lowercased() == "md" || relative == "agents/openai.yaml" else { continue }
            let data = try Data(contentsOf: file)
            guard let original = String(data: data, encoding: .utf8) else { continue }
            let matches = expression.matches(in: original, range: NSRange(original.startIndex..., in: original))
            let rewritten = NSMutableString(string: original)
            for match in matches.reversed() {
                let name = rewritten.substring(with: match.range)
                guard let alias = aliases[name] else { continue }
                rewritten.replaceCharacters(in: match.range, with: alias)
            }
            if rewritten as String != original {
                try Data((rewritten as String).utf8).write(to: file)
            }
        }
    }
}
