import SwiftUI

struct TrailLog: View {
    @State private var steps = 0
    private let checkpoints = ["Trailhead", "Lookout", "Summit"]

    var body: some View {
        VStack {
            Text("Steps: \(steps)")
            Button("Add step") { steps += 1 }
            List(checkpoints, id: \.self) { checkpoint in
                NoteEditor(checkpoint: checkpoint)
            }
            .id(steps)
        }
    }
}

private struct NoteEditor: View {
    let checkpoint: String
    @State private var draft = ""

    var body: some View {
        TextField(checkpoint, text: $draft)
    }
}
