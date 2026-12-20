import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 16) {
            Text("gymthingy")
                .font(.largeTitle.bold())
            Link("Exercise data by RepDB (repdb.co)", destination: URL(string: "https://repdb.co")!)
            Text("Not medical advice. Exercise at your own risk.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}
