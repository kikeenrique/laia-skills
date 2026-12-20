public struct Entry {
    public let id: String
    public let email: String
}

public enum StoreError: Error {
    case missing
}

public struct Store {
    private let entries: [String: Entry]

    public init(entries: [String: Entry]) {
        self.entries = entries
    }

    public func load(id: String) throws -> Entry {
        guard let entry = entries[id] else { throw StoreError.missing }
        return entry
    }
}
