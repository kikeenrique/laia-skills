import SwiftUI

struct TrailBrowser: View {
    private let trails = ["Lake Loop", "Pine Ridge", "West Fork"]
    @State private var selection: String?

    var body: some View {
        HStack {
            List(trails, id: \.self) { trail in
                Button(trail) { selection = trail }
            }
            Text(selection ?? "Choose a trail")
                .frame(maxWidth: .infinity)
        }
    }
}
