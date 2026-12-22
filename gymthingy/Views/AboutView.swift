import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("gymthingy")
                .font(.largeTitle.bold())
            Link("Exercise data and media © Gym visual (gymvisual.com)", destination: URL(string: "https://gymvisual.com")!)
            Text("Not medical advice. Exercise at your own risk.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
