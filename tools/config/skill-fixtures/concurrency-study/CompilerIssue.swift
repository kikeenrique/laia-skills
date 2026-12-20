final class Draft {
    var title = ""
}

struct Payload: Sendable {
    let draft: Draft
}

actor Publisher {
    func publish(_ payload: Payload) {
        print(payload.draft.title)
    }
}

@MainActor
func submit(_ draft: Draft, to publisher: Publisher) async {
    await publisher.publish(Payload(draft: draft))
}
