import SwiftUI

struct PackingList: View {
    @State private var items = ["Water", "Map", "Compass"]

    var body: some View {
        List {
            ForEach(items.indices, id: \.self) { index in
                PackingRow(name: items[index])
            }
            .onDelete { items.remove(atOffsets: $0) }
        }
    }
}

private struct PackingRow: View {
    let name: String
    @State private var packed = false

    var body: some View {
        Toggle(name, isOn: $packed)
    }
}
