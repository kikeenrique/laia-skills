actor TicketOffice {
    private var available = 1

    func reserve(authorize: @Sendable () async -> Bool) async -> Bool {
        guard available > 0 else { return false }
        guard await authorize() else { return false }
        available -= 1
        return true
    }
}
